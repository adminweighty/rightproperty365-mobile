import '../../core/api/api_client.dart';
import '../admin/kit/admin_countries.dart';
import '../directory/data/profile.dart';

/// The Tradesmen directory and "List My Services in the Tradesmen
/// Directory" (API 0.68.0). A tradesman is reached only by enquiry: nothing
/// here carries a phone number, an email or a street address.

/// The directory kind whose public list is the Tradesmen screen.
const tradesmenKind = 'service-providers';

/// A category with the services under it, and how many public tradesmen
/// offer each (`GET /v1/tradesmen/services`).
class ServiceCategory {
  const ServiceCategory({
    required this.code,
    required this.label,
    this.description = '',
    this.count = 0,
    this.services = const [],
  });

  factory ServiceCategory.fromJson(Map<String, dynamic> json) =>
      ServiceCategory(
        code: '${json['code']}',
        label: json['label'] as String? ?? '${json['code']}',
        description: json['description'] as String? ?? '',
        count: (json['count'] as num?)?.toInt() ?? 0,
        services: [
          for (final s in (json['services'] as List?) ?? const [])
            if (s is Map<String, dynamic>)
              (
                code: '${s['code']}',
                label: s['label'] as String? ?? '${s['code']}',
                count: (s['count'] as num?)?.toInt() ?? 0,
              ),
        ],
      );

  final String code;
  final String label;
  final String description;
  final int count;
  final List<({String code, String label, int count})> services;
}

/// One service a tradesman offers, with its category.
class OfferedService {
  const OfferedService({
    required this.code,
    required this.label,
    required this.categoryCode,
    required this.categoryLabel,
    this.active = true,
  });

  factory OfferedService.fromJson(Map<String, dynamic> json) {
    final category = json['category'] as Map<String, dynamic>? ?? const {};
    return OfferedService(
      code: '${json['code']}',
      label: json['label'] as String? ?? '${json['code']}',
      categoryCode: '${category['code'] ?? ''}',
      categoryLabel: category['label'] as String? ?? '',
      active: json['active'] as bool? ?? true,
    );
  }

  final String code;
  final String label;
  final String categoryCode;
  final String categoryLabel;

  /// False when an administrator has since withdrawn the service: kept in
  /// the selection, not shown publicly.
  final bool active;
}

List<OfferedService> _services(Object? list) => [
  for (final s in (list as List?) ?? const [])
    if (s is Map<String, dynamic>) OfferedService.fromJson(s),
];

String? _place(Object? value) => switch (value) {
  {'label': final String label} when label.trim().isNotEmpty => label,
  {'name': final String name} when name.trim().isNotEmpty => name,
  final String text when text.trim().isNotEmpty => text,
  _ => null,
};

/// A public profile listed in the Tradesmen directory. Its [kind] is not
/// always `service-providers`: an agency that opted in keeps its own.
class Tradesman {
  const Tradesman({
    required this.kind,
    required this.slug,
    required this.name,
    this.role = '',
    this.description = '',
    this.city,
    this.region,
    this.country,
    this.verified = false,
    this.sponsored = false,
    this.logoUrl,
    this.rating,
    this.ratingCount = 0,
    this.services = const [],
  });

  factory Tradesman.fromJson(
    Map<String, dynamic> json, {
    required String apiBase,
  }) {
    final logo = (json['logo'] as Map?)?['url'] as String?;
    final rating = json['rating'] as Map?;
    final tradesman = json['tradesman'] as Map?;
    return Tradesman(
      kind: '${json['kind']}',
      slug: '${json['slug']}',
      name: json['name'] as String? ?? '',
      role: json['role'] as String? ?? '',
      description:
          json['description'] as String? ?? json['tagline'] as String? ?? '',
      city: _place(json['city']),
      region: _place(json['region']),
      country: _place(json['country']),
      verified: json['verified'] as bool? ?? false,
      sponsored: json['sponsored'] as bool? ?? false,
      logoUrl: logo == null || logo.isEmpty
          ? null
          : Uri.parse(apiBase).resolve(logo).toString(),
      rating: rating?['average'] as String?,
      ratingCount: (rating?['count'] as num?)?.toInt() ?? 0,
      services: _services(json['offered_services'] ?? tradesman?['services']),
    );
  }

