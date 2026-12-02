import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../admin_nav.dart';
import '../billing/packages_screens.dart' show AdminPackagesScreen;
import '../kit/admin_widgets.dart';
import 'legal_screens.dart' show AdminLegalScreen;
import 'markets_data.dart';
import 'setup_data.dart';

const _statusChoices = <ChipChoice<String?>>[
  (value: null, label: 'All'),
  (value: 'PLANNED', label: 'Planned'),
  (value: 'ACTIVE', label: 'Live'),
  (value: 'SUSPENDED', label: 'Suspended'),
];

/// At most this many countries are listed at once.
const _shownMax = 300;

/// The countries: prepare one before it goes live, change its currencies
/// and notice, or suspend it.
class AdminMarketsScreen extends StatefulWidget {
  const AdminMarketsScreen({super.key});

  @override
  State<AdminMarketsScreen> createState() => _AdminMarketsScreenState();
}

class _AdminMarketsScreenState extends State<AdminMarketsScreen> {
  bool _started = false;
  String? _status;
  String _find = '';
  List<Market>? _markets;
  Object? _error;
  int _asked = 0;

  // "Add a country".
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _currency = TextEditingController();
  final _zone = TextEditingController();
  Map<String, String> _createErrors = const {};
  Outcome? _createProblem;
  bool _creating = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.market)) _load();
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _currency.dispose();
    _zone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ask = ++_asked;
    setState(() {
      _error = null;
      _markets = null;
    });
    try {
      final list = await MarketsAdmin(adminApi(context)).list(status: _status);
      if (!mounted || ask != _asked) return;
      setState(() => _markets = list);
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() => _error = e);
    }
  }

  Future<void> _open(String code) async {
    await pushAdmin<void>(context, AdminMarketScreen(code: code));
    if (mounted) _load();
  }

  Future<void> _create() async {
    setState(() {
      _creating = true;
      _createErrors = const {};
      _createProblem = null;
    });
    try {
      final market = await MarketsAdmin(adminApi(context)).create(
        code: _code.text,
        name: _name.text,
        currencyCode: _currency.text,
        timezone: _zone.text,
      );
      if (!mounted) return;
      for (final c in [_code, _name, _currency, _zone]) {
        c.clear();
      }
      setState(() {
        _creating = false;
        _status = null;
      });
      await _open(market.code);
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        if (f.fields.isNotEmpty) {
          _createErrors = f.fields;
        } else {
          _createProblem = failureOutcome(f);
        }
      });
    }
  }

  List<Market> get _shown {
    final all = _markets ?? const <Market>[];
    final text = _find.trim();
    if (text.isEmpty) return all.take(_shownMax).toList();
    final lower = text.toLowerCase();
    final upper = text.toUpperCase();
    return [
      for (final m in all)
        if (m.name.toLowerCase().contains(lower) || m.code == upper) m,
    ].take(_shownMax).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.market)) {
      return const AdminPageFrame(
        title: 'Countries',
        children: [
          RoleNoAccess(what: 'the countries', roles: AdminRoles.market),
        ],
      );
    }
    return AdminPageFrame(
      title: 'Countries',
      onRefresh: _load,
      children: [
        const AdminIntro(
          'Countries',
          'Prepare a country before it goes live, change its currencies and '
              'notice, or suspend it. Every change is in the audit log.',
        ),
        ChipBar<String?>(
          label: 'Country status',
          choices: _statusChoices,
          selected: _status,
          keyPrefix: 'market-status',
          onSelected: (value) {
            setState(() => _status = value);
            _load();
          },
        ),
        TextField(
          key: const Key('market-find'),
          decoration: const InputDecoration(
            labelText: 'Find a country',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (value) => setState(() => _find = value),
        ),
        const SizedBox(height: Space.x4),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (_markets == null)
          const LoadingBlock('Loading countries')
        else
          for (final m in _shown)
            AdminRow(
              key: Key('market-${m.code}'),
              title: '${m.name} (${m.code})',
              badges: [
                ToneBadge(
                  marketStatusLabel(m.status),
                  tone: marketStatusTone(m.status),
                ),
              ],
              lines: [MetaText(m.currenciesLine)],
              onTap: () => _open(m.code),
            ),
        const SizedBox(height: Space.x2),
        _createCard(),
      ],
    );
  }

  Widget _createCard() => AdminSection(
    title: 'Add a country',
    children: [
      TextField(
        key: const Key('market-new-code'),
        controller: _code,
        maxLength: 2,
        textCapitalization: TextCapitalization.characters,
        inputFormatters: const [UpperCaseFormatter()],
        decoration: InputDecoration(
          labelText: 'Code',
          helperText: 'ISO, such as BW.',
          errorText: _createErrors['code'],
          errorMaxLines: 3,
        ),
      ),
      TextField(
        key: const Key('market-new-name'),
        controller: _name,
        decoration: InputDecoration(
          labelText: 'Name',
          errorText: _createErrors['name'],
          errorMaxLines: 3,
        ),
      ),
      const SizedBox(height: Space.x2),
      TextField(
        key: const Key('market-new-currency'),
        controller: _currency,
        maxLength: 3,
        textCapitalization: TextCapitalization.characters,
        inputFormatters: const [UpperCaseFormatter()],
        decoration: InputDecoration(
          labelText: 'Currency',
          errorText: _createErrors['currency_code'],
          errorMaxLines: 3,
        ),
      ),
      TextField(
        key: const Key('market-new-zone'),
        controller: _zone,
        decoration: InputDecoration(
          labelText: 'Time zone',
          errorText: _createErrors['timezone'],
          errorMaxLines: 3,
        ),
      ),
      const SizedBox(height: Space.x4),
      OutcomeNotice(_createProblem),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          key: const Key('market-create'),
          onPressed: _creating ? null : _create,
          child: Text(_creating ? 'Adding…' : 'Add as planned (not public)'),
        ),
      ),
    ],
  );
}

