import '../../../core/api/api_client.dart';
import '../admin_data.dart' show ReportRow;
import '../kit/admin_format.dart';

int _int(Object? value) => switch (value) {
  final num n => n.toInt(),
  final String s => int.tryParse(s) ?? 0,
  _ => 0,
};

String? _day(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return value.length > 10 ? value.substring(0, 10) : value;
}

Map<String, dynamic> _map(Object? value) =>
    value is Map<String, dynamic> ? value : const {};

// ---- Reports ----------------------------------------------------------------------------

/// One section of the report summary: its total and the counts per group
/// (a status, or an account role for new accounts) and country.
class ReportSection {
  const ReportSection({this.total = 0, this.rows = const []});

  factory ReportSection.fromJson(Object? json) {
    final j = _map(json);
    return ReportSection(
      total: _int(j['total']),
      rows: [
        for (final r in (j['rows'] as List?) ?? const [])
          if (r is Map<String, dynamic>)
            (
              group: '${r['group'] ?? 'NONE'}',
              market: r['market_code'] as String?,
              count: _int(r['count']),
            ),
      ],
    );
  }

  final int total;
  final List<ReportRow> rows;

  /// Whether the rows cover more than one country (no country counts as
  /// one of them).
  bool get spansMarkets => {for (final r in rows) r.market}.length > 1;

  /// The groups with their total and the count per country, largest first.
  List<ReportGroup> get groups {
    final byGroup = <String, Map<String?, int>>{};
    for (final r in rows) {
      final markets = byGroup.putIfAbsent(r.group, () => {});
      markets[r.market] = (markets[r.market] ?? 0) + r.count;
    }
    return [
      for (final e in byGroup.entries)
        (
          group: e.key,
          total: e.value.values.fold(0, (s, n) => s + n),
          byMarket: e.value,
        ),
    ]..sort((a, b) => b.total.compareTo(a.total));
  }
}

/// A group of a report section: its total and its count per country.
typedef ReportGroup = ({String group, int total, Map<String?, int> byMarket});

/// Money recorded in one currency (and country). Currencies are never added
/// together.
typedef RevenueRow = ({
  String currency,
  String? market,
  String total,
  int payments,
});

/// What a report section is called and how it is explained.
typedef ReportSectionInfo = ({
  String key,
  String title,
  String groupHeader,
  String intro,
});

/// The report's sections, in order.
const reportSections = <ReportSectionInfo>[
  (
    key: 'new_users',
    title: 'New accounts',
    groupHeader: 'Role',
    intro:
        'By the role chosen. A person with several roles counts once per '
        'role. Administrators are not counted.',
  ),
  (
    key: 'onboarding_applications',
    title: 'Applications',
    groupHeader: 'Status now',
    intro: 'Applications for professional roles started in the range.',
  ),
  (
    key: 'listings',
    title: 'Listings',
    groupHeader: 'Status now',
    intro: 'Listings created in the range.',
  ),
  (
    key: 'property_requests',
    title: 'Property requests',
    groupHeader: 'Stage now',
    intro: 'Requests sent in the range.',
  ),
  (
    key: 'business_enquiries',
    title: 'Business enquiries',
    groupHeader: 'Status now',
    intro: 'Enquiries sent to businesses in the directory.',
  ),
  (
    key: 'leases',
    title: 'Leases',
    groupHeader: 'Status now',
    intro: 'Leases drafted in the range.',
  ),
  (
    key: 'agreements',
    title: 'Agreements',
    groupHeader: 'Status now',
    intro: 'Documents sent for signature. They have no country.',
  ),
  (
    key: 'subscriptions',
    title: 'Subscriptions',
    groupHeader: 'Status now',
    intro: 'Subscriptions requested in the range.',
  ),
];

/// `GET /v1/admin/reports/summary`: what was created over a range of days,
/// grouped by its status now.
class ReportFigures {
  const ReportFigures({
    required this.from,
    required this.to,
    this.marketCodes,
    this.sections = const {},
    this.revenue = const [],
  });

