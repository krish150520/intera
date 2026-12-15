import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intera/core/config/backend_config.dart';
import 'package:intera/core/services/media_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('media_service_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('MediaUploadResult', () {
    test('parses backend response wrapper JSON', () {
      final result = MediaUploadResult.fromJson({
        'success': true,
        'data': {
          'url': 'https://cdn.example.com/intera/posts/videos/clip.mp4',
          'publicId': 'intera/posts/videos/clip',
          'provider': 'cloudinary',
          'resourceType': 'video',
          'format': 'mp4',
          'bytes': 102400,
          'width': 1080,
          'height': 1920,
          'duration': 12.3,
        },
      });

      expect(result.url, 'https://cdn.example.com/intera/posts/videos/clip.mp4');
      expect(result.secureUrl, result.url);
      expect(result.provider, 'cloudinary');
      expect(result.duration, 12.3);
    });
  });

  group('MediaService', () {
    test('rejects unauthenticated requests before uploading', () async {
      final file = File('${tempDir.path}/avatar.jpg')
        ..writeAsBytesSync([1, 2, 3, 4]);

      final service = MediaService.forTesting(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        getIdToken: () async => null,
      );

      expect(
        () => service.uploadImage(file),
        throwsA(
          isA<MediaException>()
              .having((e) => e.code, 'code', 'unauthenticated'),
        ),
      );
    });

    test('rejects missing, empty, and unsupported files', () async {
      final service = MediaService.forTesting(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        getIdToken: () async => 'firebase-id-token',
      );

      await expectLater(
        service.uploadImage(File('${tempDir.path}/missing.jpg')),
        throwsA(
          isA<MediaException>().having((e) => e.code, 'code', 'file_not_found'),
        ),
      );

      final empty = File('${tempDir.path}/empty.jpg')..createSync();
      await expectLater(
        service.uploadImage(empty),
        throwsA(
          isA<MediaException>().having((e) => e.code, 'code', 'empty_file'),
        ),
      );

      final badExt = File('${tempDir.path}/bad.exe')..writeAsBytesSync([1, 2]);
      await expectLater(
        service.uploadImage(badExt),
        throwsA(
          isA<MediaException>()
              .having((e) => e.code, 'code', 'unsupported_format'),
        ),
      );
    });

    test('sends Bearer token + multipart fields to backend and reports progress',
        () async {
      final file = File('${tempDir.path}/photo.jpg')
        ..writeAsBytesSync(List<int>.filled(512, 5));

      Uri? requestedUri;
      String? authHeader;
      String? bodyText;

      final client = MockClient.streaming((request, bodyStream) async {
        requestedUri = request.url;
        authHeader = request.headers['Authorization'];
        final bytes = await bodyStream.toBytes();
        bodyText = utf8.decode(bytes, allowMalformed: true);
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode({
                'success': true,
                'data': {
                  'url': 'https://cdn.example.com/posts/images/photo.jpg',
                  'publicId': 'intera/posts/images/photo',
                  'provider': 'cloudinary',
                  'resourceType': 'image',
                  'format': 'jpg',
                  'bytes': 512,
                },
              }),
            ),
          ),
          201,
        );
      });

      final service = MediaService.forTesting(
        httpClient: client,
        getIdToken: () async => 'test-firebase-jwt',
      );

      final progress = <double>[];
      final result = await service.uploadImage(
        file,
        folder: 'posts/images',
        publicId: 'photo',
        onProgress: progress.add,
      );

      expect(requestedUri, BackendConfig.uploadUri);
      expect(authHeader, 'Bearer test-firebase-jwt');
      expect(bodyText, contains('posts/images'));
      expect(bodyText, contains('image'));
      expect(result.url, 'https://cdn.example.com/posts/images/photo.jpg');
      expect(progress.first, 0.0);
      expect(progress.last, 1.0);
    });

    test('deleteMedia sends DELETE with Bearer token', () async {
      Uri? requestedUri;
      String? authHeader;
      String? method;

      final client = MockClient((request) async {
        requestedUri = request.url;
        authHeader = request.headers['Authorization'];
        method = request.method;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'deleted': true, 'provider': 'cloudinary'},
          }),
          200,
        );
      });

      final service = MediaService.forTesting(
        httpClient: client,
        getIdToken: () async => 'test-firebase-jwt',
      );

      final deleted = await service.deleteMedia(
        url: 'https://cdn.example.com/posts/images/photo.jpg',
      );

      expect(deleted, isTrue);
      expect(method, 'DELETE');
      expect(requestedUri, BackendConfig.deleteUri);
      expect(authHeader, 'Bearer test-firebase-jwt');
    });
  });
}
