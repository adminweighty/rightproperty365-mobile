import '../../../core/api/api_client.dart';
import '../admin_data.dart' show titleFromCode;
import '../kit/admin_format.dart';

/// What a tax rule applies to, in the order they are offered.
const taxAppliesToLabels = {
  'SUBSCRIPTIONS': 'Subscriptions',
  'VENUE_BOOKINGS': 'Venue bookings',
  'LISTING_FEES': 'Listing fees',
};

/// The name of what a rule applies to.
String taxAppliesToLabel(String code) =>
    taxAppliesToLabels[code] ?? titleFromCode(code);

/// A tax rate of one country for one use, over a range of days.
class TaxRule {
  const TaxRule({
    required this.id,
    required this.marketCode,
    required this.taxName,
    required this.rate,
    required this.appliesTo,
    this.inclusive = false,
    this.effectiveFrom = '',
    this.effectiveTo,
    this.registrationNumberLabel,
    this.status = 'ACTIVE',
    this.isSample = false,
    this.notes,
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory TaxRule.fromJson(Map<String, dynamic> json) => TaxRule(
    id: json['id'] as String? ?? '',
    marketCode: json['market_code'] as String? ?? '',
    taxName: json['tax_name'] as String? ?? '',
    rate: '${json['rate'] ?? ''}',
    appliesTo: json['applies_to'] as String? ?? '',
    inclusive: json['inclusive'] as bool? ?? false,
    effectiveFrom: json['effective_from'] as String? ?? '',
    effectiveTo: json['effective_to'] as String?,
    registrationNumberLabel: json['registration_number_label'] as String?,
    status: json['status'] as String? ?? 'ACTIVE',
    isSample: json['is_sample'] as bool? ?? false,
    notes: json['notes'] as String?,
    createdAt: json['created_at'] as String? ?? '',
    updatedAt: json['updated_at'] as String? ?? '',
  );

  final String id;
  final String marketCode;
  final String taxName;

  /// A decimal percent as the API keeps it ("15", "12.5").
  final String rate;
  final String appliesTo;

  /// Whether prices already include the tax.
  final bool inclusive;

  /// The first instant it applies (RFC 3339).
  final String effectiveFrom;

  /// The instant it stops applying (not included); null: no end.
  final String? effectiveTo;
  final String? registrationNumberLabel;

  /// `ACTIVE` or `RETIRED`.
  final String status;

  /// A sample value still to be confirmed with a tax adviser.
  final bool isSample;
  final String? notes;
  final String createdAt;
  final String updatedAt;

  bool get retired => status == 'RETIRED';

  /// "VAT 15%".
  String get title => '$taxName $rate%';

  /// "included in prices" or "added to prices".
  String get inclusionText =>
      inclusive ? 'included in prices' : 'added to prices';
}

/// "Active" or "Retired".
String taxStatusLabel(String status) =>
    status == 'RETIRED' ? 'Retired' : 'Active';

/// The UTC day of an instant (or a plain day), as `YYYY-MM-DD`.
String? utcDayOf(String? value) {
  if (value == null || value.isEmpty) return null;
  if (parseDay(value) != null) return value;
  final at = DateTime.tryParse(value);
  return at == null ? null : isoDay(at.toUtc());
}

/// The start of a UTC day, as the API takes it.
String startOfUtcDay(String day) => '${day}T00:00:00Z';

/// "From 1 Mar 2026, open-ended" or "1 Mar 2026 to 28 Feb 2027" (the end
/// the API keeps is the day after the last).
String taxPeriodText(TaxRule rule) {
  final from = formatUtcDay(rule.effectiveFrom);
  final to = rule.effectiveTo;
  if (to == null || to.isEmpty) return 'From $from, open-ended';
  final end = DateTime.tryParse(to)?.toUtc();
  if (end == null) return '$from to $to';
  final last = DateTime.utc(end.year, end.month, end.day - 1);
  return '$from to ${formatUtcDay(isoDay(last))}';
}

/// The rate typed with leading zeros taken off ("015.50" → "15.50"),
/// decimals kept as typed.
String normaliseRate(String rate) {
  final m = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(rate.trim());
  if (m == null) return rate.trim();
  final whole = m[1]!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return m[2] == null ? whole : '$whole.${m[2]}';
}

/// What is wrong with a typed rate, or null.
String? rateProblem(String typed) {
  final rate = typed.trim();
  if (rate.isEmpty) {
    return 'Enter the rate as a percent, for example 15 or 12.5.';
  }
  final m = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(rate);
  if (m == null) {
    return 'Enter digits only, with a full stop for decimals: 15 or 12.5 '
        '(no % sign).';
  }
  if ((m[2]?.length ?? 0) > 4) return 'Use at most 4 decimal places.';
  final minor = toMinor(rate, 4);
  if (minor == null || minor > BigInt.from(1000000)) {
    return 'The rate must be from 0 to 100.';
  }
  return null;
}

/// The message shown under From when another rule covers the dates.
const taxOverlapMessage =
    'Another active rule of this country and use covers part of these '
    'dates. Change the dates, or retire or end the other rule first.';

/// The tax rules, as administrators manage them. Throws [ApiFailure].
class TaxRulesAdmin {
  TaxRulesAdmin(this._api);
  final ApiClient _api;

  static const _base = '/v1/admin/tax-rules';

  /// The rules matching the filters (empty ones are left out).
  Future<List<TaxRule>> list({
    String? market,
    String? appliesTo,
    String? status,
  }) async {
    final body = (await _api.get(
      withQuery(_base, {
        'market': market?.toUpperCase(),
        'applies_to': appliesTo,
        'status': status,
      }),
    )).body;
    return [
      for (final r in (body['tax_rules'] as List?) ?? const [])
        if (r is Map<String, dynamic>) TaxRule.fromJson(r),
    ];
  }

  Future<TaxRule> get(String id) async =>
      _rule((await _api.get('$_base/${Uri.encodeComponent(id)}')).body);

  Future<TaxRule> create(Map<String, dynamic> body) async =>
      _rule((await _api.postJson(_base, body)).body);

  Future<TaxRule> update(String id, Map<String, dynamic> body) async => _rule(
    (await _api.patchJson('$_base/${Uri.encodeComponent(id)}', body)).body,
  );

  /// Retires the rule; null when the answer carries no rule.
  Future<TaxRule?> retire(String id) async {
    final body = (await _api.postJson(
      '$_base/${Uri.encodeComponent(id)}/retire',
      const {},
    )).body;
    return body['tax_rule'] is Map<String, dynamic> ? _rule(body) : null;
  }

  /// The active rule for [market] and [appliesTo] on the UTC [day]
  /// (`YYYY-MM-DD`; null: now), or null when none covers it.
  Future<TaxRule?> lookup({
    required String market,
    required String appliesTo,
    String? day,
  }) async {
    final body = (await _api.get(
      withQuery('$_base/lookup', {
        'market': market.toUpperCase(),
        'applies_to': appliesTo,
        'at': day == null ? null : startOfUtcDay(day),
      }),
    )).body;
    final rule = body['tax_rule'];
    return rule is Map<String, dynamic> ? TaxRule.fromJson(rule) : null;
  }

  static TaxRule _rule(Map<String, dynamic> body) => TaxRule.fromJson(
    body['tax_rule'] is Map<String, dynamic>
        ? body['tax_rule'] as Map<String, dynamic>
        : body,
  );
}