  factory ReportFigures.fromJson(Map<String, dynamic> json) => ReportFigures(
    from: _day(json['from']) ?? '',
    to: _day(json['to']) ?? '',
    marketCodes: switch (json['market_codes']) {
      final List l => [for (final c in l) '$c'],
      _ => null,
    },
    sections: {
      for (final s in reportSections)
        s.key: ReportSection.fromJson(json[s.key]),
    },
    revenue: [
      for (final r in (json['revenue'] as List?) ?? const [])
        if (r is Map<String, dynamic>)
          (
            currency: r['currency_code'] as String? ?? '',
            market: r['market_code'] as String?,
            total: '${r['total'] ?? '0'}',
            payments: _int(r['payments']),
          ),
    ]..sort(_byCurrencyThenMarket),
  );

  /// The days actually used (`YYYY-MM-DD`, UTC, both included).
  final String from;
  final String to;

  /// Null means every country.
  final List<String>? marketCodes;
  final Map<String, ReportSection> sections;
  final List<RevenueRow> revenue;

  ReportSection section(String key) => sections[key] ?? const ReportSection();
}

int _byCurrencyThenMarket(RevenueRow a, RevenueRow b) {
  final c = a.currency.compareTo(b.currency);
  return c != 0 ? c : (a.market ?? '').compareTo(b.market ?? '');
}

const _subscriptionWords = {
  'PENDING_PAYMENT': 'Awaiting payment',
  'ACTIVE': 'Active',
  'EXPIRED': 'Ended',
  'REJECTED': 'Rejected',
  'CANCELLED': 'Cancelled',
};

const _groupWords = {
  'NONE': 'No role',
  'ROUTING_EXCEPTION': 'Could not be sent to anyone',
  'PENDING_REVIEW': 'Waiting for review',
  'CHANGES_REQUESTED': 'Changes requested',
};

/// "SOME_CODE" as "Some Code".
String titleCaseCode(String code) => code
    .toLowerCase()
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// A report group in words: an account role's name for new accounts, a
/// subscription status for subscriptions, then the fixed words, else the
/// code title-cased.
String reportGroupLabel(
  String section,
  String group, [
  Map<String, String> roleLabels = const {},
]) {
  if (section == 'new_users') {
    final label = roleLabels[group];
    if (label != null && label.isNotEmpty) return label;
  }
  if (section == 'subscriptions') {
    final word = _subscriptionWords[group];
    if (word != null) return word;
  }
  return _groupWords[group] ?? titleCaseCode(group);
}

// ---- Analytics --------------------------------------------------------------------------

/// The figures every analytics report counts, in the order they are shown.
const analyticsMeasures = [
  'impressions',
  'views',
  'unique_views',
  'contact_clicks',
  'video_plays',
  'saves',
  'enquiries',
  'viewing_requests',
  'appointments_confirmed',
  'relists',
];

/// The ten totals; a missing number reads as 0.
Map<String, int> readTotals(Object? json) {
  final j = _map(json);
  return {for (final k in analyticsMeasures) k: _int(j[k])};
}

/// One market-local day of listing figures.
typedef AnalyticsDayFigures = ({
  String date,
  int views,
  int uniqueViews,
  int impressions,
  int enquiries,
});

/// A count per traffic source or device class.
typedef Breakdown = ({String key, int count});

/// A listing among the most viewed.
class TopListingFigures {
  const TopListingFigures({
    required this.id,
    this.title = '',
    this.reference,
    this.slug,
    this.marketCode,
    this.views = 0,
    this.uniqueViews = 0,
    this.contactClicks = 0,
    this.enquiries = 0,
  });

  factory TopListingFigures.fromJson(Map<String, dynamic> json) {
    final figures = json['totals'] is Map<String, dynamic>
        ? json['totals'] as Map<String, dynamic>
        : json;
    final reference = json['reference'];
    return TopListingFigures(
      id: '${json['listing_id'] ?? json['id'] ?? ''}',
      title: json['title'] as String? ?? '',
      reference: reference == null || '$reference'.isEmpty
          ? null
          : '$reference',
      slug: json['slug'] as String?,
      marketCode: json['market_code'] as String?,
      views: _int(figures['views']),
      uniqueViews: _int(figures['unique_views']),
      contactClicks: _int(figures['contact_clicks']),
      enquiries: _int(figures['enquiries']),
    );
  }

