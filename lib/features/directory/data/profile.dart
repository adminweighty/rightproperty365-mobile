import '../../../core/terminology.dart';

/// The public directories, in the order they are shown. [slug] is the value used by the web routes and
/// by the API's `recipient.kind`.
enum DirectoryKind {
  agencies('agencies'),
  agents('agents'),
  propertyManagers('property-managers'),
  developers('developers'),
  hosts('hosts'),
  serviceProviders('service-providers'),
  solicitors('solicitors');

  const DirectoryKind(this.slug);
  final String slug;

  static DirectoryKind? fromSlug(String? slug) {
    for (final kind in values) {
      if (kind.slug == slug) return kind;
    }
    return null;
  }
}

/// Title and description of one directory.
class DirectoryInfo {
  const DirectoryInfo({
    required this.kind,
    required this.title,
    required this.singular,
    required this.description,
    this.count,
  });

  /// One entry of `GET /v1/directory` (`kinds`), or the `kind` of a
  /// directory's list. Null for a kind this version of the app does not
  /// know.
  static DirectoryInfo? fromApi(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final code = json['code'] as String?;
    final kind = DirectoryKind.fromSlug(code);
    if (kind == null) return null;
    return DirectoryInfo(
      kind: kind,
      title: directoryTitles[code]?.title ?? json['label'] as String? ?? '',
      singular:
          directoryTitles[code]?.singular ??
          json['singular_label'] as String? ??
          '',
      description: json['description'] as String? ?? '',
      count: (json['count'] as num?)?.toInt(),
    );
  }

  final DirectoryKind kind;
  final String title;
  final String singular;
  final String description;

  /// How many public profiles the directory has; null when not known.
  final int? count;
}

String _label(Object? value) => switch (value) {
  {'label': final String label} => label,
  {'name': final String name} => name,
  final String text => text,
  _ => '',
};

String? _logoUrl(Object? logo, String apiBase) {
  final url = logo is Map ? logo['url'] as String? : null;
  if (url == null || url.isEmpty) return null;
  return Uri.parse(apiBase).resolve(url).toString();
}

/// Up to two letters for an avatar, skipping "and".
String initialsOf(String name) {
  final letters = name
      .split(' ')
      .where((word) => word.isNotEmpty && word.toLowerCase() != 'and')
      .map((word) => word[0])
      .join();
  return (letters.length > 2 ? letters.substring(0, 2) : letters).toUpperCase();
}

/// A link to a profile: who it is and where its page is. Listings name
/// their agency and agent this way, and a profile its agents and agency.
class ProfileRef {
  const ProfileRef({
    required this.kind,
    required this.slug,
    required this.name,
    this.verified = false,
    this.logoUrl,
  });

  /// Null when [json] is not a profile of a kind this app knows.
  static ProfileRef? fromApi(Object? json, {required String apiBase}) {
    if (json is! Map<String, dynamic>) return null;
    final kind = DirectoryKind.fromSlug(json['kind'] as String?);
    final slug = json['slug'] as String?;
    if (kind == null || slug == null || slug.isEmpty) return null;
    return ProfileRef(
      kind: kind,
      slug: slug,
      name: json['name'] as String? ?? '',
      verified: json['verified'] == true,
      logoUrl: _logoUrl(json['logo'], apiBase),
    );
  }

  final DirectoryKind kind;
  final String slug;
  final String name;
  final bool verified;
  final String? logoUrl;
}

class Offering {
  const Offering(this.name, this.description);
  final String name;
  final String description;
}

/// A directory entry: an agency, agent, developer, property manager, host or
/// service provider. It deliberately has no phone number or email address;
/// contact is by enquiry only.
class Profile {
  const Profile({
    required this.slug,
    required this.kind,
    required this.name,
    required this.role,
    required this.tagline,
    required this.about,
    required this.city,
    required this.areas,
    required this.services,
    required this.verified,
    this.category,
    this.offerings = const [],
    this.sponsored = false,
    this.since,
    this.agency,
    this.logoUrl,
    this.listingCount = 0,
  });

  /// A public profile of `GET /v1/directory/{kind}` and
  /// `/v1/directory/{kind}/{slug}`. Null for a kind this version of the
  /// app does not know. It carries no phone number, email or address: the
  /// API sends none.
  static Profile? fromApi(Object? json, {required String apiBase}) {
    if (json is! Map<String, dynamic>) return null;
    final kind = DirectoryKind.fromSlug(json['kind'] as String?);
    final slug = json['slug'] as String?;
    if (kind == null || slug == null || slug.isEmpty) return null;
    List<String> words(Object? list) => [
      for (final item in (list as List?) ?? const [])
        if (_label(item).isNotEmpty) _label(item),
    ];
    final city = _label(json['city']);
    final trade = _label(json['trade']);
    return Profile(
      slug: slug,
      kind: kind,
      name: json['name'] as String? ?? '',
      role: json['role'] as String? ?? '',
      tagline: json['tagline'] as String? ?? '',
      about: json['description'] as String? ?? '',
      city: city.isEmpty ? _label(json['country']) : city,
      areas: words(json['areas']),
      services: words(json['services']),
      category: trade.isEmpty ? null : trade,
      offerings: [
        for (final o in (json['offerings'] as List?) ?? const [])
          if (o is Map<String, dynamic>)
            Offering(
              o['name'] as String? ?? '',
              o['description'] as String? ?? '',
            ),
      ],
      verified: json['verified'] == true,
      sponsored: json['sponsored'] == true,
      since: (json['since'] as num?)?.toInt(),
      agency: ProfileRef.fromApi(json['agency'], apiBase: apiBase),
      logoUrl: _logoUrl(json['logo'], apiBase),
      listingCount: (json['listing_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String slug;
  final DirectoryKind kind;
  final String name;

  /// Job title for people, speciality for businesses.
  final String role;
  final String tagline;
  final String about;
  final String city;
  final List<String> areas;
  final List<String> services;

  /// Service providers only: the trade they are listed under.
  final String? category;
  final List<Offering> offerings;
  final bool verified;

  /// Paid placement. Always labelled "Sponsored" wherever it is shown.
  final bool sponsored;
  final int? since;

  /// For agents: the agency they work for.
  final ProfileRef? agency;

  /// The profile's logo, served by the API; null when it has none.
  final String? logoUrl;

  /// How many public listings the profile is marketing.
  final int listingCount;

  String? get agencySlug => agency?.slug;

  /// Up to two letters for the avatar, skipping "and".
  String get initials => initialsOf(name);

  /// This profile as a link.
  ProfileRef get ref => ProfileRef(
    kind: kind,
    slug: slug,
    name: name,
    verified: verified,
    logoUrl: logoUrl,
  );
}

/// Service providers of one trade.
class TradeGroup {
  const TradeGroup(this.category, this.entries);
  final String category;
  final List<Profile> entries;
}
