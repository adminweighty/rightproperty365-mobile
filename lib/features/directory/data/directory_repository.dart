import '../../../core/api/api_client.dart';
import '../../listings/data/listing.dart';
import 'profile.dart';

/// One page of a directory's profiles. Sponsored profiles come first, as
/// the API orders them.
class DirectoryPage {
  const DirectoryPage({
    required this.info,
    required this.profiles,
    this.page = 1,
    this.total = 0,
    this.totalPages = 1,
  });

  final DirectoryInfo info;
  final List<Profile> profiles;
  final int page;
  final int total;
  final int totalPages;
}

/// A profile with what its page shows beside it.
class ProfileDetail {
  const ProfileDetail({
    required this.profile,
    this.agents = const [],
    this.listings = const [],
  });

  final Profile profile;

  /// An agency's agents.
  final List<ProfileRef> agents;

  /// The public listings the profile is marketing.
  final List<Listing> listings;
}

/// Where directory profiles come from. Screens only know this interface.
abstract interface class DirectoryRepository {
  /// The directories, with how many public profiles each has.
  Future<List<DirectoryInfo>> directories();

  /// One page of a directory.
  Future<DirectoryPage> ofKind(DirectoryKind kind, {int page = 1});

  /// A public profile, or null when there is none (404 or 410).
  Future<ProfileDetail?> find(DirectoryKind kind, String slug);
}

/// The public directory of the API: `GET /v1/directory`,
/// `/v1/directory/{kind}` and `/v1/directory/{kind}/{slug}`. Throws
/// [ApiFailure]. Offline, the API client answers with this phone's last
/// copy.
class ApiDirectoryRepository implements DirectoryRepository {
  ApiDirectoryRepository(this._api, {required this.apiBase});

  final ApiClient _api;
  final String apiBase;

  static const pageSize = 24;

  @override
  Future<List<DirectoryInfo>> directories() async {
    final body = (await _api.get('/v1/directory')).body;
    return [
      for (final kind in (body['kinds'] as List?) ?? const [])
        // A kind this version of the app does not know is skipped.
        ?DirectoryInfo.fromApi(kind),
    ];
  }

  @override
  Future<DirectoryPage> ofKind(DirectoryKind kind, {int page = 1}) async {
    final body = (await _api.get(
      Uri(
        path: '/v1/directory/${kind.slug}',
        queryParameters: {'page': '$page', 'page_size': '$pageSize'},
      ).toString(),
    )).body;
    final profiles = [
      for (final item in (body['items'] as List?) ?? const [])
        ?Profile.fromApi(item, apiBase: apiBase),
    ];
    return DirectoryPage(
      info:
          DirectoryInfo.fromApi(body['kind']) ??
          DirectoryInfo(
            kind: kind,
            title: kind.slug,
            singular: kind.slug,
            description: '',
          ),
      profiles: profiles,
      page: (body['page'] as num?)?.toInt() ?? page,
      total: (body['total'] as num?)?.toInt() ?? profiles.length,
      totalPages: (body['total_pages'] as num?)?.toInt() ?? 1,
    );
  }

  @override
  Future<ProfileDetail?> find(DirectoryKind kind, String slug) async {
    final Map<String, dynamic> body;
    try {
      body = (await _api.get(
        '/v1/directory/${kind.slug}/${Uri.encodeComponent(slug)}',
      )).body;
    } on ApiFailure catch (failure) {
      if (failure.status == 404 || failure.status == 410) return null;
      rethrow;
    }
    final json = body['profile'] is Map<String, dynamic>
        ? body['profile'] as Map<String, dynamic>
        : body;
    final profile = Profile.fromApi(json, apiBase: apiBase);
    if (profile == null) return null;
    return ProfileDetail(
      profile: profile,
      agents: [
        for (final agent in (json['agents'] as List?) ?? const [])
          ?ProfileRef.fromApi(agent, apiBase: apiBase),
      ],
      listings: [
        for (final item in (json['listings'] as List?) ?? const [])
          if (item is Map<String, dynamic>)
            Listing.fromApi(item, apiBase: apiBase),
      ],
    );
  }
}
