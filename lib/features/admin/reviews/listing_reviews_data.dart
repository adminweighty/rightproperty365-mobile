import 'dart:convert';

import '../../../core/api/api_client.dart';
import '../billing/packages_data.dart' show MarketUsage;
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

export '../billing/packages_data.dart' show MarketUsage;

/// The statuses a reviewer filters the queue by, the default first.
const reviewQueueStatuses = [
  'PENDING_REVIEW',
  'CHANGES_REQUESTED',
  'REJECTED',
  'PUBLISHED',
  'DRAFT',
  'ARCHIVED',
  'EXPIRED',
];

const _statusLabels = {
  'DRAFT': 'Draft',
  'PENDING_REVIEW': 'Waiting for review',
  'CHANGES_REQUESTED': 'Changes requested',
  'REJECTED': 'Rejected',
  'PUBLISHED': 'Published',
  'EXPIRED': 'Expired',
  'ARCHIVED': 'Archived',
  'PAUSED': 'Paused',
  'SOLD': 'Sold',
  'LET': 'Let',
  'CLOSED': 'Closed',
};

/// A listing status in words; an unknown code as it came.
String listingStatusText(String code) => _statusLabels[code] ?? code;

/// The colour of a listing status.
Tone listingStatusTone(String code) => switch (code) {
  'PENDING_REVIEW' || 'SOLD' || 'LET' => Tone.info,
  'CHANGES_REQUESTED' || 'EXPIRED' || 'PAUSED' => Tone.warning,
  'REJECTED' => Tone.danger,
  'PUBLISHED' => Tone.success,
  _ => Tone.neutral,
};

/// The badge of a review kind: words and tone, or null for none.
(String, Tone)? reviewKindBadge(String? kind) => switch (kind) {
  'EDIT' => ('Changes to a public listing', Tone.accent),
  'NEW' => ('New listing', Tone.primary),
  _ => null,
};

/// The field names of the changes table.
const listingFieldLabels = {
  'title': 'Title',
  'summary': 'Summary',
  'description': 'Description',
  'deal': 'For sale or to rent',
  'category': 'Category',
  'property_type': 'Property type',
  'price': 'Price',
  'price_period': 'Charged',
  'country': 'Country',
  'city': 'City or town',
  'suburb': 'Suburb',
  'city_name': 'City or town (typed)',
  'region_name': 'Region or province (typed)',
  'bedrooms': 'Bedrooms',
  'bathrooms': 'Bathrooms',
  'floor_area': 'Floor area',
  'land_area': 'Land area',
  'features': 'Features',
  'max_guests': 'Guests, at most',
  'min_nights': 'Shortest stay',
  'youtube_url': 'YouTube video tour',
  'youtube_video_id': 'YouTube video tour',
  'youtube_start_seconds': 'Video starts at',
  'latitude': 'Latitude',
  'longitude': 'Longitude',
  'location_precision': 'Shown on the map as',
};

/// Whether a changed field is part of the video tour.
bool isVideoField(String field) => field.startsWith('youtube_');

/// Whether a changed field is part of the place on the map.
bool isLocationField(String field) =>
    field == 'latitude' ||
    field == 'longitude' ||
    field == 'location_precision';

/// The category of short stays.
const shortStay = 'short-stay';

/// A timeline entry in words.
String timelineText(String action, String? kind) {
  final edit = kind == 'EDIT';
  return switch (action) {
    'CREATED' => 'Created',
    'SUBMITTED' => edit ? 'Changes sent for review' : 'Sent for review',
    'APPROVED' => edit ? 'Changes approved' : 'Approved and published',
    'CHANGES_REQUESTED' => 'Changes requested',
    'REJECTED' => edit ? 'Changes not approved' : 'Rejected',
    'ARCHIVED' => 'Archived',
    'RELISTED' => 'Relisted',
    'EXPIRED' => 'Expired',
    'PAUSED' => 'Paused',
    'RESUMED' => 'Resumed',
    'MARKED_SOLD' => 'Marked as sold',
    'MARKED_LET' => 'Marked as let',
    'CLOSED' => 'Closed',
    _ => action,
  };
}

/// "Approximate area (about 1 km)" or "Exact pin".
String locationPrecisionText(Object? precision) =>
    precision == 'APPROXIMATE' ? 'Approximate area (about 1 km)' : 'Exact pin';

