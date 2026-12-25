import 'package:crypto/crypto.dart';

import '../../../core/api/api_client.dart';
import '../../applications/applications_repository.dart' show ChosenFile;

/// The limits the API checks (`manage_validate.go`), so a mistake is said
/// before anything is sent.
const maxListingTitle = 120;
const minListingTitle = 5;
const maxListingSummary = 300;
const maxListingDescription = 8000;
const minListingDescription = 30;
const maxListingFeatures = 30;
const maxPhotoBytes = 15 * 1024 * 1024;
const shortStayCategory = 'short-stay';

/// One choice of a reference set.
class RefItem {
  const RefItem(this.code, this.label, {this.market, this.parent, this.hourly});

  static RefItem? fromJson(Object? json) =>
      json is Map<String, dynamic> && json['code'] is String
      ? RefItem(
          json['code'] as String,
          json['label'] as String? ?? json['code'] as String,
          market: json['market_code'] as String?,
          parent: json['parent_code'] as String?,
          hourly: json['hourly_bookable'] == true,
        )
      : null;

  final String code;
  final String label;

  /// The country of a city.
  final String? market;

  /// The category of a property type; the city of a suburb.
  final String? parent;

  /// A property type that can be let by the hour.
  final bool? hourly;
}

typedef EditorCountry = ({String code, String name, List<String> currencies});

/// What the listing form offers (`GET /v1/reference` and `/v1/countries`).
class EditorOptions {
  const EditorOptions({
    this.deals = const [],
    this.categories = const [],
    this.propertyTypes = const [],
    this.features = const [],
    this.cities = const [],
    this.suburbs = const [],
    this.countries = const [],
  });

  factory EditorOptions.fromJson(
    Map<String, dynamic> reference,
    Map<String, dynamic> countries,
  ) {
    final data = reference['data'];
    final raw =
        reference['sets'] ??
        (data is Map<String, dynamic> ? data['sets'] : null);
    final sets = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    List<RefItem> read(String name) => [
      for (final i in sets[name] is List ? sets[name] as List : const [])
        ?RefItem.fromJson(i),
    ];
    return EditorOptions(
      deals: read('deal_types'),
      categories: read('property_categories'),
      propertyTypes: read('property_types'),
      features: read('listing_features'),
      cities: read('cities'),
      suburbs: read('suburbs'),
      countries: [
        for (final c in (countries['data'] as List?) ?? const [])
          if (c is Map<String, dynamic> && c['code'] is String)
            (
              code: c['code'] as String,
              name: c['name'] as String? ?? c['code'] as String,
              currencies: [
                for (final x in (c['currencies'] as List?) ?? const [])
                  if (x is String) x,
                if (c['currencies'] is! List && c['currency_code'] is String)
                  c['currency_code'] as String,
              ],
            ),
      ]..sort((a, b) => a.name.compareTo(b.name)),
    );
  }

  final List<RefItem> deals;
  final List<RefItem> categories;
  final List<RefItem> propertyTypes;
  final List<RefItem> features;
  final List<RefItem> cities;
  final List<RefItem> suburbs;
  final List<EditorCountry> countries;

  List<RefItem> typesOf(String? category) => [
    for (final t in propertyTypes)
      if (category == null || t.parent == null || t.parent == category) t,
  ];

  List<RefItem> citiesOf(String? country) => [
    for (final c in cities)
      if (c.market == country) c,
  ];

  List<RefItem> suburbsOf(String? city) => [
    for (final s in suburbs)
      if (s.parent == city) s,
  ];

  List<String> currenciesOf(String? country) => [
    for (final c in countries)
      if (c.code == country) ...c.currencies,
  ];

  bool hourlyType(String? type) =>
      propertyTypes.any((t) => t.code == type && t.hourly == true);
}

/// The content of a listing as the form holds it: codes, not labels.
class ListingContent {
  const ListingContent({
    this.title = '',
    this.summary = '',
    this.description = '',
    this.deal,
    this.category,
    this.propertyType,
    this.priceAmount = '',
    this.currency,
    this.pricePeriod,
    this.country,
    this.city,
    this.suburb,
    this.cityName = '',
    this.regionName = '',
    this.bedrooms,
    this.bathrooms,
    this.floorArea,
    this.landArea,
    this.features = const [],
    this.maxGuests,
    this.minNights,
    this.youtubeUrl = '',
    this.latitude,
    this.longitude,
    this.approximate = false,
  });

