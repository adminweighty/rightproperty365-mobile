import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// The names of a country's states.
const marketStatusLabels = {
  'PLANNED': 'Planned',
  'ACTIVE': 'Live',
  'SUSPENDED': 'Suspended',
};

/// The name of a country's state.
String marketStatusLabel(String status) =>
    marketStatusLabels[status] ?? sentenceFromCode(status);

/// The colour of a country's state.
Tone marketStatusTone(String status) => switch (status) {
  'PLANNED' => Tone.info,
  'ACTIVE' => Tone.success,
  _ => Tone.neutral,
};

/// A country the platform serves, or is preparing to.
class Market {
  const Market({
    required this.code,
    required this.name,
    this.currencyCode = '',
    this.extraCurrencies = const [],
    this.timezone = '',
    this.status = 'PLANNED',
    this.defaultPackageCode,
    this.notice,
    this.updatedAt = '',
  });

  factory Market.fromJson(Map<String, dynamic> json) => Market(
    code: json['code'] as String? ?? '',
    name: json['name'] as String? ?? '',
    currencyCode: json['currency_code'] as String? ?? '',
    extraCurrencies: [
      for (final c in (json['extra_currencies'] as List?) ?? const [])
        if (c is String) c,
    ],
    timezone: json['timezone'] as String? ?? '',
    status: json['status'] as String? ?? 'PLANNED',
    defaultPackageCode: json['default_package_code'] as String?,
    notice: json['notice'] as String?,
    updatedAt: json['updated_at'] as String? ?? '',
  );

  final String code;
  final String name;
  final String currencyCode;
  final List<String> extraCurrencies;
  final String timezone;
  final String status;
  final String? defaultPackageCode;
  final String? notice;
  final String updatedAt;

  bool get live => status == 'ACTIVE';

  /// "BWP, USD, ZAR · Africa/Gaborone".
  String get currenciesLine =>
      '${[currencyCode, ...extraCurrencies].join(', ')} · $timezone';
}

/// What still stops a country going live.
class Readiness {
  const Readiness({
    this.ready = false,
    this.problems = const [],
    this.warnings = const [],
  });

  factory Readiness.fromJson(Map<String, dynamic>? json) => Readiness(
    ready: json?['ready'] as bool? ?? false,
    problems: [
      for (final p in (json?['problems'] as List?) ?? const [])
        if (p is String) p,
    ],
    warnings: [
      for (final w in (json?['warnings'] as List?) ?? const [])
        if (w is String) w,
    ],
  );

  final bool ready;
  final List<String> problems;
  final List<String> warnings;
}

/// A country with what stops it going live.
typedef MarketDetail = ({Market market, Readiness readiness});

/// The editable fields of a country.
class MarketFields {
  const MarketFields({
    required this.name,
    required this.currencyCode,
    required this.extraCurrencies,
    required this.timezone,
    required this.defaultPackageCode,
    required this.notice,
  });

  final String name;
  final String currencyCode;

  /// As typed: split on commas and spaces when sent.
  final String extraCurrencies;
  final String timezone;
  final String defaultPackageCode;
  final String notice;

  /// Every field, always: an empty package or notice goes as "".
  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'currency_code': currencyCode.trim().toUpperCase(),
    'extra_currencies': splitCurrencies(extraCurrencies),
    'timezone': timezone.trim(),
    'default_package_code': defaultPackageCode.trim().toUpperCase(),
    'notice': notice.trim(),
  };
}

/// "usd, zar  gbp" → ["USD", "ZAR", "GBP"].
List<String> splitCurrencies(String text) => [
  for (final part in text.toUpperCase().split(RegExp(r'[\s,]+')))
    if (part.isNotEmpty) part,
];

/// The countries the platform serves (`/v1/admin/markets`).
class MarketsAdmin {
  MarketsAdmin(this._api);

  final ApiClient _api;

  static const _base = '/v1/admin/markets';

  Future<List<Market>> list({String? status}) async {
    final body = (await _api.get(withQuery(_base, {'status': status}))).body;
    return [
      for (final m in (body['items'] as List?) ?? const [])
        if (m is Map<String, dynamic>) Market.fromJson(m),
    ];
  }

  Future<MarketDetail> read(String code) async =>
      _detail((await _api.get('$_base/${Uri.encodeComponent(code)}')).body);

  Future<MarketDetail> save(String code, MarketFields fields) async => _detail(
    (await _api.patchJson(
      '$_base/${Uri.encodeComponent(code)}',
      fields.toJson(),
    )).body,
  );

  /// Puts the country live (`ACTIVE`) or suspends it (`SUSPENDED`).
  Future<MarketDetail?> setStatus(String code, String status) async {
    final body = (await _api.patchJson('$_base/${Uri.encodeComponent(code)}', {
      'status': status,
    })).body;
    return body['market'] is Map<String, dynamic> ? _detail(body) : null;
  }

  Future<Market> create({
    required String code,
    required String name,
    required String currencyCode,
    required String timezone,
  }) async {
    final body = (await _api.postJson(_base, {
      'code': code.trim().toUpperCase(),
      'name': name.trim(),
      'currency_code': currencyCode.trim().toUpperCase(),
      'timezone': timezone.trim(),
    })).body;
    return Market.fromJson(
      body['market'] as Map<String, dynamic>? ?? {'code': code},
    );
  }

  MarketDetail _detail(Map<String, dynamic> body) => (
    market: Market.fromJson(body['market'] as Map<String, dynamic>? ?? {}),
    readiness: Readiness.fromJson(body['readiness'] as Map<String, dynamic>?),
  );
}