/// A start time as a clock: 65 → "1:05", 3723 → "1:02:03"; null for none.
String? formatStart(num? seconds) {
  if (seconds == null || seconds <= 0) return null;
  final total = seconds.floor();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String pad(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${pad(m)}:${pad(s)}' : '$m:${pad(s)}';
}

/// "Starts at 1:05", or null when the video starts at the beginning.
String? startText(num? seconds) {
  final clock = formatStart(seconds);
  return clock == null ? null : 'Starts at $clock';
}

/// Whether [id] looks like a YouTube video id.
bool isYouTubeId(String? id) =>
    id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id);

/// "1,250 m²".
String formatArea(num squareMetres) {
  final whole = squareMetres == squareMetres.roundToDouble();
  final text = whole
      ? squareMetres.round().toString()
      : squareMetres.toString();
  final parts = text.split('.');
  final grouped = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${parts.length > 1 ? '$grouped.${parts[1]}' : grouped} m²';
}

/// A listing price: "USD 385,000", with pence only when there are any.
String listingMoney(String amount, String currency) {
  final text = moneyText(amount, currency, decimals: 0);
  return text.replaceFirst(RegExp(r'\.0+$'), '');
}

/// The labels of the codes a listing carries, read from the reference data
/// and the countries. Missing labels fall back to the code.
class ListingLabels {
  const ListingLabels({
    this.deals = const {},
    this.categories = const {},
    this.propertyTypes = const {},
    this.periods = const {},
    this.features = const {},
    this.countries = const {},
    this.regions = const {},
    this.cities = const {},
    this.suburbs = const {},
  });

  /// Reads `sets` of `GET /v1/reference` (or `data.sets`).
  factory ListingLabels.fromReference(
    Map<String, dynamic> body, {
    Map<String, String> countries = const {},
  }) {
    final data = body['data'];
    final raw =
        body['sets'] ?? (data is Map<String, dynamic> ? data['sets'] : null);
    final sets = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    Map<String, String> read(String name) => {
      for (final i in (sets[name] is List ? sets[name] as List : const []))
        if (i is Map<String, dynamic> && i['code'] is String)
          i['code'] as String: i['label'] as String? ?? i['code'] as String,
    };
    return ListingLabels(
      deals: read('deal_types'),
      categories: read('property_categories'),
      propertyTypes: read('property_types'),
      periods: read('price_periods'),
      features: read('listing_features'),
      regions: read('regions'),
      cities: read('cities'),
      suburbs: read('suburbs'),
      countries: countries,
    );
  }

  final Map<String, String> deals;
  final Map<String, String> categories;
  final Map<String, String> propertyTypes;
  final Map<String, String> periods;
  final Map<String, String> features;
  final Map<String, String> countries;
  final Map<String, String> regions;
  final Map<String, String> cities;
  final Map<String, String> suburbs;

  /// The label of [code] in [list], else the code.
  static String label(Map<String, String> list, Object? code) =>
      code is String ? (list[code] ?? code) : '';

  /// "per month": the label of a price period, else "per {code}".
  String period(String code) => periods[code] ?? 'per $code';
}

/// A field's value in words, for the preview and the before and after list.
String describeValue(
  String field,
  Object? value,
  ListingLabels labels, {
  String? period,
}) {
  if (value == null || value == '') return 'Not set';
  String label(Map<String, String> list) => ListingLabels.label(list, value);
  switch (field) {
    case 'price':
      if (value is! Map) return 'Not set';
      final amount = value['amount'];
      if (amount == null || '$amount'.isEmpty) return 'Not set';
      final money = listingMoney('$amount', '${value['currency'] ?? ''}');
      return period == null || period.isEmpty
          ? money
          : '$money ${labels.period(period)}';
    case 'features':
      return value is List && value.isNotEmpty
          ? value.map((c) => ListingLabels.label(labels.features, c)).join(', ')
          : 'None';
    case 'deal':
      return label(labels.deals);
    case 'category':
      return label(labels.categories);
    case 'property_type':
      return label(labels.propertyTypes);
    case 'price_period':
      return label(labels.periods);
    case 'country':
      return label(labels.countries);
    case 'city':
      return label(labels.cities);
    case 'suburb':
      return label(labels.suburbs);
    case 'floor_area' || 'land_area':
      return value is num ? formatArea(value) : '$value';
    case 'youtube_start_seconds':
      return value is num ? (formatStart(value) ?? 'From the start') : '$value';
    case 'min_nights':
      return value is num
          ? '$value ${value == 1 ? 'night' : 'nights'}'
          : '$value';
    case 'latitude' || 'longitude':
      return value is num ? value.toStringAsFixed(6) : '$value';
    case 'location_precision':
      return locationPrecisionText(value);
    default:
      return value is Map || value is List ? jsonEncode(value) : '$value';
  }
}