  factory ListingContent.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key] as String? ?? '';
    String? code(String key) => switch (json[key]) {
      final String s when s.isNotEmpty => s,
      {'code': final String s} => s,
      _ => null,
    };
    int? whole(String key) => (json[key] as num?)?.toInt();
    final price = json['price'];
    return ListingContent(
      title: text('title'),
      summary: text('summary'),
      description: text('description'),
      deal: code('deal'),
      category: code('category'),
      propertyType: code('property_type'),
      priceAmount: price is Map ? '${price['amount'] ?? ''}' : '',
      currency: price is Map ? price['currency'] as String? : null,
      pricePeriod: code('price_period'),
      country: code('country'),
      city: code('city'),
      suburb: code('suburb'),
      cityName: text('city_name'),
      regionName: text('region_name'),
      bedrooms: whole('bedrooms'),
      bathrooms: whole('bathrooms'),
      floorArea: whole('floor_area'),
      landArea: whole('land_area'),
      features: [
        for (final f in (json['features'] as List?) ?? const [])
          if (f is String) f,
      ],
      maxGuests: whole('max_guests'),
      minNights: whole('min_nights'),
      youtubeUrl: text('youtube_url'),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      approximate: json['location_precision'] == 'APPROXIMATE',
    );
  }

  final String title;
  final String summary;
  final String description;
  final String? deal;
  final String? category;
  final String? propertyType;
  final String priceAmount;
  final String? currency;
  final String? pricePeriod;
  final String? country;
  final String? city;
  final String? suburb;
  final String cityName;
  final String regionName;
  final int? bedrooms;
  final int? bathrooms;
  final int? floorArea;
  final int? landArea;
  final List<String> features;
  final int? maxGuests;
  final int? minNights;
  final String youtubeUrl;
  final double? latitude;
  final double? longitude;

  /// Visitors see only the area, not the exact pin.
  final bool approximate;

  bool get shortStay => category == shortStayCategory;

  Map<String, Object?> _wire() => {
    'title': title.trim().isEmpty ? null : title.trim(),
    'summary': summary.trim().isEmpty ? null : summary.trim(),
    'description': description.trim().isEmpty ? null : description.trim(),
    'deal': deal,
    'category': category,
    'property_type': propertyType,
    'price': priceAmount.trim().isEmpty && currency == null
        ? null
        : {
            'amount': priceAmount.trim().isEmpty ? null : priceAmount.trim(),
            'currency': ?currency,
          },
    'price_period': pricePeriod,
    'country': country,
    'city': city,
    'suburb': suburb,
    'city_name': cityName.trim().isEmpty ? null : cityName.trim(),
    'region_name': regionName.trim().isEmpty ? null : regionName.trim(),
    'bedrooms': bedrooms,
    'bathrooms': bathrooms,
    'floor_area': floorArea,
    'land_area': landArea,
    'features': features,
    'max_guests': maxGuests,
    'min_nights': minNights,
    'youtube_url': youtubeUrl.trim().isEmpty ? null : youtubeUrl.trim(),
    'latitude': latitude,
    'longitude': longitude,
    'location_precision': approximate ? 'APPROXIMATE' : 'EXACT',
  };

  /// What a PATCH must carry to turn [before] into this: only what changed.
  /// The two halves of the pin always travel together, and a country is
  /// never cleared.
  Map<String, Object?> changesFrom(ListingContent before) {
    final was = before._wire();
    final now = _wire();
    final out = <String, Object?>{
      for (final key in now.keys)
        if (!_same(now[key], was[key])) key: now[key],
    };
    if (out.containsKey('latitude') || out.containsKey('longitude')) {
      out['latitude'] = latitude;
      out['longitude'] = longitude;
    }
    if (out['country'] == null) out.remove('country');
    return out;
  }

  static bool _same(Object? a, Object? b) {
    if (a is List && b is List) {
      return a.length == b.length &&
          [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);
    }
    if (a is Map && b is Map) {
      return a.length == b.length && a.keys.every((k) => _same(a[k], b[k]));
    }
    return a == b;
  }
}

