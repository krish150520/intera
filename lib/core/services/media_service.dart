import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../config/backend_config.dart';

enum MediaType {
  image,
  video,
  audio,
}

/// Normalized media metadata returned by the INTERA Node.js backend,
/// regardless of which cloud storage provider is active on the server.
class MediaUploadResult {
  final String url;
  final String publicId;
  final String provider;
  final String resourceType;
  final String format;
  final int bytes;
  final int? width;
  final int? height;
  final double? duration;

  const MediaUploadResult({
    required this.url,
    required this.publicId,
    required this.provider,
    required this.resourceType,
    required this.format,
    required this.bytes,
    this.width,
    this.height,
    this.duration,
  });

  /// Alias kept for convenience across call sites.
  String get secureUrl => url;

  factory MediaUploadResult.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;

    final url = (data['url'] as String?) ?? (data['secure_url'] as String?);
    final publicId = (data['publicId'] as String?) ?? '';
    if (url == null || url.isEmpty) {
      throw const MediaException(
        'Unexpected server response: missing media url.',
        code: 'invalid_response',
      );
    }

    return MediaUploadResult(
      url: url,
      publicId: publicId,
      provider: (data['provider'] as String?) ?? 'backend',
      resourceType: (data['resourceType'] as String?) ?? 'image',
      format: (data['format'] as String?) ?? '',
      bytes: (data['bytes'] as num?)?.toInt() ?? 0,
      width: (data['width'] as num?)?.toInt(),
      height: (data['height'] as num?)?.toInt(),
      duration: (data['duration'] as num?)?.toDouble(),
    );
  }
}

class MediaException implements Exception {
  final String message;
  final String? code;
  final int? statusCode;

  const MediaException(
    this.message, {
    this.code,
    this.statusCode,
  });

  @override
  String toString() => message;
}

/// Provider-agnostic media service that communicates exclusively with the
/// INTERA Node.js backend.
class MediaService {
  MediaService._({
    http.Client? httpClient,
    Future<String?> Function()? getIdToken,
  })  : _httpClient = httpClient ?? http.Client(),
        _getIdToken = getIdToken ?? _defaultGetIdToken;

  static final MediaService instance = MediaService._();

  factory MediaService.forTesting({
    required http.Client httpClient,
    required Future<String?> Function() getIdToken,
  }) {
    return MediaService._(
      httpClient: httpClient,
      getIdToken: getIdToken,
    );
  }

  final http.Client _httpClient;
  final Future<String?> Function() _getIdToken;