String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _int(Object? v) => v is num ? v.toInt() : null;
double? _num(Object? v) => v is num ? v.toDouble() : null;
Map<String, dynamic> _map(Object? v) =>
    v is Map<String, dynamic> ? v : const <String, dynamic>{};
List<Map<String, dynamic>> _maps(Object? v) => [
  for (final i in (v is List ? v : const []))
    if (i is Map<String, dynamic>) i,
];

/// The advertiser of a listing as the queue shows it.
class QueueAdvertiser {
  const QueueAdvertiser({
    required this.type,
    required this.name,
    required this.verified,
  });

  factory QueueAdvertiser.fromJson(Map<String, dynamic> j) => QueueAdvertiser(
    type: j['type'] as String? ?? '',
    name: j['name'] as String? ?? '',
    verified: j['verified'] as bool? ?? false,
  );

  /// agency or private_seller.
  final String type;
  final String name;
  final bool verified;
}

/// One listing waiting in the review queue.
class ListingQueueItem {
  const ListingQueueItem({
    required this.id,
    required this.reference,
    required this.title,
    required this.status,
    this.revisionStatus,
    this.reviewKind,
    this.countryCode = '',
    this.countryName = '',
    this.submittedAt,
    this.updatedAt = '',
    required this.advertiser,
    this.photoCount = 0,
    this.pendingPhotoCount = 0,
  });

  factory ListingQueueItem.fromJson(Map<String, dynamic> j) {
    final country = _map(j['country']);
    return ListingQueueItem(
      id: j['id'] as String? ?? '',
      reference: j['reference'] as String? ?? '',
      title: j['title'] as String? ?? '',
      status: j['status'] as String? ?? '',
      revisionStatus: _str(j['revision_status']),
      reviewKind: _str(j['review_kind']),
      countryCode: country['code'] as String? ?? '',
      countryName:
          country['name'] as String? ?? country['code'] as String? ?? '',
      submittedAt: _str(j['submitted_at']),
      updatedAt: j['updated_at'] as String? ?? '',
      advertiser: QueueAdvertiser.fromJson(_map(j['advertiser'])),
      photoCount: _int(j['photo_count']) ?? 0,
      pendingPhotoCount: _int(j['pending_photo_count']) ?? 0,
    );
  }

  final String id;
  final String reference;

  /// The proposed title.
  final String title;
  final String status;

  /// The status of waiting changes to a public listing.
  final String? revisionStatus;

  /// NEW, EDIT or null.
  final String? reviewKind;
  final String countryCode;
  final String countryName;
  final String? submittedAt;
  final String updatedAt;
  final QueueAdvertiser advertiser;
  final int photoCount;
  final int pendingPhotoCount;

  /// The status the badge shows: the changes' status for an edit.
  String get shownStatus =>
      reviewKind == 'EDIT' && revisionStatus != null ? revisionStatus! : status;
}

/// What a listing says: the working copy, or the public one.
class ListingContent {
  const ListingContent(this.raw);

  factory ListingContent.fromJson(Map<String, dynamic>? j) =>
      ListingContent(j ?? const {});

  /// The fields as the API sent them, for the before and after list.
  final Map<String, dynamic> raw;