  final String id;
  final String title;
  final String? reference;
  final String? slug;
  final String? marketCode;
  final int views;
  final int uniqueViews;
  final int contactClicks;
  final int enquiries;

  /// The title, else "Listing {reference}", else "Untitled listing".
  String get name => title.trim().isNotEmpty
      ? title
      : reference != null
      ? 'Listing $reference'
      : 'Untitled listing';
}

/// One country's totals.
typedef MarketFigures = ({String code, Map<String, int> totals});

/// `GET /v1/admin/analytics/summary`, read the tolerant way the website
/// reads it: other names for some fields are accepted and a missing number
/// is 0.
class AdminAnalyticsReport {
  const AdminAnalyticsReport({
    required this.period,
    this.from,
    this.to,
    this.totals = const {},
    this.conversion,
    this.ctr,
    this.daily = const [],
    this.sources = const [],
    this.devices = const [],
    this.refreshedAt,
    this.nearRealTime = false,
    this.filteredBotEvents = 0,
    this.lateEventsDropped = 0,
    this.market,
    this.markets = const [],
    this.topListings = const [],
  });

  factory AdminAnalyticsReport.fromJson(Map<String, dynamic> json) {
    final period = json['period'] as String? ?? '30d';
    final totals = readTotals(json['totals']);
    final views = totals['views']!;
    double? rate(Object? given, int part) => given is num
        ? given.toDouble()
        : views > 0
        ? part / views
        : null;
    return AdminAnalyticsReport(
      period: period,
      from: _day(json['from']),
      to: _day(json['to']),
      totals: totals,
      conversion: rate(json['conversion'], totals['enquiries']!),
      ctr: rate(json['ctr'], totals['contact_clicks']!),
      daily: [
        for (final d in (json['daily'] ?? json['series']) as List? ?? const [])
          if (d is Map<String, dynamic> && _day(d['date'] ?? d['day']) != null)
            (
              date: _day(d['date'] ?? d['day'])!,
              views: _int(d['views']),
              uniqueViews: _int(d['unique_views']),
              impressions: _int(d['impressions']),
              enquiries: _int(d['enquiries']),
            ),
      ],
      sources: readBreakdown(json['sources']),
      devices: readBreakdown(json['devices']),
      refreshedAt: json['refreshed_at'] as String?,
      nearRealTime: json['near_real_time'] == true || period == '24h',
      filteredBotEvents: _int(json['filtered_bot_events']),
      lateEventsDropped: _int(json['late_events_dropped']),
      market: json['market'] as String?,
      markets: [
        for (final m in (json['markets'] as List?) ?? const [])
          if (m is Map<String, dynamic>)
            (
              code: '${m['market_code'] ?? m['market'] ?? ''}',
              totals: readTotals(m['totals'] is Map ? m['totals'] : m),
            ),
      ],
      topListings: [
        for (final t in (json['top_listings'] as List?) ?? const [])
          if (t is Map<String, dynamic>) TopListingFigures.fromJson(t),
      ],
    );
  }

  final String period;

  /// First and last market-local day (`YYYY-MM-DD`).
  final String? from;
  final String? to;
  final Map<String, int> totals;

  /// Enquiries ÷ listing views; null when there were no views.
  final double? conversion;

  /// Contact clicks ÷ listing views; null when there were no views.
  final double? ctr;
  final List<AnalyticsDayFigures> daily;
  final List<Breakdown> sources;
  final List<Breakdown> devices;

  /// When the totals were last brought up to date (UTC), if known.
  final String? refreshedAt;
  final bool nearRealTime;
  final int filteredBotEvents;
  final int lateEventsDropped;
  final String? market;
  final List<MarketFigures> markets;
  final List<TopListingFigures> topListings;

  int total(String key) => totals[key] ?? 0;