/// One country: what stops it going live, its settings, and going live or
/// being suspended.
class AdminMarketScreen extends StatefulWidget {
  const AdminMarketScreen({super.key, required this.code});

  final String code;

  @override
  State<AdminMarketScreen> createState() => _AdminMarketScreenState();
}

class _AdminMarketScreenState extends State<AdminMarketScreen> {
  bool _started = false;
  MarketDetail? _detail;
  Object? _error;
  Outcome? _outcome;
  List<String> _notReady = const [];
  Map<String, String> _errors = const {};
  bool _saving = false;
  bool _changing = false;

  final _name = TextEditingController();
  final _zone = TextEditingController();
  final _currency = TextEditingController();
  final _extra = TextEditingController();
  final _package = TextEditingController();
  final _notice = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.market)) _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _zone, _currency, _extra, _package, _notice]) {
      c.dispose();
    }
    super.dispose();
  }

  MarketsAdmin get _repo => MarketsAdmin(adminApi(context));

  Future<void> _load() async {
    setState(() {
      _error = null;
      _detail = null;
    });
    try {
      final detail = await _repo.read(widget.code);
      if (!mounted) return;
      _fill(detail);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _fill(MarketDetail detail) {
    final m = detail.market;
    _name.text = m.name;
    _zone.text = m.timezone;
    _currency.text = m.currencyCode;
    _extra.text = m.extraCurrencies.join(', ');
    _package.text = m.defaultPackageCode ?? '';
    _notice.text = m.notice ?? '';
    setState(() => _detail = detail);
  }

  void _clearProblems() {
    _errors = const {};
    _outcome = null;
    _notReady = const [];
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _clearProblems();
    });
    try {
      final detail = await _repo.save(
        widget.code,
        MarketFields(
          name: _name.text,
          currencyCode: _currency.text,
          extraCurrencies: _extra.text,
          timezone: _zone.text,
          defaultPackageCode: _package.text,
          notice: _notice.text,
        ),
      );
      if (!mounted) return;
      _fill(detail);
      setState(() {
        _saving = false;
        _outcome = done('Saved.');
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem(f);
      });
    }
  }

  void _problem(ApiFailure f) {
    if (f.code == 'MARKET_NOT_READY') {
      _outcome = failed('This country is not ready to go live.');
      _notReady = f.fields.values.toList();
    } else if (f.fields.isNotEmpty) {
      _errors = f.fields;
    } else {
      _outcome = failureOutcome(f);
    }
  }

  Future<void> _setStatus(String status) async {
    final name = _detail?.market.name ?? widget.code;
    setState(() {
      _changing = true;
      _clearProblems();
    });
    try {
      final detail = await _repo.setStatus(widget.code, status);
      if (!mounted) return;
      if (detail != null) {
        _fill(detail);
      } else {
        await _load();
      }
      if (!mounted) return;
      setState(() {
        _changing = false;
        _outcome = done(
          status == 'ACTIVE'
              ? '$name is live.'
              : '$name is suspended and hidden from the public.',
        );
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _changing = false;
        _problem(f);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.market)) {
      return const AdminPageFrame(
        title: 'Country',
        children: [
          RoleNoAccess(what: 'the countries', roles: AdminRoles.market),
        ],
      );
    }
    final detail = _detail;
    return AdminPageFrame(
      title: detail == null ? 'Country' : detail.market.name,
      children: [
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (detail == null)
          const LoadingBlock('Loading the country')
        else
          ..._body(detail),
      ],
    );
  }

  List<Widget> _body(MarketDetail detail) {
    final m = detail.market;
    final r = detail.readiness;
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final busy = _saving || _changing;
    final outcome = _outcome;
    return [
      Semantics(
        header: true,
        child: Text('${m.name} (${m.code})', style: text.headlineSmall),
      ),
      const SizedBox(height: Space.x2),
      Align(
        alignment: Alignment.centerLeft,
        child: ToneBadge(
          marketStatusLabel(m.status),
          tone: marketStatusTone(m.status),
        ),
      ),
      const SizedBox(height: Space.x4),
      if (outcome != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Notice(
            outcome.message,
            tone: outcome.tone,
            detail: _notReady.isNotEmpty
                ? [for (final p in _notReady) '• $p'].join('\n')
                : outcome.detail,
          ),
        ),
      AdminSection(
        title: r.ready ? 'Ready to go live' : 'Before it can go live',
        children: [
          for (final p in r.problems)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x1),
              child: Text('• $p', style: TextStyle(color: c.danger)),
            ),
          for (final w in r.warnings)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x1),
              child: Text('• $w', style: TextStyle(color: c.muted)),
            ),
          const SizedBox(height: Space.x2),
          const Text(
            'Set up its legal documents while it is planned: they accept '
            'planned countries. Pricing packages are the same in every '
            'country; one account can be given a different package under '
            'package overrides.',
          ),
          LinkText(
            'Package overrides',
            key: const Key('market-packages'),
            onTap: () => pushAdmin<void>(context, const AdminPackagesScreen()),
          ),
          LinkText(
            'Legal documents',
            key: const Key('market-legal'),
            onTap: () => pushAdmin<void>(context, const AdminLegalScreen()),
          ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: m.live
                ? DangerButton(
                    key: const Key('market-suspend'),
                    label: 'Suspend',
                    onPressed: busy ? null : () => _setStatus('SUSPENDED'),
                  )
                : FilledButton(
                    key: const Key('market-go-live'),
                    onPressed: busy ? null : () => _setStatus('ACTIVE'),
                    child: const Text('Go live'),
                  ),
          ),
        ],
      ),
      _field(_name, 'Name', 'name', key: 'market-name'),
      _field(
        _zone,
        'Time zone',
        'timezone',
        key: 'market-zone',
        hint: 'IANA name, such as Africa/Gaborone.',
      ),
      _field(
        _currency,
        'Main currency',
        'currency_code',
        key: 'market-currency',
        hint: 'ISO 4217, such as BWP.',
        upper: true,
        max: 3,
      ),
      _field(
        _extra,
        'Other permitted currencies (optional)',
        'extra_currencies',
        key: 'market-extra',
        hint: 'Up to 5, separated by commas, such as USD, ZAR.',
        upper: true,
      ),
      _field(
        _package,
        'Default listing package',
        'default_package_code',
        key: 'market-package',
        hint: 'The code of one of this country\'s packages.',
        upper: true,
      ),
      _field(
        _notice,
        'Notice (optional)',
        'notice',
        key: 'market-notice',
        hint:
            'Shown on the country\'s pages, such as “Launching soon”. Up to '
            '280 characters.',
        max: 280,
        lines: 3,
      ),
      const SizedBox(height: Space.x2),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          key: const Key('market-save'),
          onPressed: busy ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ),
    ];
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String field, {
    required String key,
    String? hint,
    bool upper = false,
    int? max,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: TextField(
      key: Key(key),
      controller: controller,
      maxLength: max,
      minLines: lines,
      maxLines: lines == 1 ? 1 : 6,
      textCapitalization: upper
          ? TextCapitalization.characters
          : TextCapitalization.none,
      inputFormatters: upper ? const [UpperCaseFormatter()] : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 3,
        errorText: _errors[field],
        errorMaxLines: 3,
      ),
    ),
  );
}
