import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

String _text(Object? v) => v is String ? v : '';
String? _maybe(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _intOrNull(Object? v) => v is num ? v.toInt() : null;
num? _num(Object? v) => v is num ? v : null;
Map<String, dynamic> _map(Object? v) =>
    v is Map<String, dynamic> ? v : const {};
List<Map<String, dynamic>> _maps(Object? v) => [
  for (final x in (v is List ? v : const []))
    if (x is Map<String, dynamic>) x,
];

/// The statuses the queue filters by, in order.
const developmentQueueStatuses = [
  'PENDING_REVIEW',
  'PUBLISHED',
  'REJECTED',
  'DRAFT',
];

const _moderationLabels = {
  'DRAFT': 'Draft',
  'PENDING_REVIEW': 'Waiting for review',
  'PUBLISHED': 'Published',
  'REJECTED': 'Rejected',
};

/// A review status in words.
String moderationLabel(String status) =>
    _moderationLabels[status] ?? sentenceFromCode(status);

/// The colour of a review status.
Tone moderationTone(String status) => switch (status) {
  'PUBLISHED' => Tone.success,
  'PENDING_REVIEW' => Tone.info,
  'REJECTED' => Tone.danger,
  _ => Tone.neutral,
};

const _constructionLabels = {
  'PLANNED': 'Planned',
  'UNDER_CONSTRUCTION': 'Under construction',
  'SELLING': 'Selling',
  'COMPLETED': 'Completed',
  'SOLD_OUT': 'Sold out',
};

/// A construction status: the API's label wins.
String constructionLabel(Coded status) => status.label.isNotEmpty
    ? status.label
    : (_constructionLabels[status.code] ?? sentenceFromCode(status.code));

/// The colour of a construction status.
Tone constructionTone(String code) => switch (code) {
  'SELLING' => Tone.success,
  'UNDER_CONSTRUCTION' => Tone.info,
  'COMPLETED' => Tone.primary,
  'SOLD_OUT' => Tone.neutral,
  _ => Tone.accent,
};

/// A code with the API's label.
typedef Coded = ({String code, String label});

Coded _coded(Object? v) {
  final m = _map(v);
  return (code: _text(m['code']), label: _text(m['label']));
}

/// A label with an optional code.
typedef Place = ({String? code, String label});

Place? _place(Object? v) => v is Map<String, dynamic>
    ? (code: _maybe(v['code']), label: _text(v['label']))
    : null;

/// When a project or phase is finished.
typedef Completion = ({String kind, String value, String label});

Completion? _completion(Object? v) => v is Map<String, dynamic>
    ? (
        kind: _text(v['kind']),
        value: _text(v['value']),
        label: _text(v['label']),
      )
    : null;

const _fullMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Q3 2027" or "30 June 2027": the API's label, else from the value.
String completionLabel(Completion c) {
  if (c.label.isNotEmpty) return c.label;
  final q = RegExp(r'^(\d{4})-Q([1-4])$').firstMatch(c.value);
  if (q != null) return 'Q${q[2]} ${q[1]}';
  final d = parseDay(c.value);
  if (d != null) return '${d.day} ${_fullMonths[d.month - 1]} ${d.year}';
  return c.value;
}

/// "Completion expected Q3 2027", "Completed 30 June 2027", "Completed".
String? completionText(String statusCode, Completion? c) {
  if (statusCode == 'COMPLETED') {
    return c == null ? 'Completed' : 'Completed ${completionLabel(c)}';
  }
  return c == null ? null : 'Completion expected ${completionLabel(c)}';
}

/// "85000" as "85,000"; the fraction kept as sent. Never a float.
String groupAmount(String amount) {
  final m = RegExp(r'^(-?)(\d+)(\.\d+)?$').firstMatch(amount.trim());
  if (m == null) return amount;
  final grouped = m[2]!.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${m[1]}$grouped${m[3] ?? ''}';
}

String _number(num n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toString();

/// A kind of unit in a phase.
class UnitType {
  const UnitType({
    required this.id,
    required this.name,
    this.bedrooms,
    this.bathrooms,
    this.sizeMin,
    this.sizeMax,
    this.onRequest = false,
    this.priceFrom,
    this.priceTo,
    this.currency,
    this.unitsTotal,
    this.unitsAvailable,
  });

  factory UnitType.fromJson(Map<String, dynamic> json) {
    final size = _map(json['size_m2']);
    final price = _map(json['price']);
    return UnitType(
      id: _text(json['id']),
      name: _text(json['name']),
      bedrooms: _intOrNull(json['bedrooms']),
      bathrooms: _intOrNull(json['bathrooms']),
      sizeMin: _num(size['min']),
      sizeMax: _num(size['max']),
      onRequest: price['on_request'] == true,
      priceFrom: _maybe(price['from']),
      priceTo: _maybe(price['to']),
      currency: _maybe(price['currency']),
      unitsTotal: _intOrNull(json['units_total']),
      unitsAvailable: _intOrNull(json['units_available']),
    );
  }

  final String id, name;
  final int? bedrooms, bathrooms;
  final num? sizeMin, sizeMax;
  final bool onRequest;

  /// Decimal strings.
  final String? priceFrom, priceTo, currency;
  final int? unitsTotal, unitsAvailable;

  /// "USD 85,000 – 120,000", "From USD 85,000", "Price on request".
  String get priceText {
    final from = priceFrom;
    if (onRequest || from == null) return 'Price on request';
    final cur = currency == null ? '' : '$currency ';
    final to = priceTo;
    if (to == null) return 'From $cur${groupAmount(from)}';
    if (to == from) return '$cur${groupAmount(from)}';
    return '$cur${groupAmount(from)} – ${groupAmount(to)}';
  }

  /// "Studio", "1 bedroom", "3 bedrooms".
  String? get bedroomsText => switch (bedrooms) {
    null => null,
    0 => 'Studio',
    final n => plural(n, 'bedroom'),
  };

  /// "180–210 m²", "From 180 m²", "Up to 210 m²", "180 m²".
  String? get sizeText {
    final a = sizeMin, b = sizeMax;
    if (a == null && b == null) return null;
    if (a != null && b != null) {
      return a == b ? '${_number(a)} m²' : '${_number(a)}–${_number(b)} m²';
    }
    return a != null ? 'From ${_number(a)} m²' : 'Up to ${_number(b!)} m²';
  }

  /// "All 12 units sold", "3 of 12 available", "3 available", "12 units".
  String? get availabilityText {
    final a = unitsAvailable, t = unitsTotal;
    if (a == 0) return t == null ? 'All units sold' : 'All $t units sold';
    if (a != null && t != null) return '$a of $t available';
    if (a != null) return '$a available';
    if (t != null) return plural(t, 'unit');
    return null;
  }

  /// "{name}: {price} · {bedrooms} · {size} · {availability}".
  String get line =>
      '$name: ${[priceText, ?bedroomsText, ?sizeText, ?availabilityText].join(' · ')}';
}

/// A phase of a project.
typedef Phase = ({
  String id,
  String name,
  Coded status,
  Completion? completion,
  List<UnitType> unitTypes,
});

/// A photo of a project.
typedef DevelopmentPhoto = ({
  String id,
  String url,
  String alt,
  bool approved,
  int position,
});

/// A listing linked to a project.
typedef LinkedListing = ({String title, String reference, bool public});

/// A development project, as a reviewer sees it.
class ManagedDevelopment {
  const ManagedDevelopment({
    required this.id,
    this.organisationId = '',
    this.developerName = '',
    this.developerVerified = false,
    this.marketCode = '',
    this.marketName = '',
    this.slug = '',
    this.name = '',
    this.summary = '',
    this.description = '',
    this.status = (code: '', label: ''),
    this.completion,
    this.moderationStatus = 'DRAFT',
    this.reviewReason,
    this.country = (code: '', label: ''),
    this.region,
    this.city,
    this.suburb,
    this.latitude,
    this.longitude,
    this.exact = false,
    this.cityName,
    this.amenities = const [],
    this.disclaimer = '',
    this.highlights = const [],
    this.videoUrl,
    this.photos = const [],
    this.phases = const [],
    this.linkedListings = const [],
    this.submittedAt,
    this.reviewedAt,
    this.updatedAt = '',
  });

  factory ManagedDevelopment.fromJson(Map<String, dynamic> json) {
    final developer = _map(json['developer']);
    final market = _map(json['market']);
    final location = _map(json['location']);
    final country = _map(location['country']);
    final coords = location['coordinates'];
    final invest = _map(json['investment_highlights']);
    final video = _map(json['video']);
    return ManagedDevelopment(
      id: _text(json['id']),
      organisationId: _text(json['organisation_id']),
      developerName: _text(developer['name']),
      developerVerified: developer['verified'] == true,
      marketCode: _text(market['code']),
      marketName: _text(market['name']),
      slug: _text(json['slug']),
      name: _text(json['name']),
      summary: _text(json['summary']),
      description: _text(json['description']),
      status: _coded(json['status']),
      completion: _completion(json['completion']),
      moderationStatus: _maybe(json['moderation_status']) ?? 'DRAFT',
      reviewReason: _maybe(json['review_reason']),
      country: (code: _maybe(country['code']), label: _text(country['name'])),
      region: _place(location['region']),
      city: _place(location['city']),
      suburb: _place(location['suburb']),
      latitude: coords is Map<String, dynamic>
          ? _num(coords['latitude'])
          : null,
      longitude: coords is Map<String, dynamic>
          ? _num(coords['longitude'])
          : null,
      exact: coords is Map<String, dynamic> && coords['precision'] == 'EXACT',
      cityName: _maybe(json['city_name']),
      amenities: [
        for (final a in _maps(json['amenities']))
          _maybe(a['label']) ?? sentenceFromCode(_text(a['code'])),
      ],
      disclaimer: _text(invest['disclaimer']),
      highlights: [
        for (final h in _maps(invest['items']))
          (label: _text(h['label']), value: _text(h['value'])),
      ],
      videoUrl: _maybe(video['watch_url']),
      photos: [
        for (final p in _maps(json['photos']))
          (
            id: _text(p['id']),
            url: _text(p['url']),
            alt: _text(p['alt']),
            approved: p['approved'] != false,
            position: _intOrNull(p['position']) ?? 0,
          ),
      ]..sort((a, b) => a.position.compareTo(b.position)),
      phases: [
        for (final p in _maps(json['phases']))
          (
            id: _text(p['id']),
            name: _text(p['name']),
            status: _coded(p['status']),
            completion: _completion(p['completion']),
            unitTypes: [
              for (final u in _maps(p['unit_types'])) UnitType.fromJson(u),
            ],
          ),
      ],
      linkedListings: [
        for (final l in _maps(json['linked_listings']))
          (
            title: _text(l['title']),
            reference: _text(l['reference']),
            public: l['public'] == true,
          ),
      ],
      submittedAt: _maybe(json['submitted_at']),
      reviewedAt: _maybe(json['reviewed_at']),
      updatedAt: _text(json['updated_at']),
    );
  }

  final String id, organisationId, developerName;
  final bool developerVerified;
  final String marketCode, marketName, slug, name, summary, description;
  final Coded status;
  final Completion? completion;
  final String moderationStatus;
  final String? reviewReason;
  final Place country;
  final Place? region, city, suburb;
  final num? latitude, longitude;
  final bool exact;
  final String? cityName;
  final List<String> amenities;
  final String disclaimer;
  final List<({String label, String value})> highlights;
  final String? videoUrl;
  final List<DevelopmentPhoto> photos;
  final List<Phase> phases;
  final List<LinkedListing> linkedListings;
  final String? submittedAt, reviewedAt;
  final String updatedAt;

  /// The name, or "Untitled project".
  String get title => name.isEmpty ? 'Untitled project' : name;

  /// "Developer (Verified)".
  String get developerText =>
      '$developerName (${developerVerified ? 'Verified' : 'Not verified'})';

  /// "Suburb, City" or "City, Country"; else the typed city or the market.
  String get placeText {
    final s = suburb?.label ?? '', c = city?.label ?? '';
    if (s.isNotEmpty && c.isNotEmpty) return '$s, $c';
    if (c.isNotEmpty && country.label.isNotEmpty) {
      return '$c, ${country.label}';
    }
    return cityName ?? marketName;
  }

  /// Suburb, city, region and country, or the typed city, or the market.
  String get fullPlaceText {
    final parts = [
      for (final p in [
        suburb?.label,
        city?.label,
        region?.label,
        country.label,
      ])
        if (p != null && p.isNotEmpty) p,
    ];
    if (city != null && parts.isNotEmpty) return parts.join(', ');
    return cityName ?? (parts.isNotEmpty ? parts.join(', ') : marketName);
  }

  int get unitTypeCount => phases.fold(0, (sum, p) => sum + p.unitTypes.length);
}

/// The words for a decision that failed.
const selfReviewText =
    'You cannot review this project: you belong to its organisation, or you '
    'created or submitted it. Another reviewer must decide.';
const developmentConflictText =
    'This project is no longer waiting for review. It has been read again.';

/// The development review requests of the API.
class DevelopmentReviewsAdmin {
  const DevelopmentReviewsAdmin(this.api);
  final ApiClient api;

  /// `GET /v1/admin/developments`, 20 a page.
  Future<Paged<ManagedDevelopment>> list({
    required String status,
    String? market,
    int page = 1,
  }) async {
    final r = await api.get(
      withQuery('/v1/admin/developments', {
        'page_size': 20,
        'status': status,
        'market': market?.toUpperCase(),
        'page': page > 1 ? page : null,
      }),
    );
    return Paged.fromJson(r.body, ManagedDevelopment.fromJson);
  }

  /// `GET /v1/admin/developments/{id}`.
  Future<ManagedDevelopment> read(String id) async {
    final r = await api.get('/v1/admin/developments/$id');
    return ManagedDevelopment.fromJson(_map(r.body['development']));
  }

  /// Publishes it, with its photos.
  Future<ManagedDevelopment> approve(String id) async {
    final r = await api.post('/v1/admin/developments/$id/approve');
    return ManagedDevelopment.fromJson(_map(r.body['development']));
  }

  /// Rejects it with a reason the developer sees.
  Future<ManagedDevelopment> reject(String id, String reason) async {
    final r = await api.postJson('/v1/admin/developments/$id/reject', {
      'reason': reason,
    });
    return ManagedDevelopment.fromJson(_map(r.body['development']));
  }
}