  String get title => raw['title'] as String? ?? '';
  String get summary => raw['summary'] as String? ?? '';
  String get description => raw['description'] as String? ?? '';
  String? get deal => _str(raw['deal']);
  String? get category => _str(raw['category']);
  String? get propertyType => _str(raw['property_type']);
  Map<String, dynamic> get price => _map(raw['price']);
  String? get pricePeriod => _str(raw['price_period']);
  String? get country => _str(raw['country']);
  String? get city => _str(raw['city']);
  String? get suburb => _str(raw['suburb']);
  String? get cityName => _str(raw['city_name']);
  String? get regionName => _str(raw['region_name']);
  int? get bedrooms => _int(raw['bedrooms']);
  int? get bathrooms => _int(raw['bathrooms']);
  num? get floorArea => raw['floor_area'] as num?;
  num? get landArea => raw['land_area'] as num?;
  List<String> get features => [
    for (final f in (raw['features'] is List ? raw['features'] as List : []))
      if (f is String) f,
  ];
  int? get maxGuests => _int(raw['max_guests']);
  int? get minNights => _int(raw['min_nights']);
  String? get youtubeVideoId => _str(raw['youtube_video_id']);
  num? get youtubeStartSeconds => raw['youtube_start_seconds'] as num?;
  double? get latitude => _num(raw['latitude']);
  double? get longitude => _num(raw['longitude']);
  String get locationPrecision =>
      raw['location_precision'] as String? ?? 'EXACT';

  /// Whether this is a short stay.
  bool get isShortStay => category == shortStay;
}

/// A photo of a listing.
class ManagedPhoto {
  const ManagedPhoto({
    required this.id,
    this.position = 0,
    this.alt = '',
    this.status = 'APPROVED',
    this.url = '',
    this.largeUrl,
  });

  factory ManagedPhoto.fromJson(Map<String, dynamic> j) {
    String? large;
    for (final v in _maps(j['variants'])) {
      if (v['size'] == 'large') large = _str(v['url']);
    }
    return ManagedPhoto(
      id: j['id'] as String? ?? '',
      position: _int(j['position']) ?? 0,
      alt: j['alt'] as String? ?? '',
      status: j['status'] as String? ?? 'APPROVED',
      url: j['url'] as String? ?? '',
      largeUrl: large,
    );
  }

  final String id;
  final int position;
  final String alt;

  /// APPROVED or PENDING_REVIEW (not public until approved).
  final String status;

  /// Relative to the API's address.
  final String url;
  final String? largeUrl;

  bool get waiting => status == 'PENDING_REVIEW';
}

/// One step in a listing's history.
class TimelineEntry {
  const TimelineEntry({
    required this.action,
    this.toStatus,
    this.reviewKind,
    this.reason,
    this.actor = 'SYSTEM',
    this.at = '',
  });

  factory TimelineEntry.fromJson(Map<String, dynamic> j) => TimelineEntry(
    action: j['action'] as String? ?? '',
    toStatus: _str(j['to_status']),
    reviewKind: _str(j['review_kind']),
    reason: _str(j['reason']),
    actor: j['actor'] as String? ?? 'SYSTEM',
    at: j['at'] as String? ?? '',
  );

  final String action;
  final String? toStatus;
  final String? reviewKind;
  final String? reason;

  /// ADVERTISER, REVIEWER or SYSTEM.
  final String actor;
  final String at;

  String get actorText => switch (actor) {
    'REVIEWER' => 'Reviewer',
    'ADVERTISER' => 'Advertiser',
    _ => 'System',
  };
}

/// A hint that a listing is worth a closer look. It blocks nothing.
class ListingFlag {
  const ListingFlag({required this.code, required this.text, this.other});

  factory ListingFlag.fromJson(Map<String, dynamic> j) => ListingFlag(
    code: j['code'] as String? ?? '',
    text: j['text'] as String? ?? '',
    other: _str(j['other_reference']),
  );

  final String code;
  final String text;

  /// The reference of the other listing, for a possible duplicate.
  final String? other;

  String get line => other == null ? text : '$text (see $other)';
}

/// One changed field of a public listing.
typedef FieldChange = ({String field, Object? before, Object? after});

/// Waiting changes to a public listing.
class PendingChanges {
  const PendingChanges({required this.status, required this.statusLabel});

  factory PendingChanges.fromJson(Map<String, dynamic> j) {
    final status = j['status'] as String? ?? '';
    return PendingChanges(
      status: status,
      statusLabel: _str(j['status_label']) ?? listingStatusText(status),
    );
  }

  final String status;
  final String statusLabel;
}

