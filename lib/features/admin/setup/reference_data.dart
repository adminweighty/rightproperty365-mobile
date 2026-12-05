import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart' show foldForSearch;
import '../kit/admin_format.dart';

/// The names of the reference sets.
const referenceSetLabels = {
  'deal_types': 'Deal types',
  'property_categories': 'Property categories',
  'property_types': 'Property types',
  'request_types': 'Request types',
  'contact_methods': 'Contact methods',
  'account_roles': 'Account roles',
  'directory_kinds': 'Directory sections',
  'service_categories': 'Tradesmen service categories',
  'service_trades': 'Tradesmen services',
  'regions': 'Regions',
  'cities': 'Cities and towns',
  'suburbs': 'Suburbs',
  'listing_features': 'Listing features',
  'onboarding_documents': 'Onboarding documents',
  'organisation_kinds': 'Organisation kinds',
  'price_periods': 'Price periods',
};

/// A set's name; an unknown code in words ("garden_rooms" → "Garden rooms").
String referenceSetLabel(String set) {
  final known = referenceSetLabels[set];
  if (known != null) return known;
  if (set.isEmpty) return set;
  final words = set.replaceAll('_', ' ');
  return words[0].toUpperCase() + words.substring(1);
}

/// One list behind the site's drop-downs.
class ReferenceSet {
  const ReferenceSet({
    required this.set,
    this.creatable = false,
    this.marketBound = false,
    this.parentSet,
  });

  factory ReferenceSet.fromJson(Map<String, dynamic> json) => ReferenceSet(
    set: json['set'] as String? ?? '',
    creatable: json['creatable'] as bool? ?? false,
    marketBound: json['market_bound'] as bool? ?? false,
    parentSet: json['parent_set'] as String?,
  );

  final String set;

  /// Rows may be added.
  final bool creatable;

  /// Each row belongs to one country.
  final bool marketBound;

  /// The set a row's `parent_code` points into.
  final String? parentSet;

  String get label => referenceSetLabel(set);
}

/// One row of a reference set.
class ReferenceRow {
  const ReferenceRow({
    required this.code,
    required this.label,
    this.singularLabel,
    this.description,
    this.sortOrder = 0,
    this.marketCode,
    this.parentCode,
    this.active = true,
  });

  factory ReferenceRow.fromJson(Map<String, dynamic> json) => ReferenceRow(
    code: json['code'] as String? ?? '',
    label: json['label'] as String? ?? '',
    singularLabel: json['singular_label'] as String?,
    description: json['description'] as String?,
    sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    marketCode: json['market_code'] as String?,
    parentCode: json['parent_code'] as String?,
    active: json['active'] as bool? ?? true,
  );

  final String code;
  final String label;
  final String? singularLabel;
  final String? description;
  final int sortOrder;

  /// Null: every country.
  final String? marketCode;
  final String? parentCode;
  final bool active;
}

/// Rows by position, then label.
List<ReferenceRow> sortRows(Iterable<ReferenceRow> rows) =>
    rows.toList()..sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.label.compareTo(b.label);
    });

/// "1 row", "3 rows · 1 inactive".
String rowCountText(List<ReferenceRow> rows) {
  final inactive = rows.where((r) => !r.active).length;
  final count = plural(rows.length, 'row');
  return inactive == 0 ? count : '$count · $inactive inactive';
}

/// A code from a label: accents dropped, lower case, anything else a
/// hyphen, at most 80 characters ("Garden Flat" → "garden-flat").
String suggestCode(String label) {
  var code = foldForSearch(label.trim())
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (code.length > 80) {
    code = code.substring(0, 80).replaceAll(RegExp(r'-+$'), '');
  }
  return code;
}

final _code = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
final _position = RegExp(r'^-?\d{1,6}$');

/// The label's problem, if any.
String? checkLabel(String label) =>
    label.trim().isEmpty ? 'Write the label people see.' : null;

