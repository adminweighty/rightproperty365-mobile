import '../../core/api/api_client.dart';
import '../analytics/analytics_repository.dart';
import '../workspace/workspace.dart';

/// One counter of `GET /v1/me/dashboard`, for example `requests.new`.
class PortalCounter {
  const PortalCounter({
    required this.key,
    required this.label,
    required this.value,
    required this.group,
    this.target,
  });

  factory PortalCounter.fromJson(Map<String, dynamic> json) => PortalCounter(
    key: json['key'] as String? ?? '',
    label: json['label'] as String? ?? '',
    value: json['value'] as int? ?? 0,
    group: json['group'] as String? ?? '',
    target: json['target'] as String?,
  );

  final String key;
  final String label;
  final int value;

  /// `requests`, `requests_by_stage`, `appointments`, `listings`, ...
  final String group;

  /// Where the counter points (`DashboardTarget`), or null.
  final String? target;
}

/// One "what needs your attention" item.
class PortalAction {
  const PortalAction({
    required this.code,
    required this.text,
    this.target,
    this.count,
    this.role,
  });

  factory PortalAction.fromJson(Map<String, dynamic> json) => PortalAction(
    code: json['code'] as String? ?? '',
    text: json['text'] as String? ?? '',
    target: json['target'] as String?,
    count: json['count'] as int?,
    role: json['role'] as String?,
  );

  final String code;
  final String text;
  final String? target;
  final int? count;
  final String? role;
}

/// A role on the welcome band: label and status.
typedef PortalRole = ({String role, String label, String status});

/// An open verification application of a role.
typedef PortalOnboarding = ({
  String roleLabel,
  String status,
  String statusLabel,
});

/// A received request in `recent.received_requests`.
typedef PortalReceivedRequest = ({
  String id,
  String contactName,
  String? listingTitle,
  String? stage,
  String? stageLabel,
  DateTime? createdAt,
});

/// The person's own request in `recent.my_requests`.
typedef PortalOwnRequest = ({
  String id,
  String reference,
  String? listingTitle,
  String statusLabel,
  DateTime? createdAt,
});

/// An appointment in `recent.appointments`.
typedef PortalAppointment = ({
  String id,
  String reference,
  String statusLabel,
  DateTime start,
  String timezone,
  String? listingTitle,
  bool received,
});

/// `GET /v1/me/dashboard` as the portal dashboard reads it. The API decides
/// every count and scopes it; nothing here works out who may see what.
class PortalDashboard {
  const PortalDashboard({
    required this.kind,
    required this.name,
    required this.work,
    this.roles = const [],
    this.receivesRequests = false,
    this.managesAppointments = false,
    this.onboarding = const [],
    this.counters = const [],
    this.needsAttention = 0,
    this.nextActions = const [],
    this.receivedRequests = const [],
    this.ownRequests = const [],
    this.appointments = const [],
  });

