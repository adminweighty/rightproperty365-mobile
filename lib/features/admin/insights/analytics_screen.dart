import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../../portal/portal_charts.dart';
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'insights_data.dart';

/// Roles that see every country.
const _everyCountryRoles = [
  PlatformRole.superAdmin,
  PlatformRole.platformAdmin,
];

const _intro =
    'Listing views, enquiries and top listings across the site, from our '
    'own first-party counts. Raw events are never shown here, only totals.';

final _longDay = DateFormat('d MMMM y');

String _dayText(String day) {
  final d = parseDay(day);
  return d == null ? day : _longDay.format(d);
}

/// The viewer's day today, as `YYYY-MM-DD`.
String _today() {
  final now = DateTime.now();
  return isoDay(DateTime.utc(now.year, now.month, now.day));
}

String _views(int n) => n == 1 ? 'listing view' : 'listing views';

String _events(int n) => '${formatCount(n)} ${n == 1 ? 'event' : 'events'}';

/// The tiles: key, label, note and icon.
const _tiles = <({String key, String label, String? note, IconData icon})>[
  (
    key: 'views',
    label: 'Listing views',
    note: null,
    icon: Icons.visibility_outlined,
  ),
  (
    key: 'unique_views',
    label: 'Unique views',
    note: 'Different visitors per listing per day',
    icon: Icons.person_outline,
  ),
  (
    key: 'impressions',
    label: 'Seen in lists',
    note: 'Card impressions',
    icon: Icons.view_list_outlined,
  ),
  (
    key: 'contact_clicks',
    label: 'Contact clicks',
    note: null,
    icon: Icons.call_outlined,
  ),
  (key: 'saves', label: 'Saves', note: null, icon: Icons.favorite_border),
  (
    key: 'enquiries',
    label: 'Enquiries',
    note: null,
    icon: Icons.chat_bubble_outline,
  ),
  (
    key: 'conversion',
    label: 'Enquiry conversion',
    note: 'Enquiries ÷ listing views',
    icon: Icons.trending_up,
  ),
  (
    key: 'ctr',
    label: 'Contact rate',
    note: 'Contact clicks ÷ listing views',
    icon: Icons.percent,
  ),
  (
    key: 'video_plays',
    label: 'Video plays',
    note: null,
    icon: Icons.play_circle_outline,
  ),
  (
    key: 'viewing_requests',
    label: 'Viewing requests',
    note: null,
    icon: Icons.event_outlined,
  ),
  (
    key: 'appointments_confirmed',
    label: 'Viewings confirmed',
    note: null,
    icon: Icons.event_available_outlined,
  ),
  (key: 'relists', label: 'Relisted', note: null, icon: Icons.replay),
];

/// Analytics: listing views, enquiries and top listings across the site,
/// by period and country.
class AdminAnalyticsScreen extends StatefulWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  State<AdminAnalyticsScreen> createState() => _AdminAnalyticsScreenState();
}

class _AdminAnalyticsScreenState extends State<AdminAnalyticsScreen> {
  late final InsightsRepository _repo = InsightsRepository(adminApi(context));

  // The form.
  String _periodDraft = '30d';
  String? _fromDraft;
  String? _toDraft;
  String? _fromError;
  String? _toError;

  // What was asked for.
  String _period = '30d';
  String? _from;
  String? _to;
  String? _market;

  /// The countries this administrator may see; null is every country.
  List<String>? _scope;
  List<Country> _countries = const [];
  bool _ready = false;
  bool _invalid = false;