/// What the form can say is wrong before sending, by API field name.
Map<String, String> contentProblems(ListingContent c) {
  final out = <String, String>{};
  final title = c.title.trim().length;
  if (title > maxListingTitle) {
    out['title'] = 'Keep the title to $maxListingTitle characters or fewer.';
  }
  if (c.summary.trim().length > maxListingSummary) {
    out['summary'] =
        'Keep the summary to $maxListingSummary characters or fewer.';
  }
  if (c.description.trim().length > maxListingDescription) {
    out['description'] =
        'Keep the description to $maxListingDescription characters or fewer.';
  }
  final amount = c.priceAmount.trim();
  if (amount.isNotEmpty &&
      !RegExp(r'^\d{1,15}(\.\d{1,2})?$').hasMatch(amount)) {
    out['price'] = 'Type the price as a number, such as 385000 or 950.50.';
  }
  if (c.features.length > maxListingFeatures) {
    out['features'] = 'Choose at most $maxListingFeatures features.';
  }
  if ((c.latitude == null) != (c.longitude == null)) {
    out['latitude'] = 'Give both the latitude and the longitude, or neither.';
  } else if (c.latitude != null &&
      (c.latitude!.abs() > 90 || c.longitude!.abs() > 180)) {
    out['latitude'] = 'That is not a place on the map.';
  }
  return out;
}

/// A photo as its lister sees it.
class ManagedPhoto {
  const ManagedPhoto({
    required this.id,
    required this.url,
    this.alt = '',
    this.waiting = false,
  });

  static ManagedPhoto? fromJson(Object? json, String apiBase) {
    if (json is! Map<String, dynamic> || json['id'] is! String) return null;
    String? smallest;
    var width = 1 << 30;
    for (final v in (json['variants'] as List?) ?? const []) {
      if (v is Map && v['url'] is String) {
        final w = (v['width'] as num?)?.toInt() ?? 0;
        if (w >= 200 && w < width) {
          width = w;
          smallest = v['url'] as String;
        }
      }
    }
    final url = smallest ?? json['url'] as String? ?? '';
    return ManagedPhoto(
      id: json['id'] as String,
      url: url.isEmpty ? '' : Uri.parse(apiBase).resolve(url).toString(),
      alt: json['alt'] as String? ?? '',
      waiting: json['status'] == 'PENDING_REVIEW',
    );
  }

  final String id;
  final String url;

  /// What the photo shows, for people who cannot see it.
  final String alt;

  /// Not public until the listing, or its changes, is approved.
  final bool waiting;
}

/// One listing as the editor works on it (`GET /v1/me/listings/{id}`).
class EditableListing {
  const EditableListing({
    required this.id,
    required this.status,
    required this.statusLabel,
    required this.content,
    this.reference = '',
    this.photos = const [],
    this.photoLimit = 30,
    this.missing = const [],
    this.ready = false,
    this.canEdit = true,
    this.actions = const {},
    this.reviewReason,
    this.changesLabel,
    this.quotaWarning,
    this.public = false,
  });

  factory EditableListing.fromJson(
    Map<String, dynamic> json, {
    required String apiBase,
  }) {
    final completeness = json['completeness'];
    final pending = json['pending_changes'];
    final review = json['review'];
    final missing = completeness is Map
        ? completeness['missing'] as List?
        : null;
    return EditableListing(
      id: json['id'] as String,
      reference: json['reference'] as String? ?? '',
      status: json['status'] as String? ?? '',
      statusLabel: json['status_label'] as String? ?? '',
      public: json['public'] == true,
      content: ListingContent.fromJson(
        json['content'] as Map<String, dynamic>? ?? const {},
      ),
      photos: [
        for (final p in (json['photos'] as List?) ?? const [])
          ?ManagedPhoto.fromJson(p, apiBase),
      ],
      photoLimit: (json['photo_limit'] as num?)?.toInt() ?? 30,
      ready: completeness is Map && completeness['ready'] == true,
      missing: [
        for (final m in missing ?? const [])
          if (m is Map && m['message'] is String)
            (field: '${m['field']}', message: m['message'] as String),
      ],
      canEdit: json['can_edit'] != false,
      actions: {
        for (final a in (json['actions'] as List?) ?? const [])
          if (a is String) a,
      },
      reviewReason: switch ((pending, review)) {
        ({'reason': final String r}, _) when r.isNotEmpty => r,
        (_, {'reason': final String r}) when r.isNotEmpty => r,
        _ => null,
      },
      changesLabel: pending is Map ? pending['status_label'] as String? : null,
      quotaWarning: json['quota_warning'] as String?,
    );
  }

  final String id;
  final String reference;
  final String status;
  final String statusLabel;
  final bool public;
  final ListingContent content;
  final List<ManagedPhoto> photos;
  final int photoLimit;

  /// Nothing is missing: it can be sent for review.
  final bool ready;
  final List<({String field, String message})> missing;
  final bool canEdit;
  final Set<String> actions;

  /// What the reviewer asked for, when changes were requested or refused.
  final String? reviewReason;

  /// The state of the changes to a published listing, for example
  /// "Waiting for review".
  final String? changesLabel;
  final String? quotaWarning;