  factory PortalDashboard.fromJson(Map<String, dynamic> json) {
    final capabilities =
        json['capabilities'] as Map<String, dynamic>? ?? const {};
    final recent = json['recent'] as Map<String, dynamic>? ?? const {};
    List<Map<String, dynamic>> list(Object? value) => [
      for (final item in (value as List?) ?? const [])
        if (item is Map<String, dynamic>) item,
    ];
    DateTime? when(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toUtc() : null;
    String? title(Object? listing) =>
        listing is Map<String, dynamic> ? listing['title'] as String? : null;

    return PortalDashboard(
      kind: json['kind'] as String? ?? '',
      name: json['name'] as String? ?? '',
      work: Workspace.fromJson(json),
      roles: [
        for (final r in list(json['roles']))
          (
            role: r['role'] as String? ?? '',
            label: r['label'] as String? ?? '',
            status: r['status'] as String? ?? '',
          ),
      ],
      receivesRequests: capabilities['receives_requests'] == true,
      managesAppointments: capabilities['manages_appointments'] == true,
      onboarding: [
        for (final o in list(json['onboarding']))
          if (o['status'] != 'APPROVED')
            (
              roleLabel: o['role_label'] as String? ?? '',
              status: o['status'] as String? ?? '',
              statusLabel: o['status_label'] as String? ?? '',
            ),
      ],
      counters: [
        for (final c in list(json['counters'])) PortalCounter.fromJson(c),
      ],
      needsAttention: json['needs_attention'] as int? ?? 0,
      nextActions: [
        for (final a in list(json['next_actions'])) PortalAction.fromJson(a),
      ],
      receivedRequests: [
        for (final r in list(recent['received_requests']))
          if (r['request_id'] is String)
            (
              id: r['request_id'] as String,
              contactName:
                  (r['contact'] as Map<String, dynamic>?)?['name'] as String? ??
                  'Someone',
              listingTitle: title(r['listing']),
              stage: r['stage'] as String?,
              stageLabel: r['stage_label'] as String?,
              createdAt: when(r['created_at']),
            ),
      ],
      ownRequests: [
        for (final r in list(recent['my_requests']))
          if (r['request_id'] is String)
            (
              id: r['request_id'] as String,
              reference: r['reference'] as String? ?? '',
              listingTitle: title(r['listing']),
              statusLabel:
                  r['status_label'] as String? ?? r['status'] as String? ?? '',
              createdAt: when(r['created_at']),
            ),
      ],
      appointments: [
        for (final a in list(recent['appointments']))
          if (a['id'] is String && when(a['start_utc']) != null)
            (
              id: a['id'] as String,
              reference: a['reference'] as String? ?? '',
              statusLabel: a['status_label'] as String? ?? '',
              start: when(a['start_utc'])!,
              timezone: a['timezone'] as String? ?? 'Africa/Harare',
              listingTitle: title(a['listing']),
              received: a['side'] == 'PROFESSIONAL',
            ),
      ],
    );
  }

  /// `PROFESSIONAL`, `DIRECT_OWNER`, `PROFESSIONAL_PENDING` or `SEEKER`.
  final String kind;
  final String name;

  /// The organisations and capabilities the work pages are offered from.
  final Workspace work;
  final List<PortalRole> roles;
  final bool receivesRequests;
  final bool managesAppointments;
  final List<PortalOnboarding> onboarding;
  final List<PortalCounter> counters;
  final int needsAttention;
  final List<PortalAction> nextActions;
  final List<PortalReceivedRequest> receivedRequests;
  final List<PortalOwnRequest> ownRequests;
  final List<PortalAppointment> appointments;

  /// Listings live now, or null when the person has no listing counters.
  int? get liveListings {
    for (final c in counters) {
      if (c.key == 'listings.status.PUBLISHED') return c.value;
    }
    return null;
  }
}

/// A rate the API sends as a four-place decimal string ("0.2500"), or null.
double? _rate(Object? value) => switch (value) {
  final num n => n.toDouble(),
  final String s => double.tryParse(s),
  _ => null,
};

/// One breakdown row of the lead funnel (by agent, kind, listing or
/// campaign).
typedef FunnelRow = ({
  String key,
  String label,
  int received,
  int converted,
  double? conversionRate,
  double? medianFirstResponseMinutes,
});

/// `LeadFunnelReport`: how the requests of the last days were handled.
class LeadFunnelReport {
  const LeadFunnelReport({
    required this.received,
    this.steps = const [],
    this.responded = 0,
    this.neverResponded = 0,
    this.medianMinutes,
    this.within1h = 0,
    this.within24h = 0,
    this.within24hRate,
    this.byAgent = const [],
    this.byRequestType = const [],
    this.byListing = const [],
    this.byCampaign = const [],
  });