  AdminAnalyticsReport? _report;
  Object? _error;
  bool _loading = true;
  int _asked = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !adminMay(context, AdminRoles.analytics)) return;
    _started = true;
    _start();
  }

  Future<void> _start() async {
    final everyCountry = adminMay(context, _everyCountryRoles);
    final countries = await adminCountries(adminApi(context));
    final scope = everyCountry ? null : await _repo.administeredMarkets();
    if (!mounted) return;
    setState(() {
      _countries = countries;
      _scope = scope;
      _ready = true;
    });
    await _load();
  }

  /// The country sent: the only one administered, else the one chosen.
  String? get _marketSent {
    final scope = _scope;
    if (scope != null && scope.length == 1) return scope.single;
    return _market;
  }

  Future<void> _load() async {
    if (_invalid) return;
    final ask = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await _repo.analytics(
        period: _period,
        from: _from,
        to: _to,
        market: _marketSent,
      );
      if (!mounted || ask != _asked) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _choosePeriod(String? value) {
    final period = value ?? '30d';
    setState(() {
      _periodDraft = period;
      _fromError = null;
      _toError = null;
    });
    if (period == 'custom') return;
    setState(() {
      _period = period;
      _from = null;
      _to = null;
      _invalid = false;
    });
    _load();
  }

  void _show() {
    if (_periodDraft != 'custom') {
      _choosePeriod(_periodDraft);
      return;
    }
    final from = _fromDraft;
    final to = _toDraft;
    String? fromError;
    String? toError;
    if (from == null) fromError = 'Enter the first day.';
    if (to == null) toError = 'Enter the last day.';
    if (from != null && to != null && from.compareTo(to) > 0) {
      fromError = 'The first day must be on or before the last day.';
    }
    if (to != null && to.compareTo(_today()) > 0) {
      toError = 'The last day cannot be after today.';
    }
    final invalid = fromError != null || toError != null;
    setState(() {
      _fromError = fromError;
      _toError = toError;
      _invalid = invalid;
      if (invalid) {
        _report = null;
        _error = null;
        _loading = false;
        _asked++;
      } else {
        _period = 'custom';
        _from = from;
        _to = to;
      }
    });
    if (!invalid) _load();
  }

  void _chooseMarket(String? value) {
    setState(() => _market = value);
    _load();
  }

  String _countryName(String code) {
    for (final c in _countries) {
      if (c.code == code) return c.name;
    }
    return code;
  }

  void _open(String path) =>
      AppScope.of(context).openLink(Uri.parse('${AppConfig.webBaseUrl}$path'));

  void _howWeCount() => _open('/analytics-definitions');

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.analytics)) {
      return const AdminPageFrame(
        title: 'Analytics',
        children: [
          RoleNoAccess(what: 'analytics', roles: AdminRoles.analytics),
        ],
      );
    }
    final report = _report;
    return AdminPageFrame(
      title: 'Analytics',
      onRefresh: _load,
      children: [
        const AdminIntro('Analytics', _intro),
        LinkText(
          'How we count',
          key: const Key('analytics-how-top'),
          onTap: _howWeCount,
        ),
        const SizedBox(height: Space.x3),
        if (_ready) _form(context),
        if (_invalid)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Space.x4),
            child: Text(
              'Choose the first and last day, then press Show.',
              key: Key('analytics-choose-days'),
            ),
          )
        else if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (report == null)
          const LoadingBlock('Loading the figures')
        else ...[
          if (_loading) const LinearProgressIndicator(),
          ..._body(context, report),
        ],
      ],
    );
  }

  Widget _form(BuildContext context) {
    final scope = _scope;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final allowed = scope == null
        ? _countries
        : [
            for (final code in scope)
              (code: code, name: _countryName(code), currency: ''),
          ];
    return Semantics(
      container: true,
      label: 'Period',
      child: AdminSection(
        title: 'Period and country',
        children: [
          SearchableSelectField<String>(
            key: const Key('analytics-period'),
            label: 'Period',
            value: _periodDraft,
            options: [
              for (final p in analyticsPeriods) SelectOption(p.value, p.label),
            ],
            onChanged: _choosePeriod,
          ),
          if (_periodDraft == 'custom') ...[
            const SizedBox(height: Space.x3),
            DayField(
              key: const Key('analytics-from'),
              label: 'First day',
              value: _fromDraft,
              first: DateTime(2020),
              last: today,
              error: _fromError,
              onChanged: (v) => setState(() {
                _fromDraft = v;
                _fromError = null;
              }),
            ),
            const SizedBox(height: Space.x3),
            DayField(
              key: const Key('analytics-to'),
              label: 'Last day',
              value: _toDraft,
              first: DateTime(2020),
              last: today,
              error: _toError,
              onChanged: (v) => setState(() {
                _toDraft = v;
                _toError = null;
              }),
            ),
          ],
          const SizedBox(height: Space.x3),
          if (scope != null && scope.length == 1)
            Text(
              'You see ${_countryName(scope.single)}, the country you '
              'administer.',
              key: const Key('analytics-one-country'),
            )
          else
            SearchableSelectField<String>(
              key: const Key('analytics-market'),
              label: 'Country',
              anyLabel: scope == null ? 'Every country' : 'All your countries',
              value: _market,
              options: countryOptions(allowed),
              onChanged: _chooseMarket,
            ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('analytics-show'),
              onPressed: _show,
              child: const Text('Show'),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _body(BuildContext context, AdminAnalyticsReport report) {
    final text = Theme.of(context).textTheme;
    final from = report.from;
    final to = report.to;
    final dateLine = from == null || to == null
        ? (from ?? to) == null
              ? null
              : _dayText((from ?? to)!)
        : from == to
        ? _dayText(from)
        : '${_dayText(from)} to ${_dayText(to)}';
    return [
      if (dateLine != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Text(
            dateLine,
            key: const Key('analytics-dates'),
            style: text.titleSmall,
          ),
        ),
      if (report.isEmpty)
        EmptyBlock(
          'No views yet',
          key: const Key('analytics-empty'),
          body:
              'Nothing was counted in this period. Figures appear here once a '
              'published listing is seen in lists or opened.',
          actionLabel: 'How we count',
          onAction: _howWeCount,
        )
      else ...[
        AdminSection(
          key: const Key('analytics-export'),
          title: 'Export these figures',
          children: [
            const Text(
              'Export PDF and Export CSV are on the website. Download them '
              'there, where you are signed in as an administrator.',
            ),
            const SizedBox(height: Space.x3),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('analytics-export-web'),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Open on the website'),
                onPressed: () => _open(
                  withQuery('/admin/analytics', {
                    'period': _period,
                    'from': _period == 'custom' ? _from : null,
                    'to': _period == 'custom' ? _to : null,
                    'market': _marketSent,
                  }),
                ),
              ),
            ),
          ],
        ),
        _tilesGrid(report),
        const SizedBox(height: Space.x4),
        ..._daily(context, report),
        const SizedBox(height: Space.x4),
        _funnel(report),
        const SizedBox(height: Space.x4),
        _breakdown(
          key: 'sources',
          title: 'Where views came from',
          intro:
              'The kind of site a visitor arrived from. We keep only the '
              'kind, never the address.',
          icon: Icons.travel_explore,
          hue: ChartHues.sky,
          rows: report.sources,
          labels: sourceLabels,
          donut: false,
        ),
        const SizedBox(height: Space.x4),
        _breakdown(
          key: 'devices',
          title: 'Devices',
          intro: "Worked out from the width of the visitor's screen.",
          icon: Icons.devices_outlined,
          hue: ChartHues.violet,
          rows: report.devices,
          labels: deviceLabels,
          donut: true,
        ),
        if (report.markets.length >= 2) ...[
          const SizedBox(height: Space.x4),
          _byCountry(report),
        ],
        const SizedBox(height: Space.x4),
        _topListings(context, report),
      ],
      _footer(context, report),
    ];
  }

  Widget _tilesGrid(AdminAnalyticsReport report) => FigureGrid(
    children: [
      for (final (i, t) in _tiles.indexed)
        FigureCard(
          key: Key('analytics-tile-${t.key}'),
          icon: t.icon,
          hue: ChartHues.at(i),
          label: t.label,
          note: t.note,
          value: switch (t.key) {
            'conversion' =>
              report.conversion == null
                  ? 'No views yet'
                  : rateText(report.conversion!),
            'ctr' =>
              report.ctr == null ? 'No views yet' : rateText(report.ctr!),
            _ => formatCount(report.total(t.key)),
          },
        ),
    ],
  );

  List<Widget> _daily(BuildContext context, AdminAnalyticsReport report) {
    final daily = report.daily;
    final first =
        parseDay(report.from ?? report.to) ?? parseDay(daily.firstOrNull?.date);
    final last =
        parseDay(report.to ?? report.from) ?? parseDay(daily.lastOrNull?.date);
    final days = first == null || last == null
        ? <DayValue>[]
        : fillDays(
            [
              for (final d in daily)
                if (parseDay(d.date) != null)
                  (date: parseDay(d.date)!, value: d.views),
            ],
            first,
            last,
          );
    final total = days.fold<int>(0, (s, d) => s + d.value);
    final String summary;
    if (days.isEmpty) {
      summary = 'No listing views in this period.';
    } else {
      final span =
          'from ${_longDay.format(days.first.date)} to '
          '${_longDay.format(days.last.date)}';
      if (total == 0) {
        summary = 'No listing views $span.';
      } else {
        final busiest = days.reduce((a, b) => b.value > a.value ? b : a);
        summary =
            '${formatCount(total)} ${_views(total)} $span. Busiest day: '
            '${_longDay.format(busiest.date)}, with '
            '${formatCount(busiest.value)} ${_views(busiest.value)}.';
      }
    }
    final muted = Theme.of(context).textTheme.bodyMedium;
    return [
      if (days.isNotEmpty)
        DailyColumns(
          key: const Key('analytics-daily'),
          title: 'Listing views per day',
          days: days,
          one: 'listing view',
          many: 'listing views',
          icon: Icons.bar_chart,
        ),
      Padding(
        padding: const EdgeInsets.only(top: Space.x3),
        child: Text(summary, key: const Key('analytics-summary'), style: muted),
      ),
      if (report.nearRealTime)
        Padding(
          padding: const EdgeInsets.only(top: Space.x2),
          child: Text(
            'Near real time: these figures may still change.',
            key: const Key('analytics-near-real-time'),
            style: muted,
          ),
        ),
    ];
  }

  Widget _funnel(AdminAnalyticsReport report) {
    const steps = [
      ('impressions', 'Seen in lists'),
      ('views', 'Listing views'),
      ('contact_clicks', 'Contact clicks'),
      ('enquiries', 'Enquiries'),
    ];
    return ChartPanel(
      key: const Key('analytics-funnel'),
      title: 'From list to enquiry',
      intro:
          'Each step’s share is of the step before it. Steps are counted '
          'separately, not by following one visitor.',
      icon: Icons.filter_alt_outlined,
      hue: ChartHues.indigo,
      child: FunnelChart(
        steps: [
          for (final (i, (key, label)) in steps.indexed)
            (
              key: 'funnel-$key',
              label: label,
              value: report.total(key),
              note: i == 0 || report.total(steps[i - 1].$1) == 0
                  ? null
                  : '${rateText(report.total(key) / report.total(steps[i - 1].$1))}'
                        ' of ${steps[i - 1].$2.toLowerCase()}',
            ),
        ],
      ),
    );
  }

  Widget _breakdown({
    required String key,
    required String title,
    required String intro,
    required IconData icon,
    required Color hue,
    required List<Breakdown> rows,
    required Map<String, String> labels,
    required bool donut,
  }) {
    final total = rows.fold<int>(0, (s, r) => s + r.count);
    final sorted = [...rows]..sort((a, b) => b.count.compareTo(a.count));
    final items = <BarItem>[
      for (final r in sorted)
        (
          key: '$key-${r.key}',
          label: labels[r.key] ?? r.key,
          value: r.count,
          note: total == 0 ? null : rateText(r.count / total),
        ),
    ];
    return ChartPanel(
      key: Key('analytics-$key'),
      title: title,
      intro: intro,
      icon: icon,
      hue: hue,
      child: total == 0
          ? const Padding(
              padding: EdgeInsets.only(top: Space.x3),
              child: Text('No listing views in this period.'),
            )
          : donut
          ? DonutChart(items: items, centreLabel: 'views')
          : RankedBars(items: items),
    );
  }

  Widget _byCountry(AdminAnalyticsReport report) {
    final markets = [...report.markets]
      ..sort((a, b) {
        final v = (b.totals['views'] ?? 0).compareTo(a.totals['views'] ?? 0);
        return v != 0 ? v : a.code.compareTo(b.code);
      });
    return ChartPanel(
      key: const Key('analytics-countries'),
      title: 'By country',
      intro: 'Each country’s days are its own local days.',
      icon: Icons.public,
      hue: ChartHues.teal,
      child: RankedBars(
        items: [
          for (final m in markets)
            (
              key: 'country-${m.code}',
              label: _countryName(m.code),
              value: m.totals['views'] ?? 0,
              note: _countryNote(m.totals),
            ),
        ],
      ),
    );
  }

  String _countryNote(Map<String, int> t) {
    final views = t['views'] ?? 0;
    final enquiries = t['enquiries'] ?? 0;
    return [
      '${formatCount(t['unique_views'] ?? 0)} unique',
      '${formatCount(t['contact_clicks'] ?? 0)} contact clicks',
      '${formatCount(enquiries)} enquiries',
      'conversion ${views == 0 ? 'No views' : rateText(enquiries / views)}',
    ].join(', ');
  }

  Widget _topListings(BuildContext context, AdminAnalyticsReport report) {
    final showCountry = _marketSent == null;
    return AdminSection(
      key: const Key('analytics-top'),
      title: 'Top listings',
      children: [
        const MetaText('By listing views in this period.'),
        const SizedBox(height: Space.x3),
        if (report.topListings.isEmpty)
          const Text('No listing had a view in this period.')
        else
          for (final t in report.topListings)
            AdminRow(
              key: Key('top-listing-${t.id}'),
              title: t.name,
              onTap: t.slug == null || t.slug!.isEmpty
                  ? null
                  : () => _open('/listings/${Uri.encodeComponent(t.slug!)}'),
              lines: [
                if (t.reference != null) MetaText('Reference ${t.reference}'),
                if (showCountry && t.marketCode != null)
                  MetaText('Country ${t.marketCode}'),
                Text(
                  'Views ${formatCount(t.views)} · Unique '
                  '${formatCount(t.uniqueViews)} · Contact clicks '
                  '${formatCount(t.contactClicks)} · Enquiries '
                  '${formatCount(t.enquiries)}',
                ),
              ],
            ),
      ],
    );
  }

  Widget _footer(BuildContext context, AdminAnalyticsReport report) {
    final style = Theme.of(context).textTheme.bodySmall;
    final when = report.refreshedAt;
    return Padding(
      key: const Key('analytics-footer'),
      padding: const EdgeInsets.only(top: Space.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              when == null || when.isEmpty
                  ? 'We could not tell when these figures were last brought up '
                        'to date.'
                  : 'Figures up to date at ${formatWhen(when)}.',
              report.nearRealTime
                  ? 'The last 24 hours are counted as events arrive and may '
                        'still change.'
                  : 'Totals are brought up to date every 15 minutes; the last '
                        '3 days may still change.',
            ].join(' '),
            style: style,
          ),
          const SizedBox(height: Space.x2),
          Text(
            'Left out: ${_events(report.filteredBotEvents)} from bots and '
            'automated tools, and ${_events(report.lateEventsDropped)} that '
            'arrived more than 3 days late. Days are each country’s local '
            'days. These are our own counts, not Google Analytics figures.',
            key: const Key('analytics-left-out'),
            style: style,
          ),
          LinkText(
            'How we count',
            key: const Key('analytics-how'),
            onTap: _howWeCount,
          ),
        ],
      ),
    );
  }
}