  bool get canSubmit => actions.contains('submit');
  bool get canDelete => actions.contains('delete');
  bool get editable => canEdit && actions.contains('edit');
}

/// The content type of a photo the API accepts, from its name; null for
/// anything else.
String? photoTypeOf(String name) {
  final dot = name.lastIndexOf('.');
  return switch (dot < 0 ? '' : name.substring(dot + 1).toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => null,
  };
}

/// What is wrong with a chosen photo, or null.
String? photoProblem(ChosenFile file) {
  if (photoTypeOf(file.name) == null) {
    return 'Choose a JPEG, PNG or WebP photo.';
  }
  if (file.bytes.length > maxPhotoBytes) {
    return 'That photo is larger than 15 MB. Choose a smaller one.';
  }
  if (file.bytes.isEmpty) return 'That file is empty.';
  return null;
}

/// Whether a failed step of the upload intent should fall back to sending
/// the photo through the API (the website's rule, `upload-intent.ts`). An
/// answer about the file or the person is never retried another way.
bool fallBackAfter(String step, ApiFailure failure) {
  if (const {
        'UPLOAD_REJECTED',
        'VALIDATION_FAILED',
        'SCANNER_UNAVAILABLE',
        'FILE_INFECTED',
      }.contains(failure.code) ||
      failure.status == 413 ||
      failure.status == 401) {
    return false;
  }
  return switch (step) {
    'create' =>
      failure.status == 404 ||
          failure.status == 405 ||
          failure.status == 429 ||
          failure.status == 0 ||
          failure.status >= 500,
    'put' => true,
    _ => failure.status == 409 || failure.status == 0 || failure.status >= 500,
  };
}

/// Creating and editing the caller's listings (`/v1/me/listings`).
class ListingEditorRepository {
  ListingEditorRepository(this._api, {required this.apiBase});

  final ApiClient _api;
  final String apiBase;
  EditorOptions? _options;

  String _path(String id) => '/v1/me/listings/${Uri.encodeComponent(id)}';

  EditableListing _listing(ApiResponse response) =>
      EditableListing.fromJson(switch (response.body['listing']) {
        final Map<String, dynamic> l => l,
        _ => response.body,
      }, apiBase: apiBase);

  /// The choices of the form, read once.
  Future<EditorOptions> options() async {
    final kept = _options;
    if (kept != null) return kept;
    // Together, so that when both fail neither error is left unhandled.
    final both = await Future.wait([
      _api.get('/v1/reference'),
      _api.get('/v1/countries'),
    ]);
    return _options = EditorOptions.fromJson(both[0].body, both[1].body);
  }

