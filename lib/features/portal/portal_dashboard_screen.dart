import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/market_time.dart';
import '../../core/viewer_time.dart';
import '../../core/widgets/async_view.dart';
import '../analytics/analytics_repository.dart';
import 'portal_charts.dart';
import 'portal_data.dart';
import 'portal_nav.dart';

/// The professional portal's home (the website's portal dashboard): a
/// welcome band, then tabs so it is read one part at a time. The dashboard
/// and the two 30-day reports are read once for every tab; a report the
/// person may not read, or that fails, leaves its part out.
class PortalDashboardScreen extends StatefulWidget {
  const PortalDashboardScreen({super.key, this.today});

  /// The day the 30-day window ends; today (UTC) when null.
  final DateTime? today;

  @override
  State<PortalDashboardScreen> createState() => _PortalDashboardScreenState();
}

enum PortalTab {
  overview('Overview', Icons.dashboard_outlined),
  performance('Performance', Icons.bar_chart),
  activity('Activity', Icons.inbox_outlined),
  workspace('Workspace', Icons.business_center_outlined);

  const PortalTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _PortalDashboardScreenState extends State<PortalDashboardScreen> {
  Future<PortalDashboard>? _dashboard;
  Future<PortalReports>? _reports;
  PortalTab _tab = PortalTab.overview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dashboard == null) _load();
  }

  void _load() {
    final services = AppScope.of(context);
    final dashboard = services.portal.dashboard();
    setState(() {
      _dashboard = dashboard;
      _reports = dashboard.then(
        _readReports,
        onError: (_) => const PortalReports(),
      );
    });
  }

  Future<PortalReports> _readReports(PortalDashboard d) async {
    final services = AppScope.of(context);
    final organisation = d.work.organisations.firstOrNull;
    final today = (widget.today ?? DateTime.now()).toUtc();
    final day = DateFormat('yyyy-MM-dd');
    final from = day.format(today.subtract(const Duration(days: 29)));
    final to = day.format(today);

    final wantsFunnel =
        d.receivesRequests && (organisation != null || d.work.directOwner);
    final wantsViews = organisation != null && d.work.managesListings;

    Future<T?> quietly<T>(Future<T> Function() read) async {
      try {
        return await read();
      } on Object {
        return null;
      }
    }

    final results = await Future.wait<Object?>([
      if (wantsViews)
        quietly(
          () => services.analyticsReports.organisation(organisation.id, '30d'),
        )
      else
        Future.value(),
      if (wantsFunnel)
        quietly(
          () => services.portal.leadFunnel(
            organisationId: organisation?.id,
            from: from,
            to: to,
          ),
        )
      else
        Future.value(),
    ]);
    return PortalReports(
      views: results[0] as AnalyticsReport?,
      funnel: results[1] as LeadFunnelReport?,
      scope: organisation == null
          ? 'Last 30 days'
          : '${organisation.name}, last 30 days',
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PortalDashboard>(
      future: _dashboard,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final groups = data == null
            ? const <PortalGroup>[]
            : portalGroups(data.work, AppScope.of(context).auth.user);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Dashboard'),
            // The menu is the button on the right; the left keeps "back".
            automaticallyImplyLeading: false,
            leading: Navigator.of(context).canPop() ? const BackButton() : null,
            actions: [
              if (data != null)
                Builder(
                  builder: (context) => IconButton(
                    key: const Key('portal-menu'),
                    tooltip: 'Portal pages',
                    icon: const Icon(Icons.menu),
                    onPressed: () => Scaffold.of(context).openDrawer(),
                  ),
                ),
            ],
          ),
          drawer: data == null ? null : PortalDrawer(groups: groups),
          body: switch (snapshot) {
            AsyncSnapshot(connectionState: != ConnectionState.done) => Center(
              child: Semantics(
                label: 'Loading your dashboard',
                child: const CircularProgressIndicator(),
              ),
            ),
            AsyncSnapshot(hasError: true) => MessageView(
              icon: Icons.cloud_off_outlined,
              title: 'We could not load your dashboard',
              body: 'Check your connection and try again.',
              actionLabel: 'Try again',
              onAction: _load,
            ),
            _ => RefreshIndicator(
              onRefresh: () async => _load(),
              child: ListView(
                key: const Key('portal-dashboard'),
                padding: const EdgeInsets.all(Space.x4),
                children: [
                  _WelcomeBand(data!),
                  const SizedBox(height: Space.x4),
                  _Tabs(
                    selected: _tab,
                    attention: data.needsAttention,
                    onSelect: (t) => setState(() => _tab = t),
                  ),
                  const SizedBox(height: Space.x4),
                  // Only the open tab is drawn.
                  FutureBuilder<PortalReports>(
                    future: _reports,
                    builder: (context, reports) => switch (_tab) {
                      PortalTab.overview => _Overview(data, reports),
                      PortalTab.performance => _Performance(data, reports),
                      PortalTab.activity => _Activity(data),
                      PortalTab.workspace => _Workspace(data, groups),
                    },
                  ),
                ],
              ),
            ),
          },
        );
      },
    );
  }
}