  factory LeadFunnelReport.fromJson(Map<String, dynamic> json) {
    final time = json['response_time'] as Map<String, dynamic>? ?? const {};
    List<Map<String, dynamic>> list(Object? value) => [
      for (final item in (value as List?) ?? const [])
        if (item is Map<String, dynamic>) item,
    ];
    FunnelRow row(Map<String, dynamic> r, String key, String label) => (
      key: key,
      label: label,
      received: r['received'] as int? ?? 0,
      converted: r['converted'] as int? ?? 0,
      conversionRate: _rate(r['conversion_rate']),
      medianFirstResponseMinutes: (r['median_first_response_minutes'] as num?)
          ?.toDouble(),
    );
    return LeadFunnelReport(
      received: json['received'] as int? ?? 0,
      steps: [
        for (final s in list(json['steps']))
          (
            step: s['step'] as String? ?? '',
            label: s['label'] as String? ?? '',
            reached: s['reached'] as int? ?? 0,
            fromReceived: _rate(s['conversion_from_received']),
          ),
      ],
      responded: time['responded'] as int? ?? 0,
      neverResponded: time['never_responded'] as int? ?? 0,
      medianMinutes: (time['median_minutes'] as num?)?.toDouble(),
      within1h: time['within_1h'] as int? ?? 0,
      within24h: time['within_24h'] as int? ?? 0,
      within24hRate: _rate(time['within_24h_rate']),
      byAgent: [
        for (final r in list(json['by_agent']))
          row(
            r,
            r['user_id'] as String? ?? 'unassigned',
            r['name'] as String? ?? 'Not assigned',
          ),
      ],
      byRequestType: [
        for (final r in list(json['by_request_type']))
          row(
            r,
            r['request_type'] as String? ?? '',
            r['label'] as String? ?? r['request_type'] as String? ?? '',
          ),
      ],
      byListing: [
        for (final r in list(json['by_listing']))
          if (r['listing'] is Map<String, dynamic>)
            row(
              r,
              r['listing_id'] as String? ?? '',
              (r['listing'] as Map<String, dynamic>)['title'] as String? ?? '',
            ),
      ],
      byCampaign: [
        for (final (i, r) in list(json['by_campaign']).indexed)
          if (r['campaign'] case final Map<String, dynamic> c)
            row(r, '$i', '${c['campaign']} (${c['source']})'),
      ],
    );
  }

  final int received;
  final List<({String step, String label, int reached, double? fromReceived})>
  steps;
  final int responded;
  final int neverResponded;

  /// Half of the requests were answered faster than this; null when none.
  final double? medianMinutes;
  final int within1h;
  final int within24h;
  final double? within24hRate;
  final List<FunnelRow> byAgent;
  final List<FunnelRow> byRequestType;
  final List<FunnelRow> byListing;
  final List<FunnelRow> byCampaign;

  /// Requests that reached the "converted" step.
  int get converted {
    for (final s in steps) {
      if (s.step == 'CONVERTED') return s.reached;
    }
    return 0;
  }

  double? get conversion {
    for (final s in steps) {
      if (s.step == 'CONVERTED') return s.fromReceived;
    }
    return null;
  }
}

/// What the professional portal's dashboard reads. Throws [ApiFailure].
class PortalRepository {
  PortalRepository(this._api);

  final ApiClient _api;

  Future<PortalDashboard> dashboard() async =>
      PortalDashboard.fromJson((await _api.get('/v1/me/dashboard')).body);

  /// The lead funnel from [from] to [to] (inclusive days, `YYYY-MM-DD`) of
  /// an organisation, or of the person's own requests when
  /// [organisationId] is null (an owner without an organisation).
  Future<LeadFunnelReport> leadFunnel({
    String? organisationId,
    required String from,
    required String to,
  }) async {
    final path = organisationId == null
        ? '/v1/me/reports/lead-funnel'
        : '/v1/agent/organisations/${Uri.encodeComponent(organisationId)}'
              '/reports/lead-funnel';
    final query =
        '?from=${Uri.encodeQueryComponent(from)}'
        '&to=${Uri.encodeQueryComponent(to)}';
    return LeadFunnelReport.fromJson((await _api.get('$path$query')).body);
  }
}

/// The 30-day reports behind the dashboard, read once for every tab. Either
/// is null when the person may not read it or it failed: its part is left
/// out and nothing else waits for it.
class PortalReports {
  const PortalReports({this.views, this.funnel, this.scope = 'Last 30 days'});

  final AnalyticsReport? views;
  final LeadFunnelReport? funnel;

  /// Whose figures these are: "Acme Realty, last 30 days".
  final String scope;

  bool get isEmpty => views == null && funnel == null;
}
