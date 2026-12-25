import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../../portal/portal_charts.dart';
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'insights_data.dart';

/// Who may download the accounts and listings spreadsheets.
const _peopleExportRoles = [
  PlatformRole.superAdmin,
  PlatformRole.platformAdmin,
];

/// Who may download the subscriptions spreadsheet.
const _subscriptionExportRoles = [
  PlatformRole.superAdmin,
  PlatformRole.financeAdmin,
  PlatformRole.platformAdmin,
];

/// Who may download the online payments spreadsheet.
const _paymentExportRoles = [
  PlatformRole.superAdmin,
  PlatformRole.financeAdmin,
];

const _downloads =
    <({String kind, String label, String note, List<String> roles})>[
      (
        kind: 'users',
        label: 'Accounts (CSV)',
        note: 'Names and email addresses: personal data.',
        roles: _peopleExportRoles,
      ),
      (
        kind: 'listings',
        label: 'Listings (CSV)',
        note: 'Every listing created in the range.',
        roles: _peopleExportRoles,
      ),
      (
        kind: 'subscriptions',
        label: 'Subscriptions (CSV)',
        note: 'Invoices, payments recorded and refunds due.',
        roles: _subscriptionExportRoles,
      ),
      (
        kind: 'payments',
        label: 'Online payments (CSV)',
        note:
            'Online checkouts, their status and refunds. Not limited by '
            'country.',
        roles: _paymentExportRoles,
      ),
    ];

const _sectionIcons = {
  'new_users': Icons.person_add_alt,
  'onboarding_applications': Icons.verified_user_outlined,
  'listings': Icons.home_work_outlined,
  'property_requests': Icons.search,
  'business_enquiries': Icons.storefront_outlined,
  'leases': Icons.description_outlined,
  'agreements': Icons.draw_outlined,
  'subscriptions': Icons.autorenew,
};

/// The viewer's day today, as `YYYY-MM-DD`.
String _today() {
  final now = DateTime.now();
  return isoDay(DateTime.utc(now.year, now.month, now.day));
}

String _daysBefore(String day, int days) =>
    isoDay(parseDay(day)!.subtract(Duration(days: days)));

/// "First day must be a date." from the API's field message.
String _fieldLine(String label, String message) {
  final text = '$label ${message.trim()}';
  return text.endsWith('.') ? text : '$text.';
}