// ---- Welcome band --------------------------------------------------------------------

const _intro = {
  'PROFESSIONAL':
      'What came in, what needs an answer and how your listings are doing.',
  'DIRECT_OWNER': 'Requests and appointments for the property you advertise, and how your listings are doing.',
  'PROFESSIONAL_PENDING': 'We check every professional, business and owner before their role is active. Here is where your application stands.',
};

class _WelcomeBand extends StatelessWidget {
  const _WelcomeBand(this.data);

  final PortalDashboard data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final user = AppScope.of(context).auth.user;
    final full = user?.name ?? data.name;
    final first = full.split(' ').first.isEmpty ? full : full.split(' ').first;
    final live = data.liveListings;

    Widget fact(int value, String label, Key key) => Semantics(
      key: key,
      container: true,
      label: '${formatCount(value)} $label',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              c.onBrand.withValues(alpha: 0.22),
              c.onBrand.withValues(alpha: 0.08),
            ],
          ),
          border: Border.all(color: c.onBrand.withValues(alpha: 0.18)),
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.x4,
            vertical: Space.x3,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatCount(value),
                style: text.headlineSmall?.copyWith(
                  color: c.onBrand,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                label,
                style: text.bodySmall?.copyWith(
                  color: c.onBrand.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Widget disc(double size, Color color) => IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.3, -0.4),
            colors: [color.withValues(alpha: 0.75), color.withValues(alpha: 0)],
          ),
        ),
      ),
    );

    return Container(
      key: const Key('portal-welcome'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.brandDeep, ChartHues.indigo, ChartHues.violet],
          stops: const [0, 0.65, 1],
        ),
        borderRadius: BorderRadius.circular(Radii.xl),
        boxShadow: raised(context, tint: ChartHues.indigo, lift: 1.4),
      ),
      child: Stack(
        children: [
          // Soft glowing spheres behind the words: decoration only.
          Positioned(right: -50, top: -60, child: disc(200, c.brandAccent)),
          Positioned(right: 60, bottom: -80, child: disc(160, ChartHues.coral)),
          Padding(
            padding: const EdgeInsets.all(Space.x5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Professional portal',
                  style: text.labelLarge?.copyWith(
                    color: c.brandAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: Space.x1),
                Semantics(
                  header: true,
                  child: Text(
                    'Hello, $first',
                    style: text.headlineMedium?.copyWith(color: c.onBrand),
                  ),
                ),
                if (_intro[data.kind] case final intro?) ...[
                  const SizedBox(height: Space.x2),
                  Text(
                    intro,
                    style: text.bodyMedium?.copyWith(
                      color: c.onBrand.withValues(alpha: 0.85),
                    ),
                  ),
                ],
                if (data.roles.isNotEmpty) ...[
                  const SizedBox(height: Space.x3),
                  Semantics(
                    label: 'Your roles',
                    child: Wrap(
                      spacing: Space.x2,
                      runSpacing: Space.x2,
                      children: [
                        for (final r in data.roles)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: r.status == 'ACTIVE'
                                  ? c.success.withValues(alpha: 0.25)
                                  : c.onBrand.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(Radii.full),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.x3,
                                vertical: Space.x1,
                              ),
                              child: Text(
                                r.label +
                                    switch (r.status) {
                                      'PENDING_VERIFICATION' =>
                                        ' (being checked)',
                                      'REJECTED' => ' (not approved)',
                                      _ => '',
                                    },
                                style: text.labelMedium?.copyWith(
                                  color: c.onBrand,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: Space.x4),
                Wrap(
                  spacing: Space.x3,
                  runSpacing: Space.x3,
                  children: [
                    fact(
                      data.needsAttention,
                      data.needsAttention == 1
                          ? 'needs your attention'
                          : 'need your attention',
                      const Key('fact-attention'),
                    ),
                    if (live != null)
                      fact(
                        live,
                        live == 1 ? 'listing live' : 'listings live',
                        const Key('fact-live'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Tabs ------------------------------------------------------------------------------

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.selected,
    required this.attention,
    required this.onSelect,
  });

  final PortalTab selected;
  final int attention;
  final ValueChanged<PortalTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Room for the shadows to show.
      padding: const EdgeInsets.symmetric(vertical: Space.x2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          boxShadow: raised(context, lift: 0.6),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.x1),
          child: Row(
            children: [
              for (final tab in PortalTab.values)
                Semantics(
                  key: Key('portal-tab-${tab.name}'),
                  selected: tab == selected,
                  inMutuallyExclusiveGroup: true,
                  button: true,
                  label: tab == PortalTab.activity && attention > 0
                      ? '${tab.label}, $attention need your attention'
                      : tab.label,
                  excludeSemantics: true,
                  onTap: () => onSelect(tab),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      gradient: tab == selected
                          ? const LinearGradient(
                              colors: [ChartHues.indigo, ChartHues.violet],
                            )
                          : null,
                      borderRadius: BorderRadius.circular(Radii.lg),
                      boxShadow: tab == selected
                          ? [
                              BoxShadow(
                                color: ChartHues.indigo.withValues(alpha: 0.4),
                                blurRadius: 12,
                                offset: const Offset(0, 5),
                              ),
                            ]
                          : null,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      borderRadius: BorderRadius.circular(Radii.lg),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Radii.lg),
                        onTap: () => onSelect(tab),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.x4,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  tab.icon,
                                  size: 18,
                                  color: tab == selected
                                      ? c.onPrimary
                                      : c.muted,
                                ),
                                const SizedBox(width: Space.x2),
                                Text(
                                  tab.label,
                                  style: text.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: tab == selected
                                        ? c.onPrimary
                                        : c.muted,
                                  ),
                                ),
                                if (tab == PortalTab.activity &&
                                    attention > 0) ...[
                                  const SizedBox(width: Space.x2),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: tab == selected
                                          ? c.onPrimary.withValues(alpha: 0.2)
                                          : c.primarySoft,
                                      borderRadius: BorderRadius.circular(
                                        Radii.full,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: Space.x2,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        formatCount(attention),
                                        style: text.labelSmall?.copyWith(
                                          color: tab == selected
                                              ? c.onPrimary
                                              : c.primaryInk,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Where a counter or an action leads ---------------------------------------------------

/// Opens the app's page for a dashboard target; false when the app has none
/// (shown as plain text then, never as a link that leads nowhere).
bool Function(BuildContext)? _opener(String? target, PortalDashboard data) {
  final teams = data.work.teamsToManage;
  final push = switch (target) {
    'requests' || 'business_enquiries' => Routes.inbox,
    'appointments' => Routes.receivedAppointments,
    'listings' when data.work.managesListings => Routes.myListings,
    'leases' when data.work.createsLeases => Routes.leases,
    'agreements' || 'signing_requests' => Routes.documentsToSign,
    'team' when teams.length == 1 => Routes.team(teams.single.id),
    _ => null,
  };
  if (push != null) {
    return (context) {
      context.push(push);
      return true;
    };
  }
  // The public app's own tabs.
  final go = switch (target) {
    'my_requests' || 'my_appointments' => Routes.activity,
    'search' => Routes.search(),
    _ => null,
  };
  if (go != null) {
    return (context) {
      context.go(go);
      return true;
    };
  }
  return null;
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: text.titleLarge)),
          if (subtitle != null)
            Text(
              subtitle!,
              style: text.bodyMedium?.copyWith(color: context.colors.muted),
            ),
        ],
      ),
    );
  }
}

const _gap = SizedBox(height: Space.x6);

Widget _loading(String label) => Padding(
  padding: const EdgeInsets.all(Space.x6),
  child: Center(
    child: Semantics(label: label, child: const CircularProgressIndicator()),
  ),
);

// ---- Overview ----------------------------------------------------------------------------

class _Overview extends StatelessWidget {
  const _Overview(this.data, this.reports);

  final PortalDashboard data;
  final AsyncSnapshot<PortalReports> reports;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('What needs your attention'),
        if (data.nextActions.isEmpty)
          Text(
            'Nothing needs your attention right now.',
            style: text.bodyLarge?.copyWith(color: c.muted),
          )
        else
          for (final action in data.nextActions)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x3),
              child: _ActionCard(action, _opener(action.target, data)),
            ),
        _gap,
        _Figures(data, reports),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard(this.action, this.open);

  final PortalAction action;
  final bool Function(BuildContext)? open;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Semantics(
      key: Key('action-${action.code}'),
      container: true,
      button: open != null,
      label: [
        if (action.count != null) formatCount(action.count!),
        action.text,
      ].join(' '),
      excludeSemantics: true,
      child: DepthCard(
        tint: open == null ? null : ChartHues.coral,
        radius: Radii.lg,
        onTap: open == null ? null : () => open!(context),
        child: Row(
          children: [
            if (action.count != null) ...[
              // The number on a raised, glowing badge.
              Container(
                constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: Space.x2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [ChartHues.coral, ChartHues.amber],
                  ),
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: [
                    BoxShadow(
                      color: ChartHues.coral.withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Text(
                  formatCount(action.count!),
                  style: text.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: Space.x4),
            ] else ...[
              const HueChip(Icons.lightbulb_outline, ChartHues.slate),
              const SizedBox(width: Space.x4),
            ],
            Expanded(child: Text(action.text, style: text.titleSmall)),
            if (open != null) Icon(Icons.arrow_forward, color: c.primaryInk),
          ],
        ),
      ),
    );
  }
}

void _openStatistics(BuildContext context, PortalDashboard data) =>
    context.push(Routes.statistics, extra: data.work.statisticsOrganisations);

class _Figures extends StatelessWidget {
  const _Figures(this.data, this.snapshot);

  final PortalDashboard data;
  final AsyncSnapshot<PortalReports> snapshot;

  @override
  Widget build(BuildContext context) {
    if (snapshot.connectionState != ConnectionState.done) {
      return _loading('Loading your figures');
    }
    final reports = snapshot.data ?? const PortalReports();
    final views = reports.views;
    final funnel = reports.funnel;
    if (views == null && funnel == null) {
      return const TabEmpty(
        title: 'No figures yet',
        body: 'Your listing views and requests for the last 30 days appear here once there are some.',
      );
    }
    final statistics = data.work.statisticsOrganisations.isEmpty
        ? null
        : () => _openStatistics(context, data);
    void inbox() => context.push(Routes.inbox);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading('Your figures', subtitle: reports.scope),
        FigureGrid(
          children: [
            if (views != null) ...[
              FigureCard(
                key: const Key('kpi-views'),
                hue: ChartHues.indigo,
                icon: Icons.visibility_outlined,
                label: 'Listing views',
                value: formatCount(views.total('views')),
                note: '${formatCount(views.total('unique_views'))} unique',
                onTap: statistics,
              ),
              FigureCard(
                key: const Key('kpi-enquiries'),
                hue: ChartHues.teal,
                icon: Icons.chat_bubble_outline,
                label: 'Enquiries from listings',
                value: formatCount(views.total('enquiries')),
                note: switch (formatShare(views.conversion)) {
                  final s? => '$s of views',
                  null => 'No views yet',
                },
                onTap: statistics,
              ),
            ],
            if (funnel != null) ...[
              FigureCard(
                key: const Key('kpi-received'),
                hue: ChartHues.sky,
                icon: Icons.inbox_outlined,
                label: 'Requests received',
                value: formatCount(funnel.received),
                note: funnel.neverResponded > 0
                    ? '${formatCount(funnel.neverResponded)} not answered yet'
                    : 'All answered',
                onTap: inbox,
              ),
              FigureCard(
                key: const Key('kpi-converted'),
                hue: ChartHues.violet,
                icon: Icons.trending_up,
                label: 'Converted to a deal',
                value: formatCount(funnel.converted),
                note: switch (formatShare(funnel.conversion)) {
                  final s? => '$s of requests',
                  null => 'No requests yet',
                },
              ),
              FigureCard(
                key: const Key('kpi-first-response'),
                hue: ChartHues.amber,
                icon: Icons.schedule,
                label: 'Typical first response',
                value: formatDuration(funnel.medianMinutes),
                note: 'Half were answered faster',
              ),
              FigureCard(
                key: const Key('kpi-within-day'),
                hue: ChartHues.teal,
                icon: Icons.percent,
                label: 'Answered within a day',
                value: formatShare(funnel.within24hRate),
                note: 'Of the requests received',
              ),
            ],
            if (views != null) ...[
              FigureCard(
                key: const Key('kpi-saves'),
                hue: ChartHues.coral,
                icon: Icons.favorite_border,
                label: 'Saved by seekers',
                value: formatCount(views.total('saves')),
                note: 'Added to a shortlist',
                onTap: statistics,
              ),
              FigureCard(
                key: const Key('kpi-viewings'),
                hue: ChartHues.sky,
                icon: Icons.event_available_outlined,
                label: 'Viewings confirmed',
                value: formatCount(views.total('appointments_confirmed')),
                note:
                    '${formatCount(views.total('viewing_requests'))} requested',
                onTap: () => context.push(Routes.receivedAppointments),
              ),
            ],
          ],
        ),
        if (views != null && views.daily.isNotEmpty) ...[
          const SizedBox(height: Space.x4),
          DailyColumns(
            key: const Key('chart-views'),
            title: 'Listing views per day',
            days: _perDay(views, (d) => d.views),
            one: 'listing view',
            many: 'listing views',
            linkLabel: 'Listing analytics',
            onLink: statistics,
            icon: Icons.visibility_outlined,
          ),
        ],
        if (funnel != null || views != null) ...[
          const SizedBox(height: Space.x4),
          ChartPanel(
            key: const Key('chart-gauges'),
            title: 'At a glance',
            intro: 'The shares that matter most, for the last 30 days.',
            icon: Icons.speed,
            hue: ChartHues.teal,
            child: GaugeRow(
              children: [
                if (funnel != null) ...[
                  RingGauge(
                    fraction: funnel.within24hRate,
                    label: 'Answered within a day',
                    hue: ChartHues.teal,
                  ),
                  RingGauge(
                    fraction: funnel.conversion,
                    label: 'Requests converted',
                    hue: ChartHues.violet,
                  ),
                ],
                if (views != null)
                  RingGauge(
                    fraction: views.conversion,
                    label: 'Views that enquired',
                    hue: ChartHues.amber,
                  ),
              ],
            ),
          ),
        ],
        if (funnel != null && funnel.received > 0) ...[
          const SizedBox(height: Space.x4),
          ChartPanel(
            key: const Key('chart-funnel'),
            title: 'From request to deal',
            intro: 'How many requests reached each step.',
            linkLabel: 'Request inbox',
            onLink: inbox,
            icon: Icons.filter_alt_outlined,
            hue: ChartHues.violet,
            child: FunnelChart(
              steps: [
                for (final s in funnel.steps)
                  (
                    key: s.step,
                    label: s.label,
                    value: s.reached,
                    note: s.step == 'RECEIVED'
                        ? null
                        : formatShare(s.fromReceived),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

List<DayValue> _perDay(AnalyticsReport r, int Function(AnalyticsDay) value) =>
    fillDays(
      [for (final d in r.daily) (date: d.date, value: value(d))],
      r.from,
      r.to,
    );

// ---- Performance -------------------------------------------------------------------------

const _sourceLabels = {
  'direct': 'Direct',
  'search_engine': 'Search engines',
  'social': 'Social media',
  'internal': 'Within RightProperty365',
  'email': 'Email',
  'other': 'Other',
  'unknown': 'Unknown',
};
const _deviceLabels = {
  'mobile': 'Phones',
  'tablet': 'Tablets',
  'desktop': 'Computers',
  'unknown': 'Unknown',
};

/// A breakdown as bars, largest first, each with its share of the total.
List<BarItem> _shares(
  List<({String key, int count})> rows,
  Map<String, String> labels,
) {
  final total = rows.fold<int>(0, (s, r) => s + r.count);
  final shown = [
    for (final r in rows)
      if (r.count > 0) r,
  ]..sort((a, b) => b.count.compareTo(a.count));
  return [
    for (final r in shown)
      (
        key: r.key,
        label: labels[r.key] ?? r.key,
        value: r.count,
        note: formatShare(r.count / total),
      ),
  ];
}

List<FunnelRow> _ranked(List<FunnelRow> rows, int most) => ([
  for (final r in rows)
    if (r.received > 0 && r.label.isNotEmpty) r,
]..sort((a, b) => b.received.compareTo(a.received))).take(most).toList();

String _agentNote(FunnelRow r) => [
  '${formatCount(r.converted)} converted'
      '${switch (formatShare(r.conversionRate)) {
        final s? => ' ($s)',
        null => '',
      }}',
  if (formatDuration(r.medianFirstResponseMinutes) case final d?)
    'answers in $d',
].join(', ');

class _Performance extends StatelessWidget {
  const _Performance(this.data, this.snapshot);

  final PortalDashboard data;
  final AsyncSnapshot<PortalReports> snapshot;

  @override
  Widget build(BuildContext context) {
    if (snapshot.connectionState != ConnectionState.done) {
      return _loading('Loading your charts');
    }
    final reports = snapshot.data ?? const PortalReports();
    final views = reports.views;
    final funnel = reports.funnel;
    final statistics = data.work.statisticsOrganisations.isEmpty
        ? null
        : () => _openStatistics(context, data);
    void inbox() => context.push(Routes.inbox);

    BarItem converted(FunnelRow r) => (
      key: r.key,
      label: r.label,
      value: r.received,
      note: '${formatCount(r.converted)} converted',
    );

    final buckets = <BarItem>[];
    if (funnel != null && funnel.received > 0) {
      String? share(int n) => formatShare(n / funnel.received);
      final withinHour = funnel.within1h;
      final withinDay = (funnel.within24h - funnel.within1h).clamp(0, 1 << 30);
      final later = (funnel.responded - funnel.within24h).clamp(0, 1 << 30);
      buckets.addAll([
        (
          key: '1h',
          label: 'Within an hour',
          value: withinHour,
          note: share(withinHour),
        ),
        (
          key: '24h',
          label: 'Within a day',
          value: withinDay,
          note: share(withinDay),
        ),
        (key: 'later', label: 'After a day', value: later, note: share(later)),
        (
          key: 'never',
          label: 'Not answered yet',
          value: funnel.neverResponded,
          note: share(funnel.neverResponded),
        ),
      ]);
    }
    final agents = funnel == null
        ? const <BarItem>[]
        : [
            for (final r in _ranked(funnel.byAgent, 8))
              (
                key: r.key,
                label: r.label,
                value: r.received,
                note: _agentNote(r),
              ),
          ];
    final types = funnel == null
        ? const <BarItem>[]
        : [for (final r in _ranked(funnel.byRequestType, 20)) converted(r)];
    final listings = funnel == null
        ? const <BarItem>[]
        : [for (final r in _ranked(funnel.byListing, 6)) converted(r)];
    final campaigns = funnel == null
        ? const <BarItem>[]
        : [for (final r in _ranked(funnel.byCampaign, 6)) converted(r)];
    final top = views == null
        ? const <BarItem>[]
        : [
            for (final (i, t)
                in views.topListings.where((t) => t.views > 0).take(6).indexed)
              (
                key: 'top-$i',
                label: t.title.isNotEmpty
                    ? t.title
                    : t.reference.isNotEmpty
                    ? t.reference
                    : 'Untitled listing',
                value: t.views,
                note:
                    '${formatCount(t.enquiries)} ${t.enquiries == 1 ? 'enquiry' : 'enquiries'}',
              ),
          ];
    final sources = views == null
        ? const <BarItem>[]
        : _shares(views.sources, _sourceLabels);
    final devices = views == null
        ? const <BarItem>[]
        : _shares(views.devices, _deviceLabels);
    final enquiries = views != null && views.total('enquiries') > 0;

    Widget panel(
      String key,
      String title,
      String intro,
      List<BarItem> items, {
      String? link,
      VoidCallback? onLink,
      required IconData icon,
      required Color hue,
      String? donut,
      List<Color>? hues,
      bool oneHue = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x4),
      child: ChartPanel(
        key: Key('chart-$key'),
        title: title,
        intro: intro,
        linkLabel: link,
        onLink: onLink,
        icon: icon,
        hue: hue,
        child: donut != null
            ? DonutChart(items: items, centreLabel: donut, hues: hues)
            : RankedBars(items: items, hue: oneHue ? hue : null),
      ),
    );

    final children = [
      if (enquiries)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: DailyColumns(
            key: const Key('chart-enquiries'),
            title: 'Enquiries per day',
            days: _perDay(views, (d) => d.enquiries),
            one: 'enquiry',
            many: 'enquiries',
            linkLabel: 'Listing analytics',
            onLink: statistics,
            style: DayStyle.area,
            hue: ChartHues.teal,
            icon: Icons.chat_bubble_outline,
          ),
        ),
      if (buckets.any((b) => b.value > 0))
        panel(
          'response',
          'How fast requests were answered',
          'Of the requests received. A request not answered within a day is at risk.',
          buckets,
          link: 'Request inbox',
          onLink: inbox,
          icon: Icons.timer_outlined,
          hue: ChartHues.sky,
          donut: 'requests',
          // Quick to slow: green, blue, amber, then red for none yet.
          hues: const [
            ChartHues.teal,
            ChartHues.sky,
            ChartHues.amber,
            ChartHues.coral,
          ],
        ),
      if (top.isNotEmpty)
        panel(
          'top-listings',
          'Most viewed listings',
          'Views in the last 30 days, with the enquiries each brought.',
          top,
          link: 'Listing analytics',
          onLink: statistics,
          icon: Icons.local_fire_department_outlined,
          hue: ChartHues.coral,
        ),
      if (listings.isNotEmpty)
        panel(
          'listings',
          'Listings that bring requests',
          'Requests received per listing, and how many became a deal.',
          listings,
          icon: Icons.home_work_outlined,
          hue: ChartHues.indigo,
        ),
      // One person is not a comparison: the team panel is for two or more.
      if (agents.length > 1)
        panel(
          'team',
          'Your team',
          'Requests each person handled, their conversions and typical first response.',
          agents,
          icon: Icons.groups_outlined,
          hue: ChartHues.violet,
        ),
      if (types.isNotEmpty)
        panel(
          'types',
          'What people ask for',
          'Requests received by kind.',
          types,
          icon: Icons.category_outlined,
          hue: ChartHues.amber,
          // A donut needs two parts or more; up to six stay readable.
          donut: types.length > 1 && types.length <= 6 ? 'requests' : null,
        ),
      if (campaigns.isNotEmpty)
        panel(
          'campaigns',
          'Campaigns',
          'Requests that arrived from a tagged link.',
          campaigns,
          icon: Icons.campaign_outlined,
          hue: ChartHues.coral,
          oneHue: true,
        ),
      if (sources.isNotEmpty)
        panel(
          'sources',
          'Where views came from',
          'Listing views by how the visitor arrived.',
          sources,
          link: 'Listing analytics',
          onLink: statistics,
          icon: Icons.travel_explore,
          hue: ChartHues.sky,
          donut: 'views',
        ),
      if (devices.isNotEmpty)
        panel(
          'devices',
          'Phones and computers',
          'Listing views by the kind of device.',
          devices,
          link: 'Listing analytics',
          onLink: statistics,
          icon: Icons.devices_outlined,
          hue: ChartHues.violet,
          donut: 'views',
          hues: const [ChartHues.violet, ChartHues.teal, ChartHues.amber],
        ),
    ];
    if (children.isEmpty) {
      return const TabEmpty(
        title: 'Nothing to chart yet',
        body: 'Charts of your enquiries, listings, team and traffic appear here once the last 30 days have some activity.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading('Performance', subtitle: reports.scope),
        ...children,
      ],
    );
  }
}

// ---- Activity ---------------------------------------------------------------------------

const _groupTitles = {
  'requests': 'Property requests',
  'requests_by_stage': 'Requests by stage',
  'business_enquiries': 'Business enquiries',
  'appointments': 'Appointments received',
  'listings': 'Your listings',
  'leases': 'Leases and documents for signature',
  'my_activity': 'Your own requests and viewings',
};

/// Counters that ask for something to be done, shown in the brand colour
/// when above nought.
const _actionKeys = {
  'requests.new',
  'business_enquiries.new',
  'appointments.requested',
  'appointments.reschedule_requested',
  'short_stays.calendar_stale',
  'listings.status.CHANGES_REQUESTED',
  'my_appointments.needs_reply',
  'agreements.waiting_for_you',
};

class _Activity extends StatelessWidget {
  const _Activity(this.data);

  final PortalDashboard data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final groups = [
      for (final g in _groupTitles.keys)
        (
          g,
          [
            for (final counter in data.counters)
              if (counter.group == g) counter,
          ],
        ),
    ].where((g) => g.$2.isNotEmpty);

    Widget row({
      required Key key,
      required String title,
      required String subtitle,
      String? badge,
      required VoidCallback onTap,
    }) => ListTile(
      key: key,
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: badge == null
          ? const Icon(Icons.chevron_right)
          : Text(badge, style: text.labelMedium?.copyWith(color: c.primaryInk)),
      onTap: onTap,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (group, counters) in groups) ...[
          _Heading(_groupTitles[group]!),
          FigureGrid(
            children: [
              for (final (i, counter) in counters.indexed)
                _CounterTile(
                  counter,
                  hue: ChartHues.at(i + group.length),
                  open: _opener(counter.target, data),
                  emphasis:
                      _actionKeys.contains(counter.key) && counter.value > 0,
                ),
            ],
          ),
          _gap,
        ],
        if (data.receivesRequests) ...[
          const _Heading('Latest requests'),
          if (data.receivedRequests.isEmpty)
            Text(
              'When a customer asks about one of your listings, it appears here.',
              style: text.bodyMedium?.copyWith(color: c.muted),
            ),
          for (final r in data.receivedRequests)
            row(
              key: Key('recent-request-${r.id}'),
              title: r.contactName,
              subtitle: [
                'About ${r.listingTitle ?? 'a listing'}',
                if (r.createdAt != null) ViewerTime.stamp(r.createdAt!),
              ].join(' · '),
              badge: r.stageLabel,
              onTap: () => context.push(Routes.lead(r.id)),
            ),
          TextButton(
            onPressed: () => context.push(Routes.inbox),
            child: const Text('See all requests'),
          ),
          _gap,
        ],
        if (data.ownRequests.isNotEmpty) ...[
          const _Heading('Your own requests'),
          for (final r in data.ownRequests)
            row(
              key: Key('own-request-${r.id}'),
              title: r.listingTitle ?? r.reference,
              subtitle: [
                r.reference,
                if (r.createdAt != null) ViewerTime.stamp(r.createdAt!),
              ].where((s) => s.isNotEmpty).join(' · '),
              badge: r.statusLabel,
              onTap: () => context.push(Routes.myRequest(r.id)),
            ),
          _gap,
        ],
        if (data.appointments.isNotEmpty) ...[
          const _Heading('Next appointments'),
          for (final a in data.appointments)
            row(
              key: Key('appointment-${a.id}'),
              title: a.listingTitle ?? a.reference,
              subtitle: MarketTime.format(a.start, a.timezone),
              badge: a.statusLabel,
              onTap: () => context.push(
                a.received
                    ? Routes.receivedAppointment(a.id)
                    : Routes.myAppointment(a.id),
              ),
            ),
          _gap,
        ],
        if (groups.isEmpty &&
            !data.receivesRequests &&
            data.ownRequests.isEmpty &&
            data.appointments.isEmpty)
          const TabEmpty(
            title: 'No activity yet',
            body:
                'Requests, viewings and documents appear here as they come in.',
          ),
      ],
    );
  }
}

class _CounterTile extends StatelessWidget {
  const _CounterTile(
    this.counter, {
    this.open,
    this.emphasis = false,
    this.hue = ChartHues.indigo,
  });

  final PortalCounter counter;
  final bool Function(BuildContext)? open;
  final bool emphasis;
  final Color hue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final tone = emphasis ? ChartHues.coral : hue;
    return Semantics(
      key: Key('counter-${counter.key}'),
      container: true,
      button: open != null,
      label: '${counter.label}: ${formatCount(counter.value)}',
      excludeSemantics: true,
      child: DepthCard(
        tint: tone,
        radius: Radii.lg,
        padding: const EdgeInsets.all(Space.x3),
        onTap: open == null ? null : () => open!(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              // A stripe in the counter's hue down the left side.
              Container(
                width: 5,
                height: 44,
                decoration: BoxDecoration(
                  gradient: ChartHues.gradient(tone, vertical: true),
                  borderRadius: BorderRadius.circular(Radii.full),
                ),
              ),
              const SizedBox(width: Space.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatCount(counter.value),
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: emphasis ? ChartHues.dark(tone) : c.ink,
                      ),
                    ),
                    Text(counter.label, style: text.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Workspace ---------------------------------------------------------------------------

class _Workspace extends StatelessWidget {
  const _Workspace(this.data, this.groups);

  final PortalDashboard data;
  final List<PortalGroup> groups;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.onboarding.isNotEmpty) ...[
          const _Heading('Your applications'),
          for (final o in data.onboarding)
            ListTile(
              key: Key('onboarding-${o.roleLabel}'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.verified_user_outlined),
              title: Text(o.roleLabel),
              subtitle: Text(o.statusLabel),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.verification),
            ),
          _gap,
        ],
        if (data.work.organisations.isNotEmpty) ...[
          const _Heading('Your organisations'),
          for (final o in data.work.organisations)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.apartment_outlined),
              title: Text(o.name),
              subtitle: Text(o.roleLabel),
              trailing: o.canManageTeam
                  ? const Icon(Icons.chevron_right)
                  : null,
              onTap: o.canManageTeam
                  ? () => context.push(Routes.team(o.id))
                  : null,
            ),
          _gap,
        ],
        const _Heading('Your workspace'),
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x1),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Icon(group.icon, size: 18, color: c.subtle),
                  const SizedBox(width: Space.x2),
                  Flexible(
                    child: Text(
                      group.label,
                      style: text.titleSmall?.copyWith(color: c.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final page in group.pages)
            ListTile(
              key: Key('workspace-${page.id}'),
              contentPadding: EdgeInsets.zero,
              leading: HueChip(
                page.icon,
                ChartHues.at(groups.indexOf(group)),
                size: 16,
              ),
              title: Text(page.label),
              subtitle: page.external
                  ? const Text('Opens in your browser')
                  : null,
              trailing: Icon(
                page.external ? Icons.open_in_new : Icons.chevron_right,
              ),
              onTap: () => page.open(context),
            ),
        ],
      ],
    );
  }
}
