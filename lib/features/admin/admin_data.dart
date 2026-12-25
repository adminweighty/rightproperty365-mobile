import '../../core/api/api_client.dart';
import '../analytics/analytics_repository.dart';
import '../markets/data/market.dart';

/// A count per status (or stage, or role) with the API's label.
typedef LabelledCount = ({String key, String label, int count});

List<LabelledCount> _counts(Object? list, String keyName) => [
  for (final r in (list as List?) ?? const [])
    if (r is Map<String, dynamic>)
      (
        key: '${r[keyName] ?? ''}',
        label: r['label'] as String? ?? '${r[keyName] ?? ''}',
        count: r['count'] as int? ?? 0,
      ),
];

/// `GET /v1/admin/overview`: each section is present only for the roles
/// that may read it.
class AdminOverview {
  const AdminOverview({
    this.accounts,
    this.verifications,
    this.listings,
    this.requests,
  });

  factory AdminOverview.fromJson(Map<String, dynamic> json) {
    final a = json['accounts'] as Map<String, dynamic>?;
    final v = json['verifications'] as Map<String, dynamic>?;
    final l = json['listings'] as Map<String, dynamic>?;
    final r = json['requests'] as Map<String, dynamic>?;
    return AdminOverview(
      accounts: a == null
          ? null
          : (
              total: a['total'] as int? ?? 0,
              last7Days: a['last_7_days'] as int? ?? 0,
              last30Days: a['last_30_days'] as int? ?? 0,
              byRole: [
                for (final x in (a['by_role'] as List?) ?? const [])
                  if (x is Map<String, dynamic> && x['status'] == 'ACTIVE')
                    (
                      key: '${x['role']}',
                      label: x['label'] as String? ?? '${x['role']}',
                      count: x['count'] as int? ?? 0,
                    ),
              ],
            ),
      verifications: v == null
          ? null
          : (
              waiting: v['waiting'] as int? ?? 0,
              byStatus: _counts(v['by_status'], 'status'),
            ),
      listings: l == null
          ? null
          : (
              total: l['total'] as int? ?? 0,
              byStatus: _counts(l['by_status'], 'status'),
            ),
      requests: r == null
          ? null
          : (
              last7Days: r['last_7_days'] as int? ?? 0,
              last30Days: r['last_30_days'] as int? ?? 0,
              byStage: _counts(r['by_stage'], 'stage'),
              routingOpen:
                  (r['routing_exceptions'] as Map<String, dynamic>?)?['open']
                      as int? ??
                  0,
            ),
    );
  }

  final ({
    int total,
    int last7Days,
    int last30Days,
    List<LabelledCount> byRole,
  })?
  accounts;
  final ({int waiting, List<LabelledCount> byStatus})? verifications;
  final ({int total, List<LabelledCount> byStatus})? listings;
  final ({
    int last7Days,
    int last30Days,
    List<LabelledCount> byStage,
    int routingOpen,
  })?
  requests;

  int listingsIn(String status) {
    for (final s in listings?.byStatus ?? const <LabelledCount>[]) {
      if (s.key == status) return s.count;
    }
    return 0;
  }

  /// Everything waiting for an administrator: applications to check,
  /// listings to review and requests nobody received.
  int get waiting =>
      (verifications?.waiting ?? 0) +
      listingsIn('PENDING_REVIEW') +
      (requests?.routingOpen ?? 0);
}

/// `GET /v1/admin/analytics/summary`: the platform's listing statistics,
/// with each country's totals.
class AdminAnalytics {
  const AdminAnalytics(this.report, this.markets);

  factory AdminAnalytics.fromJson(
    Map<String, dynamic> json,
  ) => AdminAnalytics(AnalyticsReport.fromJson(json), [
    for (final m in (json['markets'] as List?) ?? const [])
      if (m is Map<String, dynamic>)
        (
          code: m['market_code'] as String? ?? '',
          views: (m['totals'] as Map<String, dynamic>?)?['views'] as int? ?? 0,
          enquiries:
              (m['totals'] as Map<String, dynamic>?)?['enquiries'] as int? ?? 0,
        ),
  ]);

