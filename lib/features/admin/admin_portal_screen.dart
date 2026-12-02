import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/config.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../analytics/analytics_repository.dart';
import '../auth/data/auth_models.dart';
import '../portal/portal_charts.dart';
import 'admin_data.dart';
import 'admin_links.dart';
import 'admin_nav.dart';
import 'kit/admin_widgets.dart' show pushAdmin;

/// Opens an administrator page: the app's own when it has one, else the
/// website's, where the administrator signs in as usual.
void openAdminPage(BuildContext context, AdminPage page) {
  final screen = nativeAdminPages[page.id];
  if (screen != null) {
    pushAdmin(context, screen());
    return;
  }
  AppScope.of(context)
      .openLink(Uri.parse('${AppConfig.webBaseUrl}${page.webPath}'));
}

/// Marks a page the app does not have yet: it opens on the website.
Widget? _websiteMark(AdminPage page, {Color? color}) =>
    nativeAdminPages.containsKey(page.id)
    ? null
    : Icon(
        Icons.open_in_new,
        size: 18,
        color: color,
        semanticLabel: 'Opens on the website',
      );

enum AdminTab {
  overview('Overview', Icons.dashboard_outlined),
  insights('Insights', Icons.insights_outlined),
  queues('Queues', Icons.pending_actions_outlined),
  tools('Tools', Icons.handyman_outlined);

  const AdminTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// The administrator portal's reports, read once for every tab. Each is
/// null when the administrator's roles may not read it or it failed: its
/// part is left out and nothing else waits for it.
typedef AdminReports = ({AdminAnalytics? views, ReportSummary? summary});

/// The administrator portal's home: a welcome band, then tabs.
class AdminPortalScreen extends StatefulWidget {
  const AdminPortalScreen({super.key, this.today});

  /// The last day of the 30-day window; today (UTC) when null.
  final DateTime? today;

  @override
  State<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends State<AdminPortalScreen> {
  Future<AdminOverview>? _overview;
  Future<AdminReports>? _reports;
  AdminTab _tab = AdminTab.overview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_overview == null) _load();
  }

