import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show countryName;
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'tax_rules_data.dart';

/// Opens [screen] and, once the administrator comes back (also from a
/// screen that replaced it), runs [then].
Future<void> _openThen(
  BuildContext context,
  Widget screen,
  VoidCallback then,
) async {
  Object? result = await pushAdmin<Object?>(context, screen);
  while (result is Future) {
    result = await result;
  }
  then();
}

/// Replaces the current screen with [screen]; whoever opened the current
/// one hears when [screen] is closed (see [_openThen]).
void _replaceWith(NavigatorState navigator, Widget screen) {
  final route = MaterialPageRoute<Object?>(builder: (_) => screen);
  navigator.pushReplacement(route, result: route.popped);
}

final _appliesOptions = [
  for (final e in taxAppliesToLabels.entries) SelectOption(e.key, e.value),
];

/// The note on both tax rule pages: nothing charges these rates yet.
class _NotAppliedNote extends StatelessWidget {
  const _NotAppliedNote();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: Space.x4),
    child: Notice(
      'These rules are not applied anywhere yet.',
      tone: Tone.info,
      detail:
          'They are stored and can be looked up, but nothing charges or '
          'shows tax from them: subscription invoices carry no tax, and '
          'customers never see these rates. A venue’s quote still uses the '
          'tax its owner set in the venue’s own settings.',
    ),
  );
}

String _countryLabel(String code, List<Country> countries) {
  for (final c in countries) {
    if (c.code == code) return c.name;
  }
  return countryName(code);
}

/// "Zimbabwe (ZW) · Subscriptions · added to prices".
String _ruleLine(TaxRule r, List<Country> countries) =>
    '${_countryLabel(r.marketCode, countries)} (${r.marketCode}) · '
    '${taxAppliesToLabel(r.appliesTo)} · ${r.inclusionText}';

/// The tax rates per country and use, with a look-up of the rule in force.
class AdminTaxRulesScreen extends StatefulWidget {
  const AdminTaxRulesScreen({super.key});

  @override
  State<AdminTaxRulesScreen> createState() => _AdminTaxRulesScreenState();
}

class _AdminTaxRulesScreenState extends State<AdminTaxRulesScreen> {
  bool _started = false;
  List<Country> _countries = const [];
  List<TaxRule>? _rules;
  Object? _error;
  String? _market;
  String? _appliesTo;
  String? _status;
  int _asked = 0;