  final AnalyticsReport report;
  final List<({String code, int views, int enquiries})> markets;
}

/// A section of the report summary: counts per group (a status, or an
/// account role for new accounts) and country.
typedef ReportRow = ({String group, String? market, int count});

/// `GET /v1/admin/reports/summary`.
class ReportSummary {
  const ReportSummary({
    this.newUsers = const [],
    this.subscriptions = const [],
    this.revenue = const [],
  });

  factory ReportSummary.fromJson(Map<String, dynamic> json) {
    List<ReportRow> rows(String section) => [
      for (final r
          in ((json[section] as Map<String, dynamic>?)?['rows'] as List?) ??
              const [])
        if (r is Map<String, dynamic>)
          (
            group: '${r['group']}',
            market: r['market_code'] as String?,
            count: r['count'] as int? ?? 0,
          ),
    ];
    return ReportSummary(
      newUsers: rows('new_users'),
      subscriptions: rows('subscriptions'),
      revenue: [
        for (final r in (json['revenue'] as List?) ?? const [])
          if (r is Map<String, dynamic>)
            (
              currency: r['currency_code'] as String? ?? '',
              market: r['market_code'] as String?,
              total: '${r['total'] ?? '0'}',
              payments: r['payments'] as int? ?? 0,
            ),
      ],
    );
  }

  final List<ReportRow> newUsers;
  final List<ReportRow> subscriptions;

  /// Per currency, never added across currencies.
  final List<({String currency, String? market, String total, int payments})>
  revenue;

  /// A section's counts added up per group across countries, largest first.
  static List<({String group, int count})> byGroup(List<ReportRow> rows) {
    final totals = <String, int>{};
    for (final r in rows) {
      totals[r.group] = (totals[r.group] ?? 0) + r.count;
    }
    return [
      for (final e in totals.entries)
        if (e.value > 0) (group: e.key, count: e.value),
    ]..sort((a, b) => b.count.compareTo(a.count));
  }
}

/// A country's name for its code: "Zimbabwe", never "ZW".
String countryName(String code) {
  for (final m in markets) {
    if (m.code == code) return m.name;
  }
  return const {
        'ZM': 'Zambia',
        'MZ': 'Mozambique',
        'NA': 'Namibia',
        'KE': 'Kenya',
        'NG': 'Nigeria',
        'GH': 'Ghana',
        'MW': 'Malawi',
        'TZ': 'Tanzania',
        'UG': 'Uganda',
        'GB': 'United Kingdom',
        'US': 'United States',
      }[code] ??
      code;
}

/// "SUPER_ADMIN" as "Super admin".
String titleFromCode(String code) {
  if (code == 'NONE') return 'No role yet';
  final words = code.toLowerCase().split('_');
  return [
    if (words.isNotEmpty && words.first.isNotEmpty)
      words.first[0].toUpperCase() + words.first.substring(1),
    ...words.skip(1),
  ].join(' ');
}

/// What the administrator dashboard reads. Throws [ApiFailure].
class AdminRepository {
  AdminRepository(this._api);

  final ApiClient _api;

  /// For the administrator pages' own requests.
  ApiClient get api => _api;

  Future<AdminOverview> overview() async =>
      AdminOverview.fromJson((await _api.get('/v1/admin/overview')).body);

  Future<AdminAnalytics> analytics() async => AdminAnalytics.fromJson(
    (await _api.get('/v1/admin/analytics/summary?period=30d')).body,
  );

  /// [from] and [to] are UTC days (`YYYY-MM-DD`), both included.
  Future<ReportSummary> reportSummary({
    required String from,
    required String to,
  }) async => ReportSummary.fromJson(
    (await _api.get(
      '/v1/admin/reports/summary'
      '?from=${Uri.encodeQueryComponent(from)}'
      '&to=${Uri.encodeQueryComponent(to)}',
    )).body,
  );
}