  final String kind;
  final String slug;
  final String name;
  final String role;
  final String description;
  final String? city;
  final String? region;
  final String? country;
  final bool verified;

  /// Paid placement. Always labelled "Sponsored" wherever it is shown.
  final bool sponsored;
  final String? logoUrl;

  /// The average of the published reviews ("4.5"), or null.
  final String? rating;
  final int ratingCount;
  final List<OfferedService> services;

  /// "Harare, Zimbabwe": the town, the province and the country, as known.
  String get place => {?city, if (city == null) ?region, ?country}.join(', ');

  /// The kind, for an enquiry's `recipient.kind`.
  DirectoryKind? get directoryKind => DirectoryKind.fromSlug(kind);

  /// Up to two letters for the avatar, skipping "and".
  String get initials {
    final letters = name
        .split(' ')
        .where((w) => w.isNotEmpty && w.toLowerCase() != 'and')
        .map((w) => w[0])
        .join();
    return (letters.length > 2 ? letters.substring(0, 2) : letters)
        .toUpperCase();
  }

  /// The services under their categories, in the order given.
  Map<String, List<OfferedService>> get servicesByCategory {
    final out = <String, List<OfferedService>>{};
    for (final s in services) {
      (out[s.categoryLabel.isEmpty ? 'Services' : s.categoryLabel] ??= []).add(
        s,
      );
    }
    return out;
  }

  /// What an enquiry is addressed to: the same shape the directory uses.
  Profile toRecipient() => Profile(
    slug: slug,
    kind: directoryKind ?? DirectoryKind.serviceProviders,
    name: name,
    role: role,
    tagline: description,
    about: description,
    city: city ?? '',
    areas: const [],
    services: [for (final s in services) s.label],
    verified: verified,
  );
}

/// What the Tradesmen screen filters by. Empty values are left out.
class TradesmenFilters {
  const TradesmenFilters({
    this.category,
    this.service,
    this.q = '',
    this.country,
    this.region,
  });

  final String? category;
  final String? service;
  final String q;
  final String? country;
  final String? region;

  bool get isEmpty =>
      category == null &&
      service == null &&
      q.trim().isEmpty &&
      country == null &&
      region == null;

  Map<String, String> get query => {
    'category': ?category,
    'service': ?service,
    if (q.trim().isNotEmpty) 'q': q.trim(),
    'country': ?country,
    'region': ?region,
  };
}

/// One page of the directory.
class TradesmenPage {
  const TradesmenPage({
    required this.items,
    required this.page,
    required this.total,
    required this.totalPages,
  });

  final List<Tradesman> items;
  final int page;
  final int total;
  final int totalPages;
}

/// "This is for people who offer a service", and why. Null when open.
({String title, String body})? ineligibleMessage(String? reason) =>
    switch (reason) {
      'SEEKER_ONLY' => (
        title: 'This is for people who offer a service',
        body:
            'Your account is for finding property. To list services, add a '
            'professional or owner role to your account first.',
      ),
      'ROLE_NOT_VERIFIED' => (
        title: 'Your role is still being verified',
        body:
            'You can list your services as soon as we have verified your '
            'role. We will email you when that is done.',
      ),
      _ => null,
    };

/// The signed-in person's place in the directory
/// (`GET /v1/me/tradesman-listing`).
class MyTradesmanListing {
  const MyTradesmanListing({
    required this.eligible,
    this.reason,
    this.listed = false,
    this.needsBusiness = false,
    this.profile,
    this.services = const [],
    this.maxServices = 20,
    this.maxName = 120,
    this.maxDescription = 2000,
  });