/// Reports: what was created over a range of days, grouped by its status
/// now, with the money administrators recorded.
class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  late final InsightsRepository _repo = InsightsRepository(adminApi(context));

  // The form.
  String? _fromDraft;
  String? _toDraft;
  String? _marketDraft;
  String? _fromError;
  String? _toError;

  // What was asked for.
  String? _from;
  String? _to;
  String? _market;

  List<Country> _countries = const [];
  Map<String, String> _roleLabels = const {};
  ReportFigures? _report;
  Object? _error;
  bool _loading = true;
  int _asked = 0;
  bool _started = false;
  String? _downloading;
  ({String message, bool ok})? _downloadNote;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !adminMay(context, AdminRoles.report)) return;
    _started = true;
    _loadLists();
    _load();
  }

  Future<void> _loadLists() async {
    final countries = await adminCountries(adminApi(context));
    final labels = await _repo.roleLabels();
    if (!mounted) return;
    setState(() {
      _countries = countries;
      _roleLabels = labels;
    });
  }

  Future<void> _load() async {
    final ask = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await _repo.reportSummary(
        from: _from,
        to: _to,
        market: _market,
      );
      if (!mounted || ask != _asked) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || ask != _asked) return;
      final fields = e is ApiFailure ? e.fields : const <String, String>{};
      setState(() {
        _loading = false;
        if (fields['from'] != null || fields['to'] != null) {
          _fromError = fields['from'] == null
              ? null
              : _fieldLine('First day', fields['from']!);
          _toError = fields['to'] == null
              ? null
              : _fieldLine('Last day', fields['to']!);
          _report = null;
        } else {
          _error = e;
        }
      });
    }
  }

  void _show() {
    final today = _today();
    final from = _fromDraft;
    final to = _toDraft;
    final fromError = from != null && to != null && from.compareTo(to) > 0
        ? 'The first day must be on or before the last day.'
        : null;
    final toError = to != null && to.compareTo(today) > 0
        ? 'The last day cannot be in the future.'
        : null;
    setState(() {
      _fromError = fromError;
      _toError = toError;
    });
    if (fromError != null || toError != null) return;
    _from = from;
    _to = to;
    _market = _marketDraft;
    _load();
  }

  void _quick(int days) {
    final today = _today();
    setState(() {
      _fromDraft = _daysBefore(today, days - 1);
      _toDraft = today;
    });
    _show();
  }

  String _countryName(String code) {
    for (final c in _countries) {
      if (c.code == code) return c.name;
    }
    return code;
  }

  /// Saves one spreadsheet for the dates and country on screen.
  Future<void> _download(String kind) async {
    final services = AppScope.of(context);
    final api = adminApi(context);
    setState(() {
      _downloading = kind;
      _downloadNote = null;
    });
    ({String message, bool ok})? note;
    try {
      final bytes = await api.getBytes(
        withQuery('/v1/admin/reports/$kind.csv', {
          'from': _from,
          'to': _to,
          'market': _market,
        }),
      );
      final saved = await services.saveFile(
        name: '$kind-${_report?.from ?? 'from'}-to-${_report?.to ?? 'to'}.csv',
        bytes: bytes,
        mimeType: 'text/csv',
      );
      if (saved) {
        note = (
          message:
              'Saved. Keep the file somewhere safe and delete it when you '
              'are done.',
          ok: true,
        );
      }
    } on ApiFailure catch (failure) {
      note = (
        message: failure.isNetwork
            ? 'We could not reach the service. Try again.'
            : failure.status == 403
            ? 'Your administrator role cannot download this file.'
            : failure.message,
        ok: false,
      );
    }
    if (!mounted) return;
    setState(() {
      _downloading = null;
      _downloadNote = note;
    });
  }

  void _openWebsite() {
    AppScope.of(context).openLink(
      Uri.parse(
        withQuery('${AppConfig.webBaseUrl}/admin/reports', {
          'from': _from,
          'to': _to,
          'market': _market,
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.report)) {
      return const AdminPageFrame(
        title: 'Reports',
        children: [RoleNoAccess(what: 'the reports', roles: AdminRoles.report)],
      );
    }
    final report = _report;
    return AdminPageFrame(
      title: 'Reports',
      onRefresh: _load,
      children: [
        const AdminIntro(
          'Reports',
          'What was created over a range of days, grouped by its status '
              'now. Days are counted in UTC and both ends are included.',
        ),
        _filters(context),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (_loading && report == null)
          const LoadingBlock('Loading the report')
        else if (report != null) ...[
          if (_loading) const LinearProgressIndicator(),
          ..._body(context, report),
        ],
      ],
    );
  }

  Widget _filters(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return Semantics(
      container: true,
      label: 'Report dates and country',
      child: AdminSection(
        title: 'Dates and country',
        children: [
          DayField(
            key: const Key('report-from'),
            label: 'First day',
            value: _fromDraft,
            last: today,
            first: DateTime(2020),
            clearable: true,
            error: _fromError,
            onChanged: (v) => setState(() {
              _fromDraft = v;
              _fromError = null;
            }),
          ),
          const SizedBox(height: Space.x3),
          DayField(
            key: const Key('report-to'),
            label: 'Last day',
            value: _toDraft,
            last: today,
            first: DateTime(2020),
            clearable: true,
            error: _toError,
            onChanged: (v) => setState(() {
              _toDraft = v;
              _toError = null;
            }),
          ),
          const SizedBox(height: Space.x3),
          SearchableSelectField<String>(
            key: ValueKey('report-market-${_countries.length}'),
            label: 'Country',
            anyLabel: 'Every country',
            value: _marketDraft,
            options: countryOptions(_countries),
            onChanged: (v) => setState(() => _marketDraft = v),
          ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('report-show'),
              onPressed: _show,
              child: const Text('Show'),
            ),
          ),
          const SizedBox(height: Space.x3),
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              for (final (days, label) in const [
                (7, 'Last 7 days'),
                (30, 'Last 30 days'),
                (365, 'Last 12 months'),
              ])
                TextButton(
                  key: Key('report-last-$days'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => _quick(days),
                  child: Text(label),
                ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _body(BuildContext context, ReportFigures report) {
    final text = Theme.of(context).textTheme;
    final codes = report.marketCodes;
    final where = codes == null || codes.isEmpty
        ? 'every country'
        : codes.map(_countryName).join(', ');
    final exports = [
      for (final d in _downloads)
        if (adminMay(context, d.roles)) d,
    ];
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: Space.x4),
        child: Text(
          '${formatUtcDay(report.from)} to ${formatUtcDay(report.to)} · $where',
          key: const Key('report-range'),
          style: text.titleSmall,
        ),
      ),
      FigureGrid(
        children: [
          for (final (i, s) in reportSections.indexed)
            FigureCard(
              key: Key('report-tile-${s.key}'),
              icon: _sectionIcons[s.key]!,
              hue: ChartHues.at(i),
              label: s.title,
              value: formatCount(report.section(s.key).total),
            ),
        ],
      ),
      const SizedBox(height: Space.x4),
      _revenue(context, report),
      const SizedBox(height: Space.x4),
      AdminSection(
        key: const Key('report-export'),
        title: 'Export this report',
        children: [
          const Text(
            'Export PDF and Export CSV of these figures are on the website. '
            'Download them there, where you are signed in as an '
            'administrator.',
          ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('report-export-web'),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open on the website'),
              onPressed: _openWebsite,
            ),
          ),
        ],
      ),
      if (exports.isNotEmpty)
        AdminSection(
          key: const Key('report-downloads'),
          title: 'Download as a spreadsheet',
          children: [
            const Text(
              'For the same dates and country. At most 10,000 rows per '
              'file, newest first. Store these files safely: they hold '
              'personal data.',
            ),
            const SizedBox(height: Space.x3),
            for (final d in exports)
              Padding(
                key: Key('report-download-${d.kind}'),
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.label, style: text.titleSmall),
                          MetaText(d.note),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      key: Key('report-download-${d.kind}-save'),
                      icon: const Icon(Icons.download_outlined),
                      label: Text(
                        _downloading == d.kind ? 'Downloading…' : 'Download',
                      ),
                      onPressed: _downloading == null
                          ? () => _download(d.kind)
                          : null,
                    ),
                  ],
                ),
              ),
            if (_downloadNote case final note?)
              Semantics(
                liveRegion: true,
                child: Notice(
                  note.message,
                  key: const Key('report-download-note'),
                  tone: note.ok ? Tone.success : Tone.danger,
                ),
              ),
          ],
        ),
      for (final (i, s) in reportSections.indexed)
        _section(context, s, report.section(s.key), ChartHues.at(i)),
    ];
  }

  Widget _revenue(BuildContext context, ReportFigures report) => ChartPanel(
    key: const Key('report-revenue'),
    title: 'Payments recorded',
    intro:
        'Payments administrators recorded for subscriptions, by the day the '
        'money arrived. There is no online payment, so this is money '
        'received outside the site. Each currency is added up on its own.',
    icon: Icons.payments_outlined,
    hue: ChartHues.teal,
    child: Padding(
      padding: const EdgeInsets.only(top: Space.x4),
      child: report.revenue.isEmpty
          ? const Text('No payments were recorded in this range.')
          : FigureGrid(
              children: [
                for (final (i, r) in report.revenue.indexed)
                  FigureCard(
                    key: Key(
                      'report-revenue-${r.currency}-${r.market ?? 'none'}',
                    ),
                    icon: Icons.account_balance_wallet_outlined,
                    hue: ChartHues.at(i + 1),
                    label:
                        '${r.currency}, '
                        '${r.market == null ? 'No country' : _countryName(r.market!)}',
                    value: moneyText(r.total, r.currency),
                    note: plural(r.payments, 'payment'),
                  ),
              ],
            ),
    ),
  );

  Widget _section(
    BuildContext context,
    ReportSectionInfo info,
    ReportSection section,
    Color hue,
  ) {
    final text = Theme.of(context).textTheme;
    final spans = section.spansMarkets;
    String marketWord(String? code) =>
        code == null ? 'None' : '$code (${_countryName(code)})';
    final items = <BarItem>[
      for (final g in section.groups)
        (
          key: '${info.key}-${g.group}',
          label: reportGroupLabel(info.key, g.group, _roleLabels),
          value: g.total,
          note: spans
              ? [
                  for (final e in g.byMarket.entries)
                    '${marketWord(e.key)} ${formatCount(e.value)}',
                ].join(', ')
              : null,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: Space.x4),
      child: ChartPanel(
        key: Key('report-section-${info.key}'),
        title: info.title,
        intro: info.intro,
        icon: _sectionIcons[info.key],
        hue: hue,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Space.x3),
            Text.rich(
              TextSpan(
                text: formatCount(section.total),
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                children: [
                  TextSpan(
                    text: '  in all, by ${info.groupHeader.toLowerCase()}',
                    style: text.bodyMedium?.copyWith(
                      color: context.colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: Space.x3),
                child: Text('None in this range.'),
              )
            else
              RankedBars(items: items, hue: hue),
          ],
        ),
      ),
    );
  }
}