  // The look-up.
  String? _lookMarket;
  String _lookApplies = 'SUBSCRIPTIONS';
  String? _lookDay;
  String? _lookMarketError;
  bool _looking = false;
  ({TaxRule? rule, String heading})? _found;
  Object? _lookError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!adminMay(context, AdminRoles.taxRule)) return;
    _load();
    adminCountries(adminApi(context)).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
  }

  Future<void> _load() async {
    final ask = ++_asked;
    final repo = TaxRulesAdmin(adminApi(context));
    setState(() {
      _error = null;
      _rules = null;
    });
    try {
      final rules = await repo.list(
        market: _market,
        appliesTo: _appliesTo,
        status: _status,
      );
      if (!mounted || ask != _asked) return;
      setState(() => _rules = rules);
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() => _error = e);
    }
  }

  void _filter(void Function() change) {
    setState(change);
    _load();
  }

  void _open(Widget screen) {
    _openThen(context, screen, () {
      if (mounted) _load();
    });
  }

  Future<void> _lookUp() async {
    final market = _lookMarket;
    setState(() {
      _lookMarketError = market == null ? 'Choose the country.' : null;
      _lookError = null;
      _found = null;
    });
    if (market == null) return;
    setState(() => _looking = true);
    final day = _lookDay;
    final heading =
        '${taxAppliesToLabel(_lookApplies)} in '
        '${_countryLabel(market, _countries)}, '
        '${day == null ? 'today' : formatUtcDay(day)}';
    try {
      final rule = await TaxRulesAdmin(adminApi(context))
          .lookup(market: market, appliesTo: _lookApplies, day: day);
      if (!mounted) return;
      setState(() {
        _looking = false;
        _found = (rule: rule, heading: heading);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _looking = false;
        _lookError = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const title = 'Tax rules';
    if (!adminMay(context, AdminRoles.taxRule)) {
      return const AdminPageFrame(
        title: title,
        children: [
          RoleNoAccess(what: 'the tax rules', roles: AdminRoles.taxRule),
        ],
      );
    }
    return AdminPageFrame(
      title: title,
      onRefresh: _load,
      children: [
        const AdminIntro(
          title,
          'The tax rate per country for subscriptions, venue bookings and '
          'listing fees, with the dates each applies. Two active rules '
          'of one country and use may not overlap.',
        ),
        const _NotAppliedNote(),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const Key('new-tax-rule'),
              onPressed: () => _open(AdminTaxRuleScreen(market: _market)),
              icon: const Icon(Icons.add),
              label: const Text('New rule'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: SearchableSelectField<String>(
            key: Key('tax-filter-country-${_countries.length}'),
            label: 'Country',
            anyLabel: 'Every country',
            value: _market,
            options: countryOptions(_countries),
            onChanged: (v) => _filter(() => _market = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: SearchableSelectField<String>(
            key: const Key('tax-filter-applies'),
            label: 'Applies to',
            anyLabel: 'Everything',
            value: _appliesTo,
            options: _appliesOptions,
            onChanged: (v) => _filter(() => _appliesTo = v),
          ),
        ),
        ChipBar<String?>(
          label: 'Rule status',
          keyPrefix: 'tax-status',
          choices: const [
            (value: null, label: 'All'),
            (value: 'ACTIVE', label: 'Active'),
            (value: 'RETIRED', label: 'Retired'),
          ],
          selected: _status,
          onSelected: (s) => _filter(() => _status = s),
        ),
        ..._list(),
        const SizedBox(height: Space.x4),
        _lookupSection(),
      ],
    );
  }

  List<Widget> _list() {
    if (_error != null) return [LoadError(_error!, onRetry: _load)];
    final rules = _rules;
    if (rules == null) return const [LoadingBlock('Loading the tax rules')];
    if (rules.isEmpty) {
      final filtered = _market != null || _appliesTo != null || _status != null;
      return [
        EmptyBlock(
          filtered ? 'No rules match these filters' : 'No tax rules yet',
          actionLabel: 'Add a rule',
          onAction: () => _open(AdminTaxRuleScreen(market: _market)),
        ),
      ];
    }
    return [for (final r in rules) _row(r)];
  }

  Widget _row(TaxRule r) {
    void open() => _open(AdminTaxRuleScreen(id: r.id));
    return AdminRow(
      key: Key('tax-rule-${r.id}'),
      title: r.title,
      badges: [
        ToneBadge(
          taxStatusLabel(r.status),
          tone: r.retired ? Tone.neutral : Tone.success,
        ),
        if (r.isSample)
          const ToneBadge(
            'Sample — confirm with a tax adviser',
            tone: Tone.warning,
          ),
      ],
      lines: [Text(_ruleLine(r, _countries)), MetaText(taxPeriodText(r))],
      onTap: open,
      trailing: OutlinedButton(
        key: Key('tax-rule-open-${r.id}'),
        onPressed: open,
        child: Text(r.retired ? 'View' : 'Edit'),
      ),
    );
  }

  Widget _lookupSection() {
    final found = _found;
    final lookError = _lookError;
    return AdminSection(
      title: 'Look up the rule in force',
      children: [
        const MetaText(
          'The active rule for a country and a use on a day (UTC). For '
          'checking only: it is not charged.',
        ),
        const SizedBox(height: Space.x3),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: SearchableSelectField<String>(
            key: Key('tax-lookup-country-${_countries.length}'),
            label: 'Country',
            value: _lookMarket,
            options: countryOptions(_countries),
            onChanged: (v) => setState(() {
              _lookMarket = v;
              _lookMarketError = null;
            }),
          ),
        ),
        if (_lookMarketError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Text(
              _lookMarketError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: SearchableSelectField<String>(
            key: const Key('tax-lookup-applies'),
            label: 'Applies to',
            value: _lookApplies,
            options: _appliesOptions,
            onChanged: (v) =>
                setState(() => _lookApplies = v ?? 'SUBSCRIPTIONS'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: DayField(
            key: const Key('tax-lookup-day'),
            label: 'On',
            helper: 'Leave it empty for today.',
            value: _lookDay,
            clearable: true,
            onChanged: (v) => setState(() => _lookDay = v),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('tax-lookup-go'),
            onPressed: _looking ? null : _lookUp,
            child: Text(_looking ? 'Looking up…' : 'Look up'),
          ),
        ),
        if (lookError != null) ...[
          const SizedBox(height: Space.x3),
          Notice(
            lookError is ApiFailure
                ? lookError.message
                : 'Something went wrong. Please try again.',
            tone: Tone.danger,
          ),
        ],
        if (found != null) ...[
          const SizedBox(height: Space.x3),
          Semantics(
            liveRegion: true,
            container: true,
            child: Column(
              key: const Key('tax-lookup-result'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (found.rule == null)
                  Text('No active rule covers ${found.heading}.')
                else ...[
                  Text(
                    '${found.heading}:',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: Space.x1),
                  Text('${found.rule!.title}, ${found.rule!.inclusionText}'),
                  MetaText(taxPeriodText(found.rule!)),
                  if (found.rule!.isSample)
                    const Padding(
                      padding: EdgeInsets.only(top: Space.x1),
                      child: ToneBadge(
                        'Sample — confirm with a tax adviser',
                        tone: Tone.warning,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// One tax rule to create, change or (when retired) read. A null [id] is a
/// new rule, in [market] when given.
class AdminTaxRuleScreen extends StatefulWidget {
  const AdminTaxRuleScreen({
    super.key,
    this.id,
    this.market,
    this.created = false,
  });

  /// Null: a new rule.
  final String? id;

  /// The country a new rule starts in.
  final String? market;

  /// Shows that the rule was just created.
  final bool created;

  @override
  State<AdminTaxRuleScreen> createState() => _AdminTaxRuleScreenState();
}

class _AdminTaxRuleScreenState extends State<AdminTaxRuleScreen> {
  bool _started = false;
  bool _loading = true;
  Object? _error;
  TaxRule? _rule;
  List<Country> _countries = const [];
  Outcome? _notice;
  bool _saving = false;
  Map<String, String> _errors = {};
  int _formVersion = 0;

  String? _market;
  String? _appliesTo = 'SUBSCRIPTIONS';
  final _name = TextEditingController();
  final _rate = TextEditingController();
  String? _from;
  String? _to;
  final _registration = TextEditingController();
  final _notes = TextEditingController();
  bool _inclusive = false;
  bool _sample = true;

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    if (widget.created) _notice = done('Rule created.');
    final market = widget.market?.toUpperCase();
    if (market != null && RegExp(r'^[A-Z]{2}$').hasMatch(market)) {
      _market = market;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.taxRule)) _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _rate.dispose();
    _registration.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = adminApi(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final countries = adminCountries(api)
          .catchError((Object _) => <Country>[]);
      final rule = _isNew ? null : await TaxRulesAdmin(api).get(widget.id!);
      final list = await countries;
      if (!mounted) return;
      setState(() {
        _countries = list;
        _loading = false;
        if (rule != null) _fill(rule);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _fill(TaxRule rule) {
    _rule = rule;
    _formVersion++;
    _errors = {};
    _market = rule.marketCode;
    _appliesTo = rule.appliesTo;
    _name.text = rule.taxName;
    _rate.text = rule.rate;
    _from = utcDayOf(rule.effectiveFrom);
    _to = utcDayOf(rule.effectiveTo);
    _registration.text = rule.registrationNumberLabel ?? '';
    _notes.text = rule.notes ?? '';
    _inclusive = rule.inclusive;
    _sample = rule.isSample;
  }

  Map<String, String> _validate() {
    final e = <String, String>{};
    if (_isNew) {
      if (_market == null || !RegExp(r'^[A-Z]{2}$').hasMatch(_market!)) {
        e['market_code'] = 'Choose the country.';
      }
      if (_appliesTo == null || !taxAppliesToLabels.containsKey(_appliesTo)) {
        e['applies_to'] = 'Choose what the tax applies to.';
      }
    }
    if (_name.text.trim().isEmpty) {
      e['tax_name'] = "Enter the tax's name, for example VAT.";
    }
    final rate = rateProblem(_rate.text);
    if (rate != null) e['rate'] = rate;
    final from = _from;
    if (from == null || parseDay(from) == null) {
      e['effective_from'] = 'Enter the first day the rule applies.';
    }
    final to = _to;
    if (to != null && parseDay(to) == null) {
      e['effective_to'] = 'Enter a date, or leave it empty for no end.';
    } else if (to != null && from != null && to.compareTo(from) <= 0) {
      e['effective_to'] = 'The end must be after the start.';
    }
    return e;
  }

  Map<String, dynamic> _body() => {
    if (_isNew) 'market_code': _market,
    'tax_name': _name.text.trim(),
    'rate': normaliseRate(_rate.text),
    if (_isNew) 'applies_to': _appliesTo,
    'inclusive': _inclusive,
    'effective_from': startOfUtcDay(_from!),
    'effective_to': _to == null ? null : startOfUtcDay(_to!),
    'registration_number_label': _registration.text.trim(),
    'notes': _notes.text.trim(),
    'is_sample': _sample,
  };

  Future<void> _save() async {
    final errors = _validate();
    setState(() {
      _errors = errors;
      _notice = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    final repo = TaxRulesAdmin(adminApi(context));
    final navigator = Navigator.of(context);
    try {
      if (_isNew) {
        final saved = await repo.create(_body());
        if (!mounted) return;
        _replaceWith(
          navigator,
          AdminTaxRuleScreen(id: saved.id, created: true),
        );
        return;
      }
      final saved = await repo.update(widget.id!, _body());
      if (!mounted) return;
      setState(() {
        _saving = false;
        _fill(saved);
        _notice = done('Rule saved.');
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      const known = {
        'market_code',
        'applies_to',
        'tax_name',
        'rate',
        'effective_from',
        'effective_to',
        'registration_number_label',
        'notes',
        'is_sample',
        'inclusive',
      };
      final fields = <String, String>{};
      final others = <String>[];
      if (f.code == 'TAX_RULE_OVERLAP') {
        fields['effective_from'] = taxOverlapMessage;
      } else {
        f.fields.forEach((k, v) {
          if (known.contains(k)) {
            fields[k] = v;
          } else {
            others.add(v);
          }
        });
      }
      setState(() {
        _saving = false;
        _errors = fields;
        _notice = fields.isEmpty || others.isNotEmpty
            ? failed(
                others.isNotEmpty ? others.join(' ') : f.message,
                detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
              )
            : null;
      });
    }
  }

  Future<void> _retire() async {
    final repo = TaxRulesAdmin(adminApi(context));
    await showReasonDialog(
      context,
      title: 'Retire this tax rule?',
      body:
          'It stops being looked up and cannot be made active again. Add a '
          'new rule for the same dates if you need one.',
      confirmLabel: 'Retire',
      busyLabel: 'Retiring…',
      danger: true,
      onConfirm: (_) async {
        try {
          final rule =
              await repo.retire(widget.id!) ?? await repo.get(widget.id!);
          if (mounted) {
            setState(() {
              _fill(rule);
              _notice = null;
            });
          }
          return null;
        } on ApiFailure catch (f) {
          return DialogProblem(f.message);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _isNew ? 'New tax rule' : 'Tax rule';
    if (!adminMay(context, AdminRoles.taxRule)) {
      return AdminPageFrame(
        title: title,
        children: const [
          RoleNoAccess(what: 'the tax rules', roles: AdminRoles.taxRule),
        ],
      );
    }
    return AdminPageFrame(title: title, children: _content());
  }

  List<Widget> _content() {
    if (_loading) return const [LoadingBlock('Loading the tax rule')];
    if (_error != null) return [LoadError(_error!, onRetry: _load)];
    final rule = _rule;
    final notice = _notice;
    final text = Theme.of(context).textTheme;
    return [
      if (rule != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x2),
          child: Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            children: [
              ToneBadge(
                taxStatusLabel(rule.status),
                tone: rule.retired ? Tone.neutral : Tone.success,
              ),
              if (rule.isSample)
                const ToneBadge(
                  'Sample — confirm with a tax adviser',
                  tone: Tone.warning,
                ),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: Space.x1),
        child: Semantics(
          header: true,
          child: Text(
            rule == null ? 'New tax rule' : '${rule.title}, ${rule.marketCode}',
            style: text.headlineSmall,
          ),
        ),
      ),
      if (rule != null)
        MetaText(
          'Created ${formatWhen(rule.createdAt)} · last changed '
          '${formatWhen(rule.updatedAt)}',
        ),
      const SizedBox(height: Space.x3),
      if (notice != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            notice.message,
            tone: notice.tone,
            detail: notice.detail,
            key: const Key('tax-rule-notice'),
          ),
        ),
      if (rule != null && rule.isSample)
        const Padding(
          padding: EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            'This is a sample value.',
            tone: Tone.warning,
            detail:
                'Confirm the rate and the dates with a tax adviser, then '
                'untick “This is a sample value”.',
          ),
        ),
      const _NotAppliedNote(),
      if (rule != null && rule.retired) _retiredCard(rule) else _form(rule),
    ];
  }

  Widget _retiredCard(TaxRule rule) => AdminSection(
    title: 'The rule',
    children: [
      LabelValue(
        'Country',
        '${_countryLabel(rule.marketCode, _countries)} (${rule.marketCode})',
      ),
      LabelValue('Applies to', taxAppliesToLabel(rule.appliesTo)),
      LabelValue('Rate', '${rule.rate}% (${rule.inclusionText})'),
      LabelValue('Dates', taxPeriodText(rule)),
      LabelValue(
        'Registration number label',
        (rule.registrationNumberLabel ?? '').isEmpty
            ? 'None'
            : rule.registrationNumberLabel!,
      ),
      LabelValue('Notes', (rule.notes ?? '').isEmpty ? 'None' : rule.notes!),
      const MetaText('A retired rule cannot be changed.'),
    ],
  );

  Widget _gap(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: child,
  );

  Widget _errorLine(String? message) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        );

  Widget _form(TaxRule? rule) {
    final fixed = rule != null;
    return AdminSection(
      title: 'The rule',
      children: [
        _gap(
          SearchableSelectField<String>(
            key: Key('tax-country-$_formVersion-${_countries.length}'),
            label: 'Country',
            enabled: !fixed && !_saving,
            value: _market,
            helperText: fixed ? 'Fixed once the rule exists.' : null,
            options: [
              ...countryOptions(_countries),
              if (_market != null && !_countries.any((c) => c.code == _market))
                SelectOption(_market!, countryName(_market!)),
            ],
            onChanged: (v) => setState(() => _market = v),
          ),
        ),
        _errorLine(_errors['market_code']),
        _gap(
          SearchableSelectField<String>(
            key: Key('tax-applies-$_formVersion'),
            label: 'Applies to',
            enabled: !fixed && !_saving,
            value: _appliesTo,
            helperText: fixed ? 'Fixed once the rule exists.' : null,
            options: _appliesOptions,
            onChanged: (v) => setState(() => _appliesTo = v),
          ),
        ),
        _errorLine(_errors['applies_to']),
        _gap(
          TextField(
            key: const Key('tax-name'),
            controller: _name,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: 'Tax name',
              helperText: 'As it is printed: VAT, GST.',
              errorText: _errors['tax_name'],
              errorMaxLines: 3,
            ),
          ),
        ),
        _gap(
          TextField(
            key: const Key('tax-rate'),
            controller: _rate,
            enabled: !_saving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Rate (%)',
              helperText:
                  'A percent, digits exactly as they should be kept: 15 or '
                  '12.5. From 0 to 100, at most 4 decimals, no % sign.',
              helperMaxLines: 4,
              errorText: _errors['rate'],
              errorMaxLines: 3,
            ),
          ),
        ),
        _gap(
          DayField(
            key: const Key('tax-from'),
            label: 'From',
            helper: 'The first day it applies (UTC).',
            value: _from,
            enabled: !_saving,
            error: _errors['effective_from'],
            onChanged: (v) => setState(() => _from = v),
          ),
        ),
        _gap(
          DayField(
            key: const Key('tax-to'),
            label: 'Until',
            helper:
                'The day it stops applying (not included). Leave empty for '
                'no end.',
            value: _to,
            enabled: !_saving,
            clearable: true,
            error: _errors['effective_to'],
            onChanged: (v) => setState(() => _to = v),
          ),
        ),
        _gap(
          TextField(
            key: const Key('tax-registration'),
            controller: _registration,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: 'Registration number label',
              helperText:
                  'What the tax number is called on an invoice: VAT '
                  'registration number.',
              helperMaxLines: 3,
              errorText: _errors['registration_number_label'],
            ),
          ),
        ),
        CheckboxListTile(
          key: const Key('tax-inclusive'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _inclusive,
          onChanged: _saving
              ? null
              : (v) => setState(() => _inclusive = v ?? false),
          title: const Text('Prices already include this tax'),
          subtitle: const Text(
            'Leave unticked when the tax is added on top of the price.',
          ),
        ),
        _errorLine(_errors['inclusive']),
        CheckboxListTile(
          key: const Key('tax-sample'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _sample,
          onChanged: _saving
              ? null
              : (v) => setState(() => _sample = v ?? false),
          title: const Text('This is a sample value, not yet confirmed'),
          subtitle: const Text(
            'Untick it only once a tax adviser has confirmed the rate and '
            'dates.',
          ),
        ),
        _errorLine(_errors['is_sample']),
        const SizedBox(height: Space.x2),
        _gap(
          TextField(
            key: const Key('tax-notes'),
            controller: _notes,
            enabled: !_saving,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: 'Notes',
              errorText: _errors['notes'],
            ),
          ),
        ),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            FilledButton(
              key: const Key('tax-save'),
              onPressed: _saving ? null : _save,
              child: Text(
                _saving
                    ? 'Saving…'
                    : rule == null
                    ? 'Create the rule'
                    : 'Save the rule',
              ),
            ),
            if (rule != null)
              DangerButton(
                key: const Key('tax-retire'),
                label: 'Retire this rule',
                onPressed: _saving ? null : _retire,
              ),
          ],
        ),
      ],
    );
  }
}