  static Future<String?> _defaultGetIdToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return user.getIdToken();
  }

  Future<MediaUploadResult> uploadImage(
    File file, {
    String? folder,
    String? publicId,
    void Function(double progress)? onProgress,
    Duration timeout = const Duration(minutes: 2),
  }) {
    return _uploadMedia(
      file: file,
      mediaType: MediaType.image,
      folder: folder,
      publicId: publicId,
      onProgress: onProgress,
      timeout: timeout,
    );
  }

  Future<MediaUploadResult> uploadVideo(
    File file, {
    String? folder,
    String? publicId,
    void Function(double progress)? onProgress,
    Duration timeout = const Duration(minutes: 5),
  }) {
    return _uploadMedia(
      file: file,
      mediaType: MediaType.video,
      folder: folder,
      publicId: publicId,
      onProgress: onProgress,
      timeout: timeout,
    );
  }

  Future<MediaUploadResult> uploadAudio(
    File file, {
    String? folder,
    String? publicId,
    void Function(double progress)? onProgress,
    Duration timeout = const Duration(minutes: 3),
  }) {
    return _uploadMedia(
      file: file,
      mediaType: MediaType.audio,
      folder: folder,
      publicId: publicId,
      onProgress: onProgress,
      timeout: timeout,
    );
  }

  Future<bool> deleteMedia({
    String? publicId,
    String? url,
    String? resourceType,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if ((publicId == null || publicId.isEmpty) &&
        (url == null || url.isEmpty)) {
      return false;
    }

    final token = await _requireToken();
    _validateBackendConfig();

    try {
      final response = await _httpClient
          .delete(
            BackendConfig.deleteUri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              if (publicId != null && publicId.isNotEmpty) 'publicId': publicId,
              if (url != null && url.isNotEmpty) 'url': url,
              if (resourceType != null && resourceType.isNotEmpty)
                'resourceType': resourceType,
            }),
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw MediaException(
          _extractErrorMessage(response),
          code: 'delete_failed',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> &&
          decoded['data'] is Map<String, dynamic>) {
        return (decoded['data']['deleted'] as bool?) ?? true;
      }
      return true;
    } on MediaException {
      rethrow;
    } on TimeoutException {
      throw const MediaException(
        'Delete request timed out.',
        code: 'timeout',
      );
    } on SocketException {
      throw const MediaException(
        'Network error while deleting media.',
        code: 'network_error',
      );
    }
  }

  Future<MediaUploadResult> _uploadMedia({
    required File file,
    required MediaType mediaType,
    String? folder,
    String? publicId,
    void Function(double progress)? onProgress,
    required Duration timeout,
  }) async {
    _validateBackendConfig();
    final token = await _requireToken();
    await _validateFile(file, mediaType);

    final request = _ProgressMultipartRequest(
      'POST',
      BackendConfig.uploadUri,
      onProgress: onProgress,
    );

    request.headers['Authorization'] = 'Bearer $token';

    // Text fields are added before the file so streaming busboy reads them first.
    request.fields['mediaType'] = mediaType.name;
    if (folder != null && folder.trim().isNotEmpty) {
      request.fields['folder'] = folder.trim();
    }
    if (publicId != null && publicId.trim().isNotEmpty) {
      request.fields['publicId'] = publicId.trim();
    }

    request.files.add(
      await http.MultipartFile.fromPath('file', file.path),
    );

    onProgress?.call(0.0);

    try {
      final streamedResponse =
          await _httpClient.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw MediaException(
          _extractErrorMessage(response),
          code: 'upload_failed',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const MediaException(
          'Unexpected response format from server.',
          code: 'invalid_response',
        );
      }

      onProgress?.call(1.0);
      return MediaUploadResult.fromJson(decoded);
    } on MediaException {
      rethrow;
    } on TimeoutException {
      throw const MediaException(
        'Upload timed out. Please check your internet connection and try again.',
        code: 'timeout',
      );
    } on SocketException {
      throw const MediaException(
        'Network error during upload. Please check your backend connection.',
        code: 'network_error',
      );
    } catch (e) {
      throw MediaException(
        'Media upload failed: $e',
        code: 'unknown_error',
      );
    }
  }

  Future<String> _requireToken() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw const MediaException(
        'You must be signed in to upload media.',
        code: 'unauthenticated',
      );
    }
    return token;
  }

  void _validateBackendConfig() {
    if (!BackendConfig.isValid) {
      throw const MediaException(
        'BACKEND_BASE_URL must use https:// (e.g. --dart-define=BACKEND_BASE_URL=https://api.yourdomain.com).',
        code: 'insecure_or_missing_config',
      );
    }
  }

  Future<void> _validateFile(File file, MediaType mediaType) async {
    if (!await file.exists()) {
      throw const MediaException(
        'Selected file does not exist.',
        code: 'file_not_found',
      );
    }

    final fileSize = await file.length();
    if (fileSize <= 0) {
      throw const MediaException(
        'Selected file is empty.',
        code: 'empty_file',
      );
    }

    final extension = _extractExtension(file.path);
    final allowedExtensions = switch (mediaType) {
      MediaType.image => BackendConfig.allowedImageExtensions,
      MediaType.video => BackendConfig.allowedVideoExtensions,
      MediaType.audio => BackendConfig.allowedAudioExtensions,
    };

    if (!allowedExtensions.contains(extension)) {
      throw MediaException(
        'Unsupported file format (${extension.isEmpty ? 'unknown' : '.$extension'}). '
        'Allowed formats: ${allowedExtensions.map((e) => '.$e').join(', ')}.',
        code: 'unsupported_format',
      );
    }

    final maxBytes = switch (mediaType) {
      MediaType.image => BackendConfig.maxImageSizeBytes,
      MediaType.video => BackendConfig.maxVideoSizeBytes,
      MediaType.audio => BackendConfig.maxAudioSizeBytes,
    };

    if (fileSize > maxBytes) {
      final maxMb = (maxBytes / (1024 * 1024)).toStringAsFixed(1);
      throw MediaException(
        'File exceeds the maximum allowed size of $maxMb MB.',
        code: 'file_too_large',
      );
    }
  }

  String _extractExtension(String path) {
    final fileName = path.split(RegExp(r'[/\\]')).last;
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1 || dotIndex == fileName.length - 1) {
      return '';
    }
    return fileName.substring(dotIndex + 1).toLowerCase();
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic> && error['message'] is String) {
          return error['message'] as String;
        }
      }
    } catch (_) {}
    return 'Server request failed with HTTP ${response.statusCode}.';
  }
}

class _ProgressMultipartRequest extends http.MultipartRequest {
  _ProgressMultipartRequest(
    super.method,
    super.url, {
    this.onProgress,
  });

  final void Function(double progress)? onProgress;

  @override
  http.ByteStream finalize() {
    final byteStream = super.finalize();
    final total = contentLength;
    var bytesSent = 0;

    return http.ByteStream(
      byteStream.transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (data, sink) {
            sink.add(data);
            bytesSent += data.length;
            if (total > 0) {
              onProgress?.call((bytesSent / total).clamp(0.0, 1.0));
            }
          },
        ),
      ),
    );
  }
}
