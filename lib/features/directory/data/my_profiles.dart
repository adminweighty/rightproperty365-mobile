import '../../../core/api/api_client.dart';

/// A directory profile the signed-in person may manage: the business
/// profiles of the organisations they own or manage, and their own agent
/// profile (`GET /v1/me/profiles`).
class ManagedProfile {
  const ManagedProfile({
    required this.kind,
    required this.slug,
    required this.name,
    required this.public,
    this.logoUrl,
  });

  factory ManagedProfile.fromJson(
    Map<String, dynamic> json, {
    required String apiBase,
  }) {
    final logo = (json['logo'] as Map?)?['url'] as String?;
    return ManagedProfile(
      kind: json['kind'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      name: json['name'] as String? ?? '',
      public: json['verified'] == true,
      logoUrl: logo == null || logo.isEmpty
          ? null
          : Uri.parse(apiBase).resolve(logo).toString(),
    );
  }

  /// The directory's slug, such as `agencies`.
  final String kind;
  final String slug;
  final String name;

  /// Whether the profile is in the public directory now.
  final bool public;
  final String? logoUrl;
}

/// The API's limits for a logo (PNG or JPEG, at most 2 MB, each side
/// between 128 and 4096 pixels).
const maxLogoBytes = 2 * 1024 * 1024;

/// "image/png" or "image/jpeg" from the first bytes, or null for anything
/// else. The API checks again; this saves an upload that would be refused.
String? logoContentType(List<int> bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  return null;
}

/// Why [bytes] cannot be a logo, or null.
String? logoProblem(List<int> bytes) {
  if (logoContentType(bytes) == null) {
    return 'A logo must be a PNG or JPEG picture.';
  }
  if (bytes.length > maxLogoBytes) {
    return 'That picture is larger than 2 MB. Choose a smaller one.';
  }
  return null;
}

class MyProfilesRepository {
  MyProfilesRepository(this._api, {required this.apiBase});

  final ApiClient _api;
  final String apiBase;

  static String _logo(ManagedProfile p) =>
      '/v1/me/profiles/${Uri.encodeComponent(p.kind)}/'
      '${Uri.encodeComponent(p.slug)}/logo';

  Future<List<ManagedProfile>> mine() async {
    final body = (await _api.get('/v1/me/profiles')).body;
    return [
      for (final p in (body['profiles'] as List?) ?? const [])
        if (p is Map<String, dynamic>)
          ManagedProfile.fromJson(p, apiBase: apiBase),
    ];
  }

  /// Replaces the logo. Throws [ApiFailure] with words for the person.
  Future<ManagedProfile> setLogo(
    ManagedProfile profile,
    List<int> bytes, {
    required String fileName,
  }) async {
    try {
      final body = (await _api.putFile(
        _logo(profile),
        field: 'file',
        bytes: bytes,
        fileName: fileName,
        contentType: logoContentType(bytes),
      )).body;
      return ManagedProfile.fromJson(
        body['profile'] as Map<String, dynamic>,
        apiBase: apiBase,
      );
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  /// Removes the logo; a profile without one is not an error.
  Future<void> removeLogo(ManagedProfile profile) async {
    try {
      await _api.delete(_logo(profile));
    } on ApiFailure catch (failure) {
      if (failure.code == 'LOGO_NOT_FOUND') return;
      throw _explained(failure);
    }
  }

  static ApiFailure _explained(ApiFailure failure) {
    if (failure.isNetwork) return failure;
    return switch (failure.code) {
      'FILE_TOO_LARGE' => failure.withMessage(
        'That picture is larger than 2 MB. Choose a smaller one.',
      ),
      'UNSUPPORTED_FILE_TYPE' => failure.withMessage(
        'A logo must be a PNG or JPEG picture.',
      ),
      'VALIDATION_FAILED' => failure.withMessage(
        failure.fields['file'] == null
            ? 'That picture cannot be used as a logo.'
            : 'That picture cannot be used: ${failure.fields['file']}. '
                  'Each side must be between 128 and 4096 pixels.',
      ),
      _ when failure.status == 403 => failure.withMessage(
        'Your role in this team may not change its logo. Ask the '
        'Principal or a manager.',
      ),
      _ when failure.status == 404 => failure.withMessage(
        'We could not find that profile. Refresh and try again.',
      ),
      _ => failure,
    };
  }
}
