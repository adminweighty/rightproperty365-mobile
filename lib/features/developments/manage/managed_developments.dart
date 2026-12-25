/// A developer's own projects (API 0.44.0,
/// `/v1/agent/organisations/{id}/developments`): details, phases, unit
/// types and photos, then "Submit for review". Nothing is public until an
/// administrator approves it. The API says what the person may do in
/// `actions`.
library;

import '../../../core/api/api_client.dart';
import '../../admin/reviews/development_reviews_data.dart';
import '../../applications/applications_repository.dart' show ChosenFile;
import '../../listings/manage/listing_editor.dart'
    show photoProblem, photoTypeOf;

const constructionStatuses = {
  'PLANNED': 'Planned',
  'UNDER_CONSTRUCTION': 'Under construction',
  'SELLING': 'Selling',
  'COMPLETED': 'Completed',
  'SOLD_OUT': 'Sold out',
};

/// What the API calls each thing a review needs, in our words.
const _missingLabels = {
  'summary': 'A summary',
  'description': 'A description',
  'city': 'The city or town',
  'photos': 'Photos',
  'phases': 'Phases and unit types',
};

/// A quarter ("2027-Q3", "Q3 2027") or a day ("2027-06-30") as the API
/// takes it; '' for none; null when it is neither.
String? completionWire(String typed) {
  final value = typed.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
  if (value.isEmpty) return '';
  final spoken = RegExp(r'^Q([1-4]) (\d{4})$').firstMatch(value);
  if (spoken != null) return '${spoken[2]}-Q${spoken[1]}';
  if (RegExp(r'^\d{4}-Q[1-4]$').hasMatch(value)) return value;
  final day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (day != null) {
    final d = DateTime.tryParse(value);
    if (d != null && d.month == int.parse(day[2]!)) return value;
  }
  return null;
}

/// A project with what the person may do to it.
class MyDevelopment {
  MyDevelopment(Map<String, dynamic> json)
    : project = ManagedDevelopment.fromJson(json),
      actions = {
        for (final a in (json['actions'] as List?) ?? const [])
          if (a is String) a,
      },
      publicPath = json['public_url_path'] as String?,
      youtubeUrl = json['youtube_url'] as String?;

  final ManagedDevelopment project;

  /// Any of edit, submit, withdraw, delete.
  final Set<String> actions;
  final String? publicPath;
  final String? youtubeUrl;

  bool get canEdit => actions.contains('edit');
}

/// A unit type as it is typed.
class UnitTypeDraft {
  UnitTypeDraft({
    this.name = '',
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

  factory UnitTypeDraft.of(UnitType u) => UnitTypeDraft(
    name: u.name,
    bedrooms: u.bedrooms,
    bathrooms: u.bathrooms,
    sizeMin: u.sizeMin,
    sizeMax: u.sizeMax,
    onRequest: u.onRequest,
    priceFrom: u.priceFrom,
    priceTo: u.priceTo,
    currency: u.currency,
    unitsTotal: u.unitsTotal,
    unitsAvailable: u.unitsAvailable,
  );

  String name;
  int? bedrooms;
  int? bathrooms;
  num? sizeMin;
  num? sizeMax;
  bool onRequest;

  /// Decimal strings, never numbers.
  String? priceFrom;
  String? priceTo;
  String? currency;
  int? unitsTotal;
  int? unitsAvailable;

  /// What is wrong, by field; empty when it can be saved.
  Map<String, String> problems() {
    final money = RegExp(r'^\d{1,12}(\.\d{1,2})?$');
    return {
      if (name.trim().isEmpty) 'name': 'Name the unit type.',
      if (sizeMin != null && sizeMax != null && sizeMin! > sizeMax!)
        'size': 'The smallest size is above the largest.',
      if (!onRequest && (priceFrom ?? '').isEmpty)
        'price_from': 'Enter the price, or choose "Price on request".',
      if (!onRequest &&
          (priceFrom ?? '').isNotEmpty &&
          !money.hasMatch(priceFrom!))
        'price_from': 'Enter an amount such as 185000 or 185000.50.',
      if (!onRequest && (priceTo ?? '').isNotEmpty && !money.hasMatch(priceTo!))
        'price_to': 'Enter an amount such as 240000.',
      if (!onRequest && (currency ?? '').length != 3)
        'currency': 'Choose the currency.',
      if (unitsTotal != null &&
          unitsAvailable != null &&
          unitsAvailable! > unitsTotal!)
        'units': 'More units are available than there are.',
    };
  }

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'bedrooms': bedrooms,
    'bathrooms': bathrooms,
    'size_min_m2': sizeMin,
    'size_max_m2': sizeMax,
    'price_on_request': onRequest,
    'price_from': onRequest || (priceFrom ?? '').isEmpty ? null : priceFrom,
    'price_to': onRequest || (priceTo ?? '').isEmpty ? null : priceTo,
    'currency': onRequest ? null : currency,
    'units_total': unitsTotal,
    'units_available': unitsAvailable,
  };
}

class ManagedDevelopmentsRepository {
  ManagedDevelopmentsRepository(this._api);

  final ApiClient _api;

  String _base(String org) =>
      '/v1/agent/organisations/${Uri.encodeComponent(org)}/developments';
  String _one(String org, String id) =>
      '${_base(org)}/${Uri.encodeComponent(id)}';

  MyDevelopment _read(ApiResponse r) =>
      MyDevelopment(r.body['development'] as Map<String, dynamic>? ?? const {});

  Future<MyDevelopment> _guarded(Future<ApiResponse> Function() call) async {
    try {
      return _read(await call());
    } on ApiFailure catch (failure) {
      throw explained(failure);
    }
  }

