/// Centralized configuration for the INTERA Node.js HTTPS backend.
///
/// Inject at compile/run time via `--dart-define`:
/// ```
/// flutter run --dart-define=BACKEND_BASE_URL=https://api.yourdomain.com
/// ```
///
/// Plain `http://` URLs are rejected unless `--dart-define=ALLOW_INSECURE_LOCAL_HTTP=true`
/// is explicitly passed for local emulator testing.
class BackendConfig {
  BackendConfig._();

  static const String baseUrl = String.fromEnvironment(
    'BACKEND_BASE_URL',
    defaultValue: 'https://intera-backend.onrender.com',
  );

  /// Opt-in flag for local non-TLS testing only.
  static const bool allowInsecureLocalHttp = bool.fromEnvironment(
    'ALLOW_INSECURE_LOCAL_HTTP',
    defaultValue: false,
  );

  /// Maximum allowed image file size in bytes (default: 10 MB).
  static const int maxImageSizeBytes = int.fromEnvironment(
    'MEDIA_MAX_IMAGE_BYTES',
    defaultValue: 10 * 1024 * 1024,
  );

  /// Maximum allowed video file size in bytes (default: 100 MB).
  static const int maxVideoSizeBytes = int.fromEnvironment(
    'MEDIA_MAX_VIDEO_BYTES',
    defaultValue: 100 * 1024 * 1024,
  );

  /// Maximum allowed audio file size in bytes (default: 25 MB).
  static const int maxAudioSizeBytes = int.fromEnvironment(
    'MEDIA_MAX_AUDIO_BYTES',
    defaultValue: 25 * 1024 * 1024,
  );

  static const List<String> allowedImageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'heic',
    'heif',
  ];

  static const List<String> allowedVideoExtensions = [
    'mp4',
    'mov',
    'avi',
    'mkv',
    'webm',
    'm4v',
  ];

  static const List<String> allowedAudioExtensions = [
    'mp3',
    'wav',
    'aac',
    'm4a',
    'ogg',
    'flac',
  ];

  static Uri get uploadUri => Uri.parse('$_normalizedBaseUrl/api/v1/media/upload');

  static Uri get deleteUri => Uri.parse('$_normalizedBaseUrl/api/v1/media/delete');

  static Uri get healthUri => Uri.parse('$_normalizedBaseUrl/api/v1/health');

  static String get _normalizedBaseUrl {
    final trimmed = baseUrl.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  static bool get isValid {
    if (_normalizedBaseUrl.startsWith('https://')) return true;
    if (allowInsecureLocalHttp && _normalizedBaseUrl.startsWith('http://')) {
      return true;
    }
    return false;
  }
}