  void _load() {
    final services = AppScope.of(context);
    final user = services.auth.user;
    final repo = services.adminPortal;
    Future<T?> quietly<T>(bool may, Future<T> Function() read) async {
      if (!may) return null;
      try {
        return await read();
      } on Object {
        return null;
      }
    }

    final today = (widget.today ?? DateTime.now()).toUtc();
    final day = DateFormat('yyyy-MM-dd');
    setState(() {
      _overview = repo.overview();
      _reports = () async {
        final results = await Future.wait<Object?>([
          quietly(hasAnyRole(user, AdminRoles.analytics), repo.analytics),
          quietly(
            hasAnyRole(user, AdminRoles.report),
            () => repo.reportSummary(
              from: day.format(today.subtract(const Duration(days: 29))),
              to: day.format(today),
            ),
          ),
        ]);
        return (
          views: results[0] as AdminAnalytics?,
          summary: results[1] as ReportSummary?,
        );
      }();
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;
    final groups = adminGroupsFor(user);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Administrator portal'),
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop() ? const BackButton() : null,
        actions: [
          Builder(
            builder: (context) => IconButton(
              key: const Key('admin-menu'),
              tooltip: 'Administrator pages',
              icon: const Icon(Icons.menu),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
        ],
      ),
      drawer: AdminDrawer(groups: groups),
      body: FutureBuilder<AdminOverview>(
        future: _overview,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: Semantics(
                label: 'Loading the administrator portal',
                child: const CircularProgressIndicator(),
              ),
            );
          }
          if (snapshot.hasError) {
            return MessageView(
              icon: Icons.cloud_off_outlined,
              title: 'We could not load the administrator portal',
              body: 'Check your connection and try again.',
              actionLabel: 'Try again',
              onAction: _load,
            );
          }
          final overview = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async => _load(),
            child: ListView(
              key: const Key('admin-dashboard'),
              padding: const EdgeInsets.all(Space.x4),
              children: [
                _AdminBand(user: user, overview: overview),
                const SizedBox(height: Space.x3),
                _AdminTabs(
                  selected: _tab,
                  waiting: overview.waiting,
                  onSelect: (t) => setState(() => _tab = t),
                ),
                const SizedBox(height: Space.x3),
                FutureBuilder<AdminReports>(
                  future: _reports,
                  builder: (context, reports) => switch (_tab) {
                    AdminTab.overview => _Overview(overview, reports),
                    AdminTab.insights => _Insights(overview, reports),
                    AdminTab.queues => _Queues(overview),
                    AdminTab.tools => _Tools(user: user, groups: groups),
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---- Drawer ------------------------------------------------------------------------------

class AdminDrawer extends StatelessWidget {
  const AdminDrawer({super.key, required this.groups});

  final List<AdminGroup> groups;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Drawer(
      key: const Key('admin-drawer'),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: Space.x3),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.x4,
                Space.x2,
                Space.x4,
                Space.x3,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandLogo(height: 26),
                  const SizedBox(height: Space.x2),
                  Text(
                    'Administrator portal',
                    style: text.titleSmall?.copyWith(color: c.muted),
                  ),
                ],
              ),
            ),
            ListTile(
              key: const Key('admin-nav-dashboard'),
              selected: true,
              selectedTileColor: c.primarySoft,
              selectedColor: c.primaryInk,
              leading: const Icon(Icons.dashboard_outlined),
              title: const Text('Dashboard'),
              onTap: () => Scaffold.of(context).closeDrawer(),
            ),
            for (final group in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.x4,
                  Space.x4,
                  Space.x4,
                  Space.x1,
                ),
                child: Semantics(
                  header: true,
                  child: Row(
                    children: [
                      Icon(group.icon, size: 18, color: c.subtle),
                      const SizedBox(width: Space.x2),
                      Text(
                        group.label.toUpperCase(),
                        style: text.labelMedium?.copyWith(
                          color: c.subtle,
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              for (final page in group.pages)
                if (page.inMenu)
                  ListTile(
                    key: Key('admin-nav-${page.id}'),
                    leading: Icon(page.icon),
                    title: Text(page.label),
                    trailing: _websiteMark(page, color: c.subtle),
                    onTap: () {
                      Scaffold.of(context).closeDrawer();
                      openAdminPage(context, page);
                    },
                  ),
            ],
            const Divider(height: Space.x6),
            ListTile(
              key: const Key('admin-nav-security'),
              leading: const Icon(Icons.security),
              title: const Text('Sign-in security'),
              onTap: () {
                Scaffold.of(context).closeDrawer();
                context.push(Routes.adminSecurity);
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Welcome band and tabs ---------------------------------------------------------------------

class _AdminBand extends StatelessWidget {
  const _AdminBand({required this.user, required this.overview});

  final User? user;
  final AdminOverview overview;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final name = user?.name ?? '';
    final first = name.split(' ').first;

    Widget fact(int value, String label, Key key) => Semantics(
      key: key,
      container: true,
      label: '${formatCount(value)} $label',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.x4,
          vertical: Space.x3,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              c.onBrand.withValues(alpha: 0.22),
              c.onBrand.withValues(alpha: 0.08),
            ],
          ),
          border: Border.all(color: c.onBrand.withValues(alpha: 0.18)),
          borderRadius: BorderRadius.circular(Radii.lg),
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
    );

    return Container(
      key: const Key('admin-welcome'),
      padding: const EdgeInsets.all(Space.x5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.brandDeep, ChartHues.sky, ChartHues.teal],
          stops: const [0, 0.7, 1],
        ),
        borderRadius: BorderRadius.circular(Radii.xl),
        boxShadow: raised(context, tint: ChartHues.sky, lift: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Administrator portal',
            style: text.labelLarge?.copyWith(
              color: c.brandAccent,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: Space.x1),
          Semantics(
            header: true,
            child: Text(
              first.isEmpty ? 'Welcome' : 'Welcome, $first',
              style: text.headlineMedium?.copyWith(color: c.onBrand),
            ),
          ),
          if (user != null && user!.platformRoles.isNotEmpty) ...[
            const SizedBox(height: Space.x3),
            Wrap(
              spacing: Space.x2,
              runSpacing: Space.x2,
              children: [
                for (final role in user!.platformRoles)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.x3,
                      vertical: Space.x1,
                    ),
                    decoration: BoxDecoration(
                      color: c.onBrand.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(Radii.full),
                    ),
                    child: Text(
                      titleFromCode(role),
                      style: text.labelMedium?.copyWith(color: c.onBrand),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: Space.x4),
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x3,
            children: [
              fact(
                overview.waiting,
                overview.waiting == 1 ? 'item waiting' : 'items waiting',
                const Key('admin-fact-waiting'),
              ),
              if (overview.accounts case final a?)
                fact(
                  a.last7Days,
                  'new accounts in 7 days',
                  const Key('admin-fact-new'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AdminTabs extends StatelessWidget {
  const _AdminTabs({
    required this.selected,
    required this.waiting,
    required this.onSelect,
  });

  final AdminTab selected;
  final int waiting;
  final ValueChanged<AdminTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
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
              for (final tab in AdminTab.values)
                Semantics(
                  key: Key('admin-tab-${tab.name}'),
                  selected: tab == selected,
                  inMutuallyExclusiveGroup: true,
                  button: true,
                  label: tab == AdminTab.queues && waiting > 0
                      ? '${tab.label}, $waiting waiting'
                      : tab.label,
                  excludeSemantics: true,
                  onTap: () => onSelect(tab),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: tab == selected
                          ? const LinearGradient(
                              colors: [ChartHues.sky, ChartHues.teal],
                            )
                          : null,
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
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
                                      ? Colors.white
                                      : c.muted,
                                ),
                                const SizedBox(width: Space.x2),
                                Text(
                                  tab == AdminTab.queues && waiting > 0
                                      ? '${tab.label} ($waiting)'
                                      : tab.label,
                                  style: text.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: tab == selected
                                        ? Colors.white
                                        : c.muted,
                                  ),
                                ),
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

// ---- Shared bits -----------------------------------------------------------------------------

AdminPage? _page(String id) {
  for (final g in adminGroups) {
    for (final p in g.pages) {
      if (p.id == id) return p;
    }
  }
  return null;
}

VoidCallback? _link(BuildContext context, User? user, String id) {
  final page = _page(id);
  if (page == null || !hasAnyRole(user, page.roles)) return null;
  return () => openAdminPage(context, page);
}

Widget _heading(BuildContext context, String title, [String? subtitle]) {
  final text = Theme.of(context).textTheme;
  return Padding(
    padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: text.titleLarge)),
        if (subtitle != null)
          Text(
            subtitle,
            style: text.bodyMedium?.copyWith(color: context.colors.muted),
          ),
      ],
    ),
  );
}

Widget _loading(String label) => Padding(
  padding: const EdgeInsets.all(Space.x6),
  child: Center(
    child: Semantics(label: label, child: const CircularProgressIndicator()),
  ),
);

List<BarItem> _bars(List<LabelledCount> rows) => [
  for (final r in rows)
    if (r.count > 0) (key: r.key, label: r.label, value: r.count, note: null),
];

List<DayValue> _perDay(AnalyticsReport r, int Function(AnalyticsDay) value) =>
    fillDays(
      [for (final d in r.daily) (date: d.date, value: value(d))],
      r.from,
      r.to,
    );

Widget _spaced(Widget child) => Padding(
  padding: const EdgeInsets.only(bottom: Space.x4),
  child: child,
);

// ---- Overview ------------------------------------------------------------------------------

class _Overview extends StatelessWidget {
  const _Overview(this.overview, this.reports);

  final AdminOverview overview;
  final AsyncSnapshot<AdminReports> reports;

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;
    final o = overview;
    final views = reports.data?.views?.report;
    final stages = o.requests?.byStage.where((s) => s.count > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'What waits'),
        FigureGrid(
          children: [
            if (o.accounts case final a?)
              FigureCard(
                key: const Key('admin-kpi-accounts'),
                icon: Icons.people_outline,
                hue: ChartHues.indigo,
                label: 'Accounts',
                value: formatCount(a.total),
                note: '${formatCount(a.last30Days)} new in 30 days',
                onTap: _link(context, user, 'users'),
              ),
            if (o.verifications case final v?)
              FigureCard(
                key: const Key('admin-kpi-applications'),
                icon: Icons.verified_user_outlined,
                hue: ChartHues.coral,
                label: 'Applications to check',
                value: formatCount(v.waiting),
                note: 'Professionals waiting',
                onTap: _link(context, user, 'verifications'),
              ),
            if (o.listings case final l?) ...[
              FigureCard(
                key: const Key('admin-kpi-live'),
                icon: Icons.home_outlined,
                hue: ChartHues.teal,
                label: 'Listings live',
                value: formatCount(o.listingsIn('PUBLISHED')),
                note: '${formatCount(l.total)} listings in all',
                onTap: _link(context, user, 'listings'),
              ),
              FigureCard(
                key: const Key('admin-kpi-review'),
                icon: Icons.rate_review_outlined,
                hue: ChartHues.amber,
                label: 'Listings to review',
                value: formatCount(o.listingsIn('PENDING_REVIEW')),
                note: 'Submitted and waiting',
                onTap: _link(context, user, 'listings'),
              ),
            ],
            if (o.requests case final r?) ...[
              FigureCard(
                key: const Key('admin-kpi-requests'),
                icon: Icons.inbox_outlined,
                hue: ChartHues.sky,
                label: 'Requests in 30 days',
                value: formatCount(r.last30Days),
                note: '${formatCount(r.last7Days)} in the last 7 days',
              ),
              FigureCard(
                key: const Key('admin-kpi-routing'),
                icon: Icons.alt_route,
                hue: ChartHues.violet,
                label: 'Routing exceptions',
                value: formatCount(r.routingOpen),
                note: 'Requests nobody received',
                onTap: _link(context, user, 'routing-exceptions'),
              ),
            ],
            if (views != null) ...[
              FigureCard(
                key: const Key('admin-kpi-views'),
                icon: Icons.visibility_outlined,
                hue: ChartHues.indigo,
                label: 'Listing views, 30 days',
                value: formatCount(views.total('views')),
                note: '${formatCount(views.total('unique_views'))} unique',
                onTap: _link(context, user, 'analytics'),
              ),
              FigureCard(
                key: const Key('admin-kpi-enquiries'),
                icon: Icons.chat_bubble_outline,
                hue: ChartHues.teal,
                label: 'Enquiries, 30 days',
                value: formatCount(views.total('enquiries')),
                note: switch (formatShare(views.conversion)) {
                  final s? => '$s of views',
                  null => 'No views yet',
                },
                onTap: _link(context, user, 'analytics'),
              ),
            ],
          ],
        ),
        const SizedBox(height: Space.x4),
        if (reports.connectionState != ConnectionState.done)
          _loading('Loading the charts')
        else if (views != null && views.daily.isNotEmpty)
          _spaced(
            DailyColumns(
              key: const Key('admin-chart-views'),
              title: 'Listing views per day',
              days: _perDay(views, (d) => d.views),
              one: 'listing view',
              many: 'listing views',
              icon: Icons.visibility_outlined,
              linkLabel: 'Analytics',
              onLink: _link(context, user, 'analytics'),
            ),
          ),
        if (stages != null && stages.isNotEmpty)
          _spaced(
            ChartPanel(
              key: const Key('admin-chart-stages'),
              title: 'Requests by stage',
              intro: 'Where every request stands now.',
              icon: Icons.filter_alt_outlined,
              hue: ChartHues.violet,
              child: FunnelChart(steps: _bars(stages)),
            ),
          ),
      ],
    );
  }
}

// ---- Insights ------------------------------------------------------------------------------

class _Insights extends StatelessWidget {
  const _Insights(this.overview, this.reports);

  final AdminOverview overview;
  final AsyncSnapshot<AdminReports> reports;

  @override
  Widget build(BuildContext context) {
    if (reports.connectionState != ConnectionState.done) {
      return _loading('Loading the insights');
    }
    final user = AppScope.of(context).auth.user;
    final analytics = reports.data?.views;
    final views = analytics?.report;
    final summary = reports.data?.summary;
    final markets = [
      for (final m in ([
        ...?analytics?.markets.where((m) => m.views > 0),
      ]..sort((a, b) => b.views.compareTo(a.views))).take(8))
        (
          key: m.code,
          label: countryName(m.code),
          value: m.views,
          note: '${formatCount(m.enquiries)} enquiries',
        ),
    ];
    List<BarItem> grouped(
      List<ReportRow> rows,
      String Function(String) label,
    ) => [
      for (final g in ReportSummary.byGroup(rows).take(8))
        (key: g.group, label: label(g.group), value: g.count, note: null),
    ];
    final newUsers = summary == null
        ? const <BarItem>[]
        : grouped(summary.newUsers, titleFromCode);
    final subscriptions = summary == null
        ? const <BarItem>[]
        : grouped(summary.subscriptions, titleFromCode);
    final revenue = [
      for (final r in summary?.revenue ?? const [])
        if (r.payments > 0) r,
    ];
    final listingStatus = _bars(overview.listings?.byStatus ?? const []);
    final applicationStatus = _bars(
      overview.verifications?.byStatus ?? const [],
    );
    final accountsByRole = [
      for (final r in ([
        ...?overview.accounts?.byRole.where((r) => r.count > 0),
      ]..sort((a, b) => b.count.compareTo(a.count))).take(8))
        (key: r.key, label: r.label, value: r.count, note: null),
    ];
    List<BarItem> shares(
      List<({String key, int count})> rows,
      Map<String, String> labels,
    ) {
      final total = rows.fold<int>(0, (s, r) => s + r.count);
      return [
        for (final r in [
          ...rows.where((r) => r.count > 0),
        ]..sort((a, b) => b.count.compareTo(a.count)))
          (
            key: r.key,
            label: labels[r.key] ?? titleFromCode(r.key.toUpperCase()),
            value: r.count,
            note: formatShare(r.count / total),
          ),
      ];
    }

    final sources = views == null
        ? const <BarItem>[]
        : shares(views.sources, const {
            'direct': 'Direct',
            'search_engine': 'Search engines',
            'social': 'Social media',
            'internal': 'Within RightProperty365',
            'email': 'Email',
          });
    final devices = views == null
        ? const <BarItem>[]
        : shares(views.devices, const {
            'mobile': 'Phones',
            'tablet': 'Tablets',
            'desktop': 'Computers',
          });
    final top = [
      for (final (i, t)
          in (views?.topListings ?? const <AnalyticsTopListing>[])
              .where((t) => t.views > 0)
              .take(6)
              .indexed)
        (
          key: 'top-$i',
          label: t.title.isNotEmpty ? t.title : t.reference,
          value: t.views,
          note: '${formatCount(t.enquiries)} enquiries',
        ),
    ];

    Widget panel(
      String key,
      String title,
      String intro,
      IconData icon,
      Color hue,
      Widget chart, {
      String? page,
    }) => _spaced(
      ChartPanel(
        key: Key('admin-chart-$key'),
        title: title,
        intro: intro,
        icon: icon,
        hue: hue,
        linkLabel: page == null ? null : _page(page)?.label,
        onLink: page == null ? null : _link(context, user, page),
        child: chart,
      ),
    );

    final children = [
      if (views != null && views.total('enquiries') > 0)
        _spaced(
          DailyColumns(
            key: const Key('admin-chart-enquiries'),
            title: 'Enquiries per day',
            days: _perDay(views, (d) => d.enquiries),
            one: 'enquiry',
            many: 'enquiries',
            style: DayStyle.area,
            hue: ChartHues.teal,
            icon: Icons.chat_bubble_outline,
          ),
        ),
      // One country is not a comparison.
      if (markets.length > 1)
        panel(
          'countries',
          'Countries compared',
          'Listing views per country, with the enquiries they brought.',
          Icons.public,
          ChartHues.sky,
          RankedBars(items: markets),
          page: 'analytics',
        ),
      if (revenue.isNotEmpty)
        panel(
          'revenue',
          'Money received',
          'Payments recorded in the last 30 days, per currency. Currencies are never added together.',
          Icons.payments_outlined,
          ChartHues.teal,
          Padding(
            padding: const EdgeInsets.only(top: Space.x4),
            child: FigureGrid(
              children: [
                for (final (i, r) in revenue.indexed)
                  FigureCard(
                    key: Key(
                      'admin-revenue-${r.currency}-${r.market ?? 'all'}',
                    ),
                    icon: Icons.account_balance_wallet_outlined,
                    hue: ChartHues.at(i + 1),
                    label: [
                      r.currency,
                      if (r.market != null) countryName(r.market!),
                    ].join(', '),
                    value: '${r.currency} ${r.total}',
                    note:
                        '${formatCount(r.payments)} ${r.payments == 1 ? 'payment' : 'payments'}',
                  ),
              ],
            ),
          ),
          page: 'reports',
        ),
      if (newUsers.isNotEmpty)
        panel(
          'new-accounts',
          'New accounts by role',
          'Who signed up in the last 30 days.',
          Icons.person_add_alt,
          ChartHues.indigo,
          newUsers.length > 1 && newUsers.length <= 6
              ? DonutChart(items: newUsers, centreLabel: 'new accounts')
              : RankedBars(items: newUsers),
          page: 'reports',
        ),
      if (subscriptions.isNotEmpty)
        panel(
          'subscriptions',
          'Subscriptions taken',
          'Subscriptions started in the last 30 days, by status.',
          Icons.autorenew,
          ChartHues.violet,
          RankedBars(items: subscriptions),
          page: 'subscriptions',
        ),
      if (listingStatus.isNotEmpty)
        panel(
          'listing-status',
          'Listings by status',
          'Every listing on the platform, where it stands now.',
          Icons.home_work_outlined,
          ChartHues.teal,
          listingStatus.length > 1 && listingStatus.length <= 7
              ? DonutChart(items: listingStatus, centreLabel: 'listings')
              : RankedBars(items: listingStatus),
          page: 'listings',
        ),
      if (applicationStatus.isNotEmpty)
        panel(
          'application-status',
          'Applications by status',
          "Professionals' verification applications.",
          Icons.verified_user_outlined,
          ChartHues.coral,
          RankedBars(items: applicationStatus),
          page: 'verifications',
        ),
      if (top.isNotEmpty)
        panel(
          'top-listings',
          'Most viewed listings',
          'Views in the last 30 days, with the enquiries each brought.',
          Icons.local_fire_department_outlined,
          ChartHues.coral,
          RankedBars(items: top),
          page: 'analytics',
        ),
      if (sources.isNotEmpty)
        panel(
          'sources',
          'Where views came from',
          'Listing views by how the visitor arrived.',
          Icons.travel_explore,
          ChartHues.sky,
          DonutChart(items: sources, centreLabel: 'views'),
        ),
      if (devices.isNotEmpty)
        panel(
          'devices',
          'Phones and computers',
          'Listing views by the kind of device.',
          Icons.devices_outlined,
          ChartHues.violet,
          DonutChart(
            items: devices,
            centreLabel: 'views',
            hues: const [ChartHues.violet, ChartHues.teal, ChartHues.amber],
          ),
        ),
      if (accountsByRole.isNotEmpty)
        panel(
          'accounts-by-role',
          'Accounts by role',
          'Active roles, largest first.',
          Icons.badge_outlined,
          ChartHues.indigo,
          RankedBars(items: accountsByRole),
          page: 'users',
        ),
    ];
    if (children.isEmpty) {
      return const TabEmpty(
        title: 'Nothing to chart yet',
        body: 'Charts of demand, countries, sign-ups and money appear here once the last 30 days have some activity.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_heading(context, 'Insights', 'Last 30 days'), ...children],
    );
  }
}

// ---- Queues --------------------------------------------------------------------------------

class _Queues extends StatelessWidget {
  const _Queues(this.overview);

  final AdminOverview overview;

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;
    final sections = [
      if (overview.verifications case final v?)
        (
          'applications',
          'Applications',
          Icons.verified_user_outlined,
          ChartHues.coral,
          _bars(v.byStatus),
          'verifications',
        ),
      if (overview.listings case final l?)
        (
          'listings',
          'Listings',
          Icons.home_work_outlined,
          ChartHues.teal,
          _bars(l.byStatus),
          'listings',
        ),
      if (overview.requests case final r?)
        (
          'requests',
          'Requests',
          Icons.inbox_outlined,
          ChartHues.sky,
          _bars(r.byStage),
          'routing-exceptions',
        ),
    ];
    final shown = [
      for (final s in sections)
        if (s.$5.isNotEmpty) s,
    ];
    if (shown.isEmpty) {
      return const TabEmpty(
        title: 'Nothing in the queues',
        body: 'Applications, listings and requests appear here by status.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Queues', 'Where everything stands now'),
        for (final (key, title, icon, hue, items, page) in shown)
          _spaced(
            ChartPanel(
              key: Key('admin-queue-$key'),
              title: '$title by status',
              icon: icon,
              hue: hue,
              linkLabel: _page(page)?.label,
              onLink: _link(context, user, page),
              child: RankedBars(items: items, hue: hue),
            ),
          ),
      ],
    );
  }
}

// ---- Tools ---------------------------------------------------------------------------------

class _Tools extends StatelessWidget {
  const _Tools({required this.user, required this.groups});

  final User? user;
  final List<AdminGroup> groups;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final auth = AppScope.of(context).auth;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          context,
          'Every administrator page',
          adminGroups.every(
                (g) => g.pages.every((p) => nativeAdminPages.containsKey(p.id)),
              )
              ? null
              : 'Pages marked with an arrow open on the website for now.',
        ),
        for (final (gi, group) in groups.indexed) ...[
          Padding(
            padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x1),
            child: Semantics(
              header: true,
              child: Text(
                group.label,
                style: text.titleSmall?.copyWith(color: c.muted),
              ),
            ),
          ),
          for (final page in group.pages)
            ListTile(
              key: Key('admin-tool-${page.id}'),
              contentPadding: EdgeInsets.zero,
              leading: HueChip(page.icon, ChartHues.at(gi), size: 16),
              title: Text(page.label),
              trailing: _websiteMark(page),
              onTap: () => openAdminPage(context, page),
            ),
        ],
        const SizedBox(height: Space.x4),
        _heading(context, 'Your roles'),
        Text(
          [
            for (final r in user?.platformRoles ?? const <String>[])
              titleFromCode(r),
          ].join(', '),
          style: text.bodyLarge,
        ),
        const SizedBox(height: Space.x4),
        _heading(context, 'Your session'),
        ListTile(
          key: const Key('admin-tool-security'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.security),
          title: const Text('Sign-in security'),
          subtitle: const Text('Authenticator app and recovery codes'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.adminSecurity),
        ),
        const SizedBox(height: Space.x2),
        OutlinedButton(
          key: const Key('admin-sign-out-tool'),
          onPressed: () async {
            await auth.signOut();
            if (context.mounted) GoRouter.maybeOf(context)?.go(Routes.account);
          },
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}