  factory MyTradesmanListing.fromJson(Map<String, dynamic> json) {
    final profile = json['profile'] as Map?;
    final limits = json['limits'] as Map? ?? const {};
    return MyTradesmanListing(
      eligible: json['eligible'] as bool? ?? false,
      reason: json['reason'] as String?,
      listed: json['listed'] as bool? ?? false,
      needsBusiness: json['needs_business'] as bool? ?? false,
      profile: profile == null
          ? null
          : (
              kind: '${profile['kind']}',
              slug: '${profile['slug']}',
              name: profile['name'] as String? ?? '',
              public: profile['public'] as bool? ?? false,
            ),
      services: _services(json['services']),
      maxServices: (limits['services'] as num?)?.toInt() ?? 20,
      maxName: (limits['name'] as num?)?.toInt() ?? 120,
      maxDescription: (limits['description'] as num?)?.toInt() ?? 2000,
    );
  }

  final bool eligible;

  /// `SEEKER_ONLY` or `ROLE_NOT_VERIFIED` when not [eligible].
  final String? reason;
  final bool listed;

  /// No profile to reuse: the first save must send the business details.
  final bool needsBusiness;

  /// The public profile the listing uses. `public` false: saved, but not
  /// shown until the profile is.
  final ({String kind, String slug, String name, bool public})? profile;

  /// The selection, including services no longer offered.
  final List<OfferedService> services;
  final int maxServices;
  final int maxName;
  final int maxDescription;
}

/// The business details sent with the first save when there is no profile
/// to reuse.
class TradesmanBusiness {
  const TradesmanBusiness({
    required this.name,
    required this.description,
    required this.country,
    this.city = '',
    this.cityName = '',
    this.regionName = '',
  });

  final String name;
  final String description;
  final String country;

  /// A town picked from the API's places (its code). When set, the typed
  /// names are not sent.
  final String city;

  /// A town the list does not have, as typed, with its province.
  final String cityName;
  final String regionName;

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'description': description.trim(),
    'country': country,
    if (city.isNotEmpty)
      'city': city
    else ...{
      'city_name': cityName.trim(),
      if (regionName.trim().isNotEmpty) 'region_name': regionName.trim(),
    },
  };

  /// The checks made before asking the API, keyed by the form's field.
  Map<String, String> problems({
    required int maxName,
    required int maxDescription,
  }) {
    final out = <String, String>{};
    final n = name.trim();
    final d = description.trim();
    if (n.isEmpty) {
      out['name'] = 'Enter the name your business trades under.';
    } else if (n.length > maxName) {
      out['name'] = 'Use at most $maxName characters.';
    }
    if (d.isEmpty) {
      out['description'] = 'Say what you do, in a sentence or two.';
    } else if (d.length > maxDescription) {
      out['description'] = 'Use at most $maxDescription characters.';
    }
    if (country.isEmpty) {
      out['country'] = 'Choose the country you work in.';
    } else if (city.isEmpty && cityName.trim().isEmpty) {
      out['city'] = 'Enter your city or town.';
    }
    return out;
  }
}

/// "is required" becomes "Is required.": the API's field messages are
/// fragments.
String sentence(String message) {
  final text = message.trim();
  if (text.isEmpty) return text;
  final upper = text[0].toUpperCase() + text.substring(1);
  return RegExp(r'[.!?]$').hasMatch(upper) ? upper : '$upper.';
}

/// The API's field errors under the form's field names.
Map<String, String> businessFieldErrors(Map<String, String> fields) {
  final out = <String, String>{};
  for (final MapEntry(:key, :value) in fields.entries) {
    final field = switch (key) {
      'business.name' => 'name',
      'business.description' => 'description',
      'business.country' => 'country',
      'business.city' || 'business.city_name' => 'city',
      'services' => 'services',
      _ => null,
    };
    if (field != null) out[field] = sentence(value);
  }
  return out;
}