  Future<List<MyDevelopment>> list(String org) async => [
    for (final d
        in ((await _api.get(_base(org))).body['items'] as List?) ?? const [])
      if (d is Map<String, dynamic>) MyDevelopment(d),
  ];

  Future<MyDevelopment> create(
    String org, {
    required String name,
    String? market,
  }) => _guarded(
    () => _api.postJson(_base(org), {
      'name': name.replaceAll(RegExp(r'\s+'), ' ').trim(),
      if (market != null && market.isNotEmpty) 'market': market,
    }),
  );

  Future<MyDevelopment> get(String org, String id) =>
      _guarded(() => _api.get(_one(org, id)));

  /// Only what changes; null clears.
  Future<MyDevelopment> update(
    String org,
    String id,
    Map<String, dynamic> fields,
  ) => _guarded(() => _api.patchJson(_one(org, id), fields));

  Future<void> delete(String org, String id) async {
    try {
      await _api.delete(_one(org, id));
    } on ApiFailure catch (failure) {
      throw explained(failure);
    }
  }

  Future<MyDevelopment> submit(String org, String id) =>
      _guarded(() => _api.post('${_one(org, id)}/submit'));

  Future<MyDevelopment> withdraw(String org, String id) =>
      _guarded(() => _api.post('${_one(org, id)}/withdraw'));

  Future<MyDevelopment> savePhase(
    String org,
    String id, {
    String? phaseId,
    required String name,
    required String status,
    required String? completion,
  }) {
    final body = {
      'name': name.trim(),
      'status': status,
      'completion_estimate': completion,
    };
    return _guarded(
      () => phaseId == null
          ? _api.postJson('${_one(org, id)}/phases', body)
          : _api.patchJson(
              '${_one(org, id)}/phases/${Uri.encodeComponent(phaseId)}',
              body,
            ),
    );
  }

  /// Its unit types go too.
  Future<MyDevelopment> deletePhase(String org, String id, String phaseId) =>
      _guarded(
        () => _api.delete(
          '${_one(org, id)}/phases/${Uri.encodeComponent(phaseId)}',
        ),
      );

  Future<MyDevelopment> saveUnitType(
    String org,
    String id, {
    required String phaseId,
    String? unitTypeId,
    required UnitTypeDraft draft,
  }) => _guarded(
    () => unitTypeId == null
        ? _api.postJson(
            '${_one(org, id)}/phases/${Uri.encodeComponent(phaseId)}'
            '/unit-types',
            draft.toJson(),
          )
        : _api.patchJson(
            '${_one(org, id)}/unit-types/${Uri.encodeComponent(unitTypeId)}',
            draft.toJson(),
          ),
  );

  Future<MyDevelopment> deleteUnitType(String org, String id, String unitId) =>
      _guarded(
        () => _api.delete(
          '${_one(org, id)}/unit-types/${Uri.encodeComponent(unitId)}',
        ),
      );

  /// A JPEG, PNG or WebP of up to 10 MB, checked before anything is sent.
  Future<MyDevelopment> addPhoto(String org, String id, ChosenFile file) {
    final problem = photoProblem(file);
    if (problem != null) {
      throw ApiFailure(
        status: 400,
        code: 'PHOTO_NOT_ACCEPTED',
        message: problem,
      );
    }
    return _guarded(
      () => _api.postFile(
        '${_one(org, id)}/photos',
        field: 'file',
        bytes: file.bytes,
        fileName: file.name,
        contentType: photoTypeOf(file.name)!,
      ),
    );
  }

  Future<MyDevelopment> describePhoto(
    String org,
    String id,
    String photoId,
    String alt,
  ) => _guarded(
    () => _api.patchJson(
      '${_one(org, id)}/photos/${Uri.encodeComponent(photoId)}',
      {'alt': alt.trim()},
    ),
  );

  Future<MyDevelopment> orderPhotos(String org, String id, List<String> ids) =>
      _guarded(
        () => _api.putJson('${_one(org, id)}/photos/order', {'photo_ids': ids}),
      );

  Future<MyDevelopment> deletePhoto(String org, String id, String photoId) =>
      _guarded(
        () => _api.delete(
          '${_one(org, id)}/photos/${Uri.encodeComponent(photoId)}',
        ),
      );

  /// Known refusals in plain words.
  static ApiFailure explained(ApiFailure f) => switch (f.code) {
    'NO_DEVELOPER_PROFILE' => f.withMessage(
      'This organisation has no Property Developer profile yet. Projects '
      'are shown on it, so it must exist first: finish the Property '
      'Developer application under Verification.',
    ),
    'DEVELOPMENT_LOCKED' => f.withMessage(
      'A project that is waiting for review or published cannot be '
      'changed. Withdraw it to a draft first.',
    ),
    'DEVELOPMENT_STATE_CONFLICT' || 'DEVELOPMENT_CHANGED' => f.withMessage(
      'This project has changed since you opened it. Refresh and try again.',
    ),
    'DEVELOPMENT_SLUG_TAKEN' => f.withMessage(
      'Another project already uses that web address.',
    ),
    'DEVELOPMENT_NOT_FOUND' => f.withMessage(
      'This project is not one of yours. It may have been deleted.',
    ),
    'DEVELOPMENT_INCOMPLETE' => f.withMessage(
      'The project is not ready to submit yet. It still needs: '
      '${[for (final e in f.fields.entries) '${_missingLabels[e.key] ?? e.key} (${e.value})'].join('; ')}.',
    ),
    _ => f,
  };
}
