import '../../core/api/api_client.dart';
import '../../core/config.dart';

/// The version of the privacy notice a person consents to with a request
/// or a registration.
///
/// It is the version the API publishes (`GET /v1/legal/privacy`), read at
/// startup. Until the API has
/// answered once (or offline with no copy on this phone) it is the version
/// this build was made with.
abstract final class PrivacyNotice {
  static String _version = AppConfig.privacyNoticeFallback;

  static String get version => _version;

  /// Asks the API for the published version. A failure changes nothing:
  /// consent is still recorded, against the version already known.
  static Future<void> refresh(ApiClient api) async {
    try {
      final body = (await api.get('/v1/legal/privacy')).body;
      final found = (body['document'] as Map?)?['version'];
      // The API takes at most 32 printable characters back.
      if (found is String &&
          found.trim().isNotEmpty &&
          found.trim().length <= 32) {
        _version = found.trim();
      }
    } on ApiFailure {
      // Keep what we have.
    }
  }

  /// For tests.
  static void reset() => _version = AppConfig.privacyNoticeFallback;
}