class TradesmenRepository {
  TradesmenRepository(this._api, {required this.apiBase});

  final ApiClient _api;
  final String apiBase;

  static const pageSize = 12;
  static const _mine = '/v1/me/tradesman-listing';

  /// The active categories that have an active service, in order.
  Future<List<ServiceCategory>> catalogue() async {
    final body = (await _api.get('/v1/tradesmen/services')).body;
    return [
      for (final c in (body['categories'] as List?) ?? const [])
        if (c is Map<String, dynamic>) ServiceCategory.fromJson(c),
    ];
  }

  /// One page of tradesmen. Sponsored first, then by name.
  Future<TradesmenPage> search(TradesmenFilters filters, {int page = 1}) async {
    final body = (await _api.get(
      Uri(
        path: '/v1/tradesmen',
        queryParameters: {
          ...filters.query,
          'page': '$page',
          'page_size': '$pageSize',
        },
      ).toString(),
    )).body;
    final items = [
      for (final t in (body['items'] as List?) ?? const [])
        if (t is Map<String, dynamic>) Tradesman.fromJson(t, apiBase: apiBase),
    ];
    return TradesmenPage(
      items: items,
      page: (body['page'] as num?)?.toInt() ?? page,
      total: (body['total'] as num?)?.toInt() ?? items.length,
      totalPages: (body['total_pages'] as num?)?.toInt() ?? 1,
    );
  }

  /// A public profile with the services it offers. Null when it is not
  /// public (404 or 410).
  Future<Tradesman?> profile(String kind, String slug) async {
    try {
      final body = (await _api.get(
        '/v1/directory/${Uri.encodeComponent(kind)}/${Uri.encodeComponent(slug)}',
      )).body;
      final json = body['profile'] is Map<String, dynamic>
          ? body['profile'] as Map<String, dynamic>
          : body;
      return Tradesman.fromJson(json, apiBase: apiBase);
    } on ApiFailure catch (f) {
      if (f.status == 404 || f.status == 410) return null;
      rethrow;
    }
  }

  /// Every country, by name, for the location filter and the business form.
  Future<List<({String code, String name})>> countries() async => [
    for (final c in await adminCountries(_api)) (code: c.code, name: c.name),
  ];

  /// Regions of [country] for the location filter. Empty when the API has
  /// none for it.
  Future<List<({String code, String label})>> regions(String country) async {
    final body = (await _api.get('/v1/reference/regions')).body;
    return [
      for (final r in (body['items'] as List?) ?? const [])
        if (r is Map<String, dynamic> && r['market_code'] == country)
          (
            code: '${r['code']}',
            label: r['label'] as String? ?? '${r['code']}',
          ),
    ];
  }

  /// The towns of [country] the API knows, in its order, each with the
  /// code of its province. Empty when it has none for that country.
  Future<List<({String code, String label, String? region})>> cities(
    String country,
  ) async {
    final body = (await _api.get('/v1/reference/cities')).body;
    return [
      for (final r in (body['items'] as List?) ?? const [])
        if (r is Map<String, dynamic> && r['market_code'] == country)
          (
            code: '${r['code']}',
            label: r['label'] as String? ?? '${r['code']}',
            region: r['parent_code'] as String?,
          ),
    ];
  }

  Future<MyTradesmanListing> mine() async =>
      MyTradesmanListing.fromJson((await _api.get(_mine)).body);

  /// Opts in, or replaces the selection. Throws [ApiFailure]: 400 on
  /// `services` or `business.*`, 403 `TRADESMEN_NOT_ELIGIBLE`.
  Future<MyTradesmanListing> save(
    List<String> services, {
    TradesmanBusiness? business,
  }) async => MyTradesmanListing.fromJson(
    (await _api.putJson(_mine, {
      'services': services,
      'business': ?business?.toJson(),
    })).body,
  );

  /// Opts out. The selection is kept for opting in again.
  Future<void> leave() async {
    await _api.delete(_mine);
  }
}