/// The code's problem, if any.
String? checkCode(String code) {
  final c = code.trim();
  if (c.isEmpty) return 'Write a code, for example garden-flat.';
  if (!_code.hasMatch(c)) {
    return 'Use lower-case letters and digits separated by single hyphens, '
        'for example garden-flat.';
  }
  return null;
}

/// The position's problem, if any (it may be left empty).
String? checkPosition(String position) {
  final p = position.trim();
  if (p.isEmpty || _position.hasMatch(p)) return null;
  return 'Use a whole number, for example 10.';
}

/// The field labels the API's messages are joined to.
const referenceFieldLabels = {
  'code': 'Code',
  'label': 'Label',
  'singular_label': 'Singular label',
  'description': 'Description',
  'sort_order': 'Position',
  'market_code': 'Country',
  'parent_code': 'Belongs to',
};

/// The words for a failed change of reference data.
String referenceMessage(ApiFailure f) => switch (f.code) {
  'REFERENCE_ITEM_EXISTS' =>
    'A row with that code already exists. If it is inactive, reactivate it '
        'instead.',
  'REFERENCE_SET_NOT_EXTENSIBLE' =>
    'Rows cannot be added to this set. You can relabel, reorder or '
        'deactivate them.',
  'REFERENCE_MARKET_FORBIDDEN' =>
    'You can only change the rows of your own market.',
  'REFERENCE_ITEM_NOT_FOUND' =>
    'That row could not be found. The list has been loaded again.',
  'RATE_LIMITED' =>
    'That was a lot of changes at once. Please wait a minute and try again.',
  _ => f.message,
};

/// The API's field messages, each with its label in front where needed.
Map<String, String> referenceFieldErrors(ApiFailure f) => {
  for (final e in f.fields.entries)
    e.key: fieldText(referenceFieldLabels[e.key] ?? e.key, e.value),
};

/// The lists behind the site's drop-downs (`/v1/admin/reference`).
class ReferenceAdmin {
  ReferenceAdmin(this._api);

  final ApiClient _api;

  static const _base = '/v1/admin/reference';

  String _set(String set) => '$_base/${Uri.encodeComponent(set)}';

  String _row(String set, String code) =>
      '${_set(set)}/${Uri.encodeComponent(code)}';

  Future<List<ReferenceSet>> sets() async {
    final body = (await _api.get(_base)).body;
    return [
      for (final s in (body['sets'] as List?) ?? const [])
        if (s is Map<String, dynamic>) ReferenceSet.fromJson(s),
    ];
  }

  Future<List<ReferenceRow>> rows(String set, {String? market}) async {
    final body = (await _api.get(withQuery(_set(set), {'market': market})))
        .body;
    return [
      for (final r in (body['items'] as List?) ?? const [])
        if (r is Map<String, dynamic>) ReferenceRow.fromJson(r),
    ];
  }

  Future<ReferenceRow> add(
    String set, {
    required String code,
    required String label,
    int? sortOrder,
    String? marketCode,
    String? parentCode,
  }) async => _item(
    (await _api.postJson(_set(set), {
      'code': code,
      'label': label,
      'sort_order': ?sortOrder,
      'market_code': ?marketCode,
      'parent_code': ?parentCode,
    })).body,
  );

  /// Sends only the [changes] (keys among label, sort_order,
  /// singular_label, description and parent_code).
  Future<ReferenceRow> edit(
    String set,
    String code,
    Map<String, dynamic> changes,
  ) async => _item((await _api.patchJson(_row(set, code), changes)).body);

  Future<ReferenceRow> deactivate(String set, String code) async =>
      _item((await _api.post('${_row(set, code)}/deactivate')).body);

  Future<ReferenceRow> reactivate(String set, String code) async =>
      _item((await _api.post('${_row(set, code)}/reactivate')).body);

  ReferenceRow _item(Map<String, dynamic> body) =>
      ReferenceRow.fromJson(body['item'] as Map<String, dynamic>? ?? {});
}