  /// Nothing was counted: every total is 0 and no day has a view or an
  /// impression.
  bool get isEmpty =>
      totals.values.every((v) => v == 0) &&
      daily.every((d) => d.views == 0 && d.impressions == 0);
}

/// Sources or devices: a list of `{key|source|device, count|views|value}`
/// or a `{key: count}` map.
List<Breakdown> readBreakdown(Object? json) {
  if (json is Map) {
    return [
      for (final e in json.entries) (key: '${e.key}', count: _int(e.value)),
    ];
  }
  return [
    for (final r in (json as List?) ?? const [])
      if (r is Map)
        (
          key: '${r['key'] ?? r['source'] ?? r['device'] ?? ''}',
          count: _int(r['count'] ?? r['views'] ?? r['value']),
        ),
  ];
}

/// The periods an administrator can choose.
const analyticsPeriods = <({String value, String label})>[
  (value: '24h', label: 'Last 24 hours'),
  (value: '7d', label: 'Last 7 days'),
  (value: '30d', label: 'Last 30 days'),
  (value: 'custom', label: 'Choose dates'),
];

const sourceLabels = {
  'direct': 'Direct or unknown',
  'search_engine': 'Search engines',
  'social': 'Social media',
  'internal': 'From RightProperty365',
  'email': 'Email',
  'other': 'Other websites',
  'server': 'Recorded by our servers',
};

const deviceLabels = {
  'mobile': 'Phones',
  'tablet': 'Tablets',
  'desktop': 'Computers',
  'unknown': 'Unknown',
};

/// "4.2%", "25%": one decimal place, none for a whole number.
String rateText(double rate) {
  final text = (rate * 100).toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}%';
}

// ---- Requests ---------------------------------------------------------------------------

/// What the Reports and Analytics pages read. Throws [ApiFailure].
class InsightsRepository {
  InsightsRepository(this._api);

  final ApiClient _api;

  /// [from] and [to] are UTC days (`YYYY-MM-DD`), both included; each is
  /// left out when empty, and the server's default range applies.
  Future<ReportFigures> reportSummary({
    String? from,
    String? to,
    String? market,
  }) async => ReportFigures.fromJson(
    (await _api.get(
      withQuery('/v1/admin/reports/summary', {
        'from': from,
        'to': to,
        'market': market,
      }),
    )).body,
  );

  /// The names of the account roles (`GET /v1/reference`, set
  /// `account_roles`). Empty when they cannot be read.
  Future<Map<String, String>> roleLabels() async {
    try {
      final body = (await _api.get('/v1/reference')).body;
      final sets = body['sets'] ?? _map(body['data'])['sets'];
      final roles = _map(sets)['account_roles'];
      return {
        for (final r in roles is List ? roles : const [])
          if (r is Map<String, dynamic> && r['code'] is String)
            r['code'] as String: r['label'] as String? ?? '',
      };
    } on ApiFailure {
      return const {};
    }
  }

  /// [period] is `24h`, `7d`, `30d` or `custom` (with [from] and [to]).
  Future<AdminAnalyticsReport> analytics({
    required String period,
    String? from,
    String? to,
    String? market,
  }) async => AdminAnalyticsReport.fromJson(
    (await _api.get(
      withQuery('/v1/admin/analytics/summary', {
        'period': period,
        'from': period == 'custom' ? from : null,
        'to': period == 'custom' ? to : null,
        'market': market,
      }),
    )).body,
  );

  /// The countries a Market Administrator administers, from the
  /// administrator's roles in `GET /v1/admin/overview`. Null means every
  /// country (a role with no country, or the roles could not be read).
  Future<List<String>?> administeredMarkets() async {
    try {
      final body = (await _api.get('/v1/admin/overview')).body;
      final codes = <String>{};
      for (final r in (body['roles'] as List?) ?? const []) {
        if (r is! Map<String, dynamic> || r['role'] != 'MARKET_ADMIN') {
          continue;
        }
        final code = r['market_code'];
        if (code is! String || code.isEmpty) return null;
        codes.add(code);
      }
      return codes.isEmpty ? null : (codes.toList()..sort());
    } on ApiFailure {
      return null;
    }
  }
}