/// A listing as a reviewer sees it, with what can be decided.
class AdminListing {
  const AdminListing({
    required this.id,
    required this.reference,
    required this.status,
    required this.statusLabel,
    required this.content,
    this.isPublic = false,
    this.reviewKind,
    this.live,
    this.changes = const [],
    this.photosAdded = 0,
    this.altsChanged = 0,
    this.decisions = const [],
    this.flags = const [],
    this.submittedAt,
    this.pendingChanges,
    this.photos = const [],
    this.ready = true,
    this.missing = const [],
    this.ownerType = '',
    this.organisationId,
    this.advertiserName = '',
    this.advertiserVerified = false,
    this.timeline = const [],
    this.packageUsage,
    this.quotaWarning,
  });

  factory AdminListing.fromJson(Map<String, dynamic> j) {
    final status = j['status'] as String? ?? '';
    final advertiser = _map(j['advertiser']);
    final display = _map(advertiser['display']);
    final owner = _map(j['owner']);
    final completeness = _map(j['completeness']);
    final photoChanges = _map(j['photo_changes']);
    final photos = [
      for (final p in _maps(j['photos'])) ManagedPhoto.fromJson(p),
    ]..sort((a, b) => a.position.compareTo(b.position));
    return AdminListing(
      id: j['id'] as String? ?? '',
      reference: j['reference'] as String? ?? '',
      status: status,
      statusLabel: _str(j['status_label']) ?? listingStatusText(status),
      isPublic: j['public'] as bool? ?? false,
      content: ListingContent.fromJson(_map(j['content'])),
      reviewKind: _str(j['review_kind']),
      live: j['live'] is Map<String, dynamic>
          ? ListingContent.fromJson(j['live'] as Map<String, dynamic>)
          : null,
      changes: [
        for (final c in _maps(j['changes']))
          (
            field: '${c['field'] ?? ''}',
            before: c['before'],
            after: c['after'],
          ),
      ],
      photosAdded: _int(photoChanges['added']) ?? 0,
      altsChanged: _int(photoChanges['alt_changed']) ?? 0,
      decisions: [
        for (final d in (j['decisions'] is List ? j['decisions'] as List : []))
          if (d is String) d,
      ],
      flags: [for (final f in _maps(j['flags'])) ListingFlag.fromJson(f)],
      submittedAt: _str(_map(j['review'])['submitted_at']),
      pendingChanges: j['pending_changes'] is Map<String, dynamic>
          ? PendingChanges.fromJson(
              j['pending_changes'] as Map<String, dynamic>,
            )
          : null,
      photos: photos,
      ready: completeness['ready'] as bool? ?? true,
      missing: [
        for (final m in _maps(completeness['missing']))
          if (_str(m['message']) != null) m['message'] as String,
      ],
      ownerType: owner['type'] as String? ?? '',
      organisationId: _str(owner['organisation_id']),
      advertiserName:
          _str(display['name']) ?? advertiser['name'] as String? ?? '',
      advertiserVerified:
          display['verified'] as bool? ??
          advertiser['verified'] as bool? ??
          false,
      timeline: [
        for (final t in _maps(j['timeline'])) TimelineEntry.fromJson(t),
      ]..sort((a, b) => b.at.compareTo(a.at)),
      packageUsage: j['package_usage'] is Map<String, dynamic>
          ? MarketUsage.fromJson(j['package_usage'] as Map<String, dynamic>)
          : null,
      quotaWarning: _str(j['quota_warning']),
    );
  }

  final String id;
  final String reference;
  final String status;
  final String statusLabel;

  /// Whether the public sees it now.
  final bool isPublic;

  /// The working copy (for a published listing, its waiting changes).
  final ListingContent content;
  final String? reviewKind;

  /// The public content while an edit waits.
  final ListingContent? live;
  final List<FieldChange> changes;
  final int photosAdded;
  final int altsChanged;

  /// approve, request_changes, reject: which buttons to show.
  final List<String> decisions;
  final List<ListingFlag> flags;
  final String? submittedAt;
  final PendingChanges? pendingChanges;
  final List<ManagedPhoto> photos;
  final bool ready;
  final List<String> missing;

  /// organisation or direct_owner.
  final String ownerType;
  final String? organisationId;
  final String advertiserName;
  final bool advertiserVerified;

  /// Newest first.
  final List<TimelineEntry> timeline;
  final MarketUsage? packageUsage;
  final String? quotaWarning;