  Future<EditableListing> load(String id) async {
    try {
      return _listing(await _api.get(_path(id)));
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  /// A draft. [organisationId] or [asDirectOwner] only when the person
  /// lists for more than one account.
  Future<EditableListing> create({
    required String country,
    String title = '',
    String? organisationId,
    bool asDirectOwner = false,
  }) => _guarded(
    () => _api.postJson('/v1/me/listings', {
      'country': country,
      if (title.trim().isNotEmpty) 'title': title.trim(),
      'organisation_id': ?organisationId,
      if (asDirectOwner) 'as_direct_owner': true,
    }),
  );

  Future<EditableListing> save(String id, Map<String, Object?> changes) =>
      _guarded(
        () => _api.patchJson(_path(id), changes.cast<String, dynamic>()),
      );

  Future<EditableListing> submit(String id) =>
      _guarded(() => _api.postJson('${_path(id)}/submit', const {}));

  Future<void> delete(String id) async {
    try {
      await _api.delete(_path(id));
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  /// Cover first; every photo exactly once.
  Future<EditableListing> orderPhotos(String id, List<String> photoIds) =>
      _guarded(
        () =>
            _api.putJson('${_path(id)}/photos/order', {'photo_ids': photoIds}),
      );

  Future<EditableListing> describePhoto(
    String id,
    String photoId,
    String alt,
  ) => _guarded(
    () => _api.patchJson(
      '${_path(id)}/photos/${Uri.encodeComponent(photoId)}',
      {'alt': alt.trim()},
    ),
  );

  Future<EditableListing> deletePhoto(String id, String photoId) => _guarded(
    () => _api.delete('${_path(id)}/photos/${Uri.encodeComponent(photoId)}'),
  );

  /// Adds a photo through an upload intent (API 0.60.0): the photo is
  /// hashed, an intent asked for, the bytes PUT where the API says (straight
  /// to storage when it offers that), completed, then attached. Where the
  /// intent route or the direct PUT is not available, the photo is sent
  /// through the API as before. A photo the API refused is never sent again
  /// another way.
  Future<EditableListing> addPhoto(String id, ChosenFile file) async {
    final problem = photoProblem(file);
    if (problem != null) {
      throw ApiFailure(
        status: 400,
        code: 'PHOTO_NOT_ACCEPTED',
        message: problem,
      );
    }
    final type = photoTypeOf(file.name)!;
    final photos = '${_path(id)}/photos';
    try {
      final intent = await _throughIntent(file, type);
      if (intent != null) {
        try {
          return _listing(
            await _api.postJson(photos, {'upload_intent_id': intent}),
          );
        } on ApiFailure catch (failure) {
          if (failure.code != 'UPLOAD_INTENT_STATE') rethrow;
        }
      }
      return _listing(
        await _api.postFile(
          photos,
          field: 'file',
          bytes: file.bytes,
          fileName: file.name,
          contentType: type,
        ),
      );
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  /// The id of a READY intent holding the photo, or null to fall back.
  Future<String?> _throughIntent(ChosenFile file, String type) async {
    const intents = '/v1/media/upload-intents';
    final Map<String, dynamic> created;
    try {
      created = (await _api.postJson(intents, {
        'purpose': 'LISTING_PHOTO',
        'content_type': type,
        'size_bytes': file.bytes.length,
        'sha256': sha256.convert(file.bytes).toString(),
      })).body;
    } on ApiFailure catch (failure) {
      if (fallBackAfter('create', failure)) return null;
      rethrow;
    }
    final id = (created['intent'] as Map?)?['id'] as String?;
    final upload = created['upload'];
    if (id == null || upload is! Map) return null;
    final headers = {
      for (final e in (upload['headers'] as Map? ?? const {}).entries)
        '${e.key}': '${e.value}',
    };
    final throughApi = '$intents/${Uri.encodeComponent(id)}/content';
    final url = upload['url'] as String? ?? throughApi;
    try {
      try {
        await _api.putBytes(url, file.bytes, headers: headers);
      } on ApiFailure {
        // Storage refused the phone (an expired address, say): through the
        // API instead.
        if (!url.startsWith('http')) rethrow;
        await _api.putBytes(throughApi, file.bytes, headers: headers);
      }
    } on ApiFailure catch (failure) {
      if (fallBackAfter('put', failure)) return null;
      rethrow;
    }
    try {
      await _api.postJson('$intents/${Uri.encodeComponent(id)}/complete', {});
    } on ApiFailure catch (failure) {
      if (fallBackAfter('complete', failure)) return null;
      rethrow;
    }
    return id;
  }

  Future<EditableListing> _guarded(Future<ApiResponse> Function() call) async {
    try {
      return _listing(await call());
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  static ApiFailure _explained(ApiFailure f) => switch (f.code) {
    'LISTING_IN_REVIEW' => f.withMessage(
      'This listing is with our reviewers, so it cannot be changed now. '
      'You can edit it again when they have answered.',
    ),
    'LISTING_STATE_CONFLICT' || 'LISTING_CHANGED' => f.withMessage(
      'This listing has changed since you opened it. Refresh and try again.',
    ),
    'LISTING_INCOMPLETE' => f.withMessage(
      'The listing is not ready to send yet. See what is still missing below.',
    ),
    'PHOTO_LIMIT' || 'PHOTO_LIMIT_REACHED' => f.withMessage(
      'This listing has the most photos it can hold. Remove one to add '
      'another.',
    ),
    'PHOTO_REQUIRED' => f.withMessage(
      'A published listing must keep at least one photo. Add another before '
      'removing this one.',
    ),
    'UPLOAD_REJECTED' || 'FILE_INFECTED' => f.withMessage(
      'That photo was not accepted. Choose a different JPEG, PNG or WebP '
      'photo.',
    ),
    'SCANNER_UNAVAILABLE' => f.withMessage(
      'We cannot check files just now, so nothing was added. Please try '
      'again in a few minutes.',
    ),
    'PACKAGE_LIMIT_REACHED' || 'LISTING_QUOTA_EXCEEDED' => f,
    _ => switch (f.status) {
      413 => f.withMessage('That photo is larger than 15 MB.'),
      415 => f.withMessage('That file is not a JPEG, PNG or WebP photo.'),
      404 => f.withMessage(
        'This listing is not in your listings. It may have been deleted or '
        'moved to another account.',
      ),
      _ => f,
    },
  };
}