  bool get isEdit => reviewKind == 'EDIT';

  /// The status badge: the changes' status for an edit.
  (String, Tone) get badge {
    final p = pendingChanges;
    if (isEdit && p != null) {
      return (p.statusLabel, listingStatusTone(p.status));
    }
    return (statusLabel, listingStatusTone(status));
  }
}

/// The figures of a `LISTING_QUOTA_REACHED` refusal, in words for a
/// reviewer.
String quotaReachedReviewerMessage(
  Map<String, dynamic> details, {
  String? advertiser,
}) {
  final used = details['used'];
  final limit = details['limit'];
  final packageName = _str(_map(details['package'])['name'])?.trim();
  final accountName = _str(_map(details['account'])['name'])?.trim();
  final who = (accountName != null && accountName.isNotEmpty)
      ? accountName
      : (advertiser != null && advertiser.trim().isNotEmpty
            ? advertiser.trim()
            : 'The advertiser');
  final name = packageName != null && packageName.isNotEmpty
      ? 'the $packageName package'
      : 'their package';
  final figures = used is num && limit is num
      ? 'has used ${used.toInt()} of ${limit.toInt()} published '
            'listing${limit == 1 ? '' : 's'}'
      : 'has used every published listing';
  return '$who $figures on $name, so this listing cannot be approved now. '
      'It stays waiting for review. It can be approved when one of their '
      'live listings is archived or expires, or when their package changes.';
}

/// A `LISTING_PACKAGE_REQUIRED` refusal (API 0.63.0), in words for a
/// reviewer: the organisation has no pricing package in force.
String packageRequiredReviewerMessage(
  Map<String, dynamic> details, {
  String? advertiser,
}) {
  final accountName = _str(_map(details['account'])['name'])?.trim();
  final who = (accountName != null && accountName.isNotEmpty)
      ? accountName
      : (advertiser != null && advertiser.trim().isNotEmpty
            ? advertiser.trim()
            : 'The organisation');
  return '$who has no pricing package in force, so this listing cannot be '
      'approved now. It stays waiting for review. It can be approved once '
      'they subscribe to a package and pay for it.';
}

/// The listing review API for administrators.
class ListingReviewsAdmin {
  ListingReviewsAdmin(this._api);

  final ApiClient _api;

  static const _base = '/v1/admin/listings';

  /// The queue: 20 a page, oldest submission first.
  Future<Paged<ListingQueueItem>> queue({
    String status = 'PENDING_REVIEW',
    String? kind,
    String? country,
    String q = '',
    int page = 1,
  }) async {
    final body = (await _api.get(
      withQuery(_base, {
        'page_size': 20,
        'status': status,
        'kind': kind,
        'country': country?.toUpperCase(),
        'q': q,
        'page': page > 1 ? page : null,
      }),
    )).body;
    return Paged.fromJson(body, ListingQueueItem.fromJson);
  }

  Future<AdminListing> get(String id) async =>
      _listing((await _api.get('$_base/${Uri.encodeComponent(id)}')).body);

  Future<AdminListing> approve(String id) async => _listing(
    (await _api.post('$_base/${Uri.encodeComponent(id)}/approve')).body,
  );

  Future<AdminListing> requestChanges(String id, String reason) async =>
      _listing(
        (await _api.postJson(
          '$_base/${Uri.encodeComponent(id)}/request-changes',
          {'reason': reason.trim()},
        )).body,
      );

  Future<AdminListing> reject(String id, String reason) async => _listing(
    (await _api.postJson('$_base/${Uri.encodeComponent(id)}/reject', {
      'reason': reason.trim(),
    })).body,
  );

  /// The labels of the codes a listing carries. Codes stay codes when the
  /// reference data cannot be read.
  Future<ListingLabels> labels() async {
    final countries = {
      for (final c in await adminCountries(_api)) c.code: c.name,
    };
    try {
      return ListingLabels.fromReference(
        (await _api.get('/v1/reference')).body,
        countries: countries,
      );
    } on ApiFailure {
      return ListingLabels(countries: countries);
    }
  }

  static AdminListing _listing(Map<String, dynamic> body) =>
      AdminListing.fromJson(
        body['listing'] is Map<String, dynamic>
            ? body['listing'] as Map<String, dynamic>
            : body,
      );
}
