import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_links.dart' show openAdminSubscriptions;
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'plans_data.dart';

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

/// The pricing packages (the subscription plans, API 0.63.0): offered and
/// retired, with their prices and the founding offer.
class AdminPlansScreen extends StatefulWidget {
  const AdminPlansScreen({super.key});

  @override
  State<AdminPlansScreen> createState() => _AdminPlansScreenState();
}

class _AdminPlansScreenState extends State<AdminPlansScreen> {
  AdminPlans? _data;
  Map<String, String> _labels = const {};
  Object? _error;
  String? _status;
  String? _category;
  bool _started = false;
  int _offerVersion = 0;
  FeeScheduleResult? _schedule;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.subscriptionRead)) _load();
  }

  Future<void> _load() async {
    final repo = PlansAdmin(adminApi(context));
    setState(() => _error = null);
    try {
      final labels = repo.roleLabels();
      final data = await repo.list();
      final names = await labels;
      if (!mounted) return;
      setState(() {
        // A reload (not the first load) reads the founding offer again.
        if (_data != null) _offerVersion++;
        _data = data;
        _labels = names;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  Future<void> _loadSchedule() async {
    final repo = PlansAdmin(adminApi(context));
    FeeScheduleResult? result;
    final done = await showReasonDialog(
      context,
      title: 'Load the fees schedule?',
      body:
          'This writes every line of the fees and pricing schedule as a '
          'package. A package already loaded is brought up to date in '
          'place; a retired one is left alone.',
      tickLabel: 'Also retire every package made by hand',
      tickHint: 'Subscriptions already taken on one run to their end.',
      confirmLabel: 'Load the schedule',
      busyLabel: 'Loading…',
      onConfirm: (input) async {
        try {
          result = await repo.loadSchedule(retireOthers: input.ticked);
          return null;
        } on ApiFailure catch (failure) {
          return DialogProblem(
            failure.isNetwork
                ? 'We could not reach the service. Try again.'
                : failure.status == 403
                ? 'Your administrator role cannot load the schedule.'
                : failure.message,
          );
        }
      },
    );
    if (!done || !mounted) return;
    setState(() => _schedule = result);
    await _load();
  }

  void _open(Widget screen) {
    _openThen(context, screen, () {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    const title = 'Pricing packages';
    if (!adminMay(context, AdminRoles.subscriptionRead)) {
      return const AdminPageFrame(
        title: title,
        children: [
          RoleNoAccess(
            what: 'the pricing packages',
            roles: AdminRoles.subscriptionRead,
          ),
        ],
      );
    }
    final manage = adminMay(context, AdminRoles.subscriptionManage);
    return AdminPageFrame(
      title: title,
      onRefresh: _load,
      children: [
        const AdminIntro(
          title,
          'Every line of the fees schedule: what agencies, professionals, '
          'hosts and seekers pay, for which period, how many listings can '
          'be live at once, and what is included. The same in every country. A retired package is no '
          'longer offered; subscriptions already taken run to their end.',
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              OutlinedButton(
                key: const Key('plans-subscriptions'),
                onPressed: () => openAdminSubscriptions(context),
                child: const Text('Subscriptions'),
              ),
              if (manage)
                OutlinedButton(
                  key: const Key('load-schedule'),
                  onPressed: _loadSchedule,
                  child: const Text('Load the fees schedule'),
                ),
              if (manage)
                FilledButton.icon(
                  key: const Key('new-plan'),
                  onPressed: () => _open(const AdminPlanScreen()),
                  icon: const Icon(Icons.add),
                  label: const Text('New package'),
                ),
            ],
          ),
        ),
        if (_schedule case final s?)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Semantics(
              liveRegion: true,
              child: Notice(
                'The fees schedule of ${formatDay(s.version)} is loaded.',
                key: const Key('schedule-loaded'),
                detail:
                    '${s.created} created, ${s.updated} updated, '
                    '${s.retired} retired.'
                    '${s.skipped.isEmpty ? '' : ' Left as they are because they are retired: ${s.skipped.join(', ')}.'}',
              ),
            ),
          ),
        FoundingOfferCard(key: ValueKey(_offerVersion), canEdit: manage),
        ChipBar<String?>(
          label: 'Package status',
          keyPrefix: 'plan-status',
          choices: const [
            (value: null, label: 'All'),
            (value: 'ACTIVE', label: 'Offered'),
            (value: 'RETIRED', label: 'Retired'),
          ],
          selected: _status,
          onSelected: (s) => setState(() => _status = s),
        ),
        ChipBar<String?>(
          label: 'Package category',
          keyPrefix: 'plan-category',
          choices: [
            (value: null, label: 'All'),
            for (final c in planCategoryLabels.entries)
              (value: c.key, label: c.value),
          ],
          selected: _category,
          onSelected: (c) => setState(() => _category = c),
        ),
        ..._body(manage),
      ],
    );
  }

  List<Widget> _body(bool manage) {
    if (_error != null) return [LoadError(_error!, onRetry: _load)];
    final data = _data;
    if (data == null) return const [LoadingBlock('Loading the packages')];
    final plans = [
      for (final p in data.plans)
        if ((_status == null || p.status == _status) &&
            (_category == null || p.category == _category))
          p,
    ];
    if (plans.isEmpty) {
      return [
        EmptyBlock(
          'No packages here',
          actionLabel: manage ? 'Create a package' : null,
          onAction: manage ? () => _open(const AdminPlanScreen()) : null,
        ),
      ];
    }
    // Grouped by category, in the order the schedule lists them; a
    // category this app does not know comes last.
    final order = [
      ...planCategoryLabels.keys,
      for (final p in plans)
        if (!planCategoryLabels.containsKey(p.category)) p.category,
    ];
    return [
      for (final category in order.toSet())
        if (plans.any((p) => p.category == category)) ...[
          Padding(
            padding: const EdgeInsets.only(top: Space.x3, bottom: Space.x2),
            child: Semantics(
              header: true,
              child: Text(
                planCategoryLabel(
                  category,
                  plans.firstWhere((p) => p.category == category).categoryLabel,
                ),
                key: Key('plan-group-$category'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final p in plans)
            if (p.category == category) _row(p, manage),
        ],
    ];
  }

  Widget _row(SubscriptionPlan p, bool manage) {
    final roles = [
      for (final r in p.eligibleRoles) accountRoleLabel(r, _labels),
    ];
    void open() => _open(AdminPlanScreen(id: p.id));
    return AdminRow(
      key: Key('plan-${p.id}'),
      title: p.name,
      badges: [
        ToneBadge(
          planStatusLabel(p.status),
          tone: p.retired ? Tone.warning : Tone.success,
        ),
        ToneBadge(subscriberKindLabels[p.subscriberKind] ?? p.subscriberKind),
      ],
      lines: [
        Text(roles.isEmpty ? 'For no roles' : 'For ${roles.join(', ')}'),
        Text(planPricesText(p.prices)),
        MetaText(planLimitText(p)),
        if (p.code != null || p.perUnit || p.offerEndsOn != null)
          MetaText(
            [
              if (p.code != null) p.code!,
              if (p.perUnit) p.unitsText,
              if (p.offerEndsOn != null)
                'Offer ends ${formatDay(p.offerEndsOn)}',
            ].join(' · '),
          ),
      ],
      onTap: open,
      trailing: OutlinedButton(
        key: Key('plan-open-${p.id}'),
        onPressed: open,
        child: Text(manage && !p.retired ? 'Edit' : 'View'),
      ),
    );
  }
}

/// The price of one period in a currency row, with its founding price
/// (API 0.63.0).
class _PeriodPrice {
  final amount = TextEditingController();
  final founding = TextEditingController();

  void dispose() {
    amount.dispose();
    founding.dispose();
  }
}

/// One currency row of the price editor: a price for each period the plan
/// has. Every period the API sends gets its fields, so saving sends them
/// all back (the API replaces the whole price list).
class _PriceRow {
  _PriceRow(this.id, this.currency) {
    // The two periods every row offers from the start.
    of('QUARTERLY');
    of('YEARLY');
  }

  final int id;
  String? currency;
  final Map<String, _PeriodPrice> _periods = {};

  /// The fields of [period], added when the row has none yet.
  _PeriodPrice of(String period) =>
      _periods.putIfAbsent(period, _PeriodPrice.new);

  /// The periods shown, shortest first.
  List<String> get periods =>
      _periods.keys.toList()
        ..sort((a, b) => planPeriodRank(a) - planPeriodRank(b));

  void dispose() {
    for (final p in _periods.values) {
      p.dispose();
    }
  }
}

/// One benefit line of the editor.
class _BenefitRow {
  _BenefitRow(this.id, String text) : text = TextEditingController(text: text);
  final int id;
  final TextEditingController text;
}

/// One limit of the editor.
class _LimitRow {
  _LimitRow(this.code, this.label, String text, {this.unlimited = false})
    : text = TextEditingController(text: text);
  final String code;
  final String label;
  final TextEditingController text;
  bool unlimited;
}

const _maxBenefits = 20;

/// One subscription plan to create, view or change. A null [id] is a new
/// plan.
class AdminPlanScreen extends StatefulWidget {
  const AdminPlanScreen({super.key, this.id, this.created = false});

  /// Null: a new plan.
  final String? id;

  /// Shows that the plan was just created.
  final bool created;

  @override
  State<AdminPlanScreen> createState() => _AdminPlanScreenState();
}

class _AdminPlanScreenState extends State<AdminPlanScreen> {
  bool _started = false;
  bool _loading = true;
  bool _notFound = false;
  Object? _error;
  AdminPlans _meta = const AdminPlans();
  SubscriptionPlan? _plan;
  Map<String, String> _labels = const {};
  List<SelectOption<String>> _currencies = const [SelectOption('USD', 'USD')];
  Outcome? _notice;
  bool _saving = false;
  Map<String, String> _errors = {};
  int _formVersion = 0;

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _sort = TextEditingController();
  final _code = TextEditingController();
  final _unit = TextEditingController();
  final _minUnits = TextEditingController();
  final _maxUnits = TextEditingController();
  final _offerEnds = TextEditingController();
  String _category = 'LISTINGS';
  String _kind = 'INDIVIDUAL';
  final Set<String> _roles = {};
  List<_LimitRow> _limits = [];
  List<_BenefitRow> _benefits = [];
  List<_PriceRow> _prices = [];
  int _nextId = 0;

  final _anchors = {
    for (final k in const [
      'top',
      'name',
      'description',
      'subscriber_kind',
      'category',
      'code',
      'sort_order',
      'package_code',
      'unit_label',
      'min_units',
      'max_units',
      'offer_ends_on',
      'eligible_roles',
      'features',
      'benefits',
      'prices',
    ])
      k: GlobalKey(),
  };

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    if (widget.created) {
      _notice = done('The package was created. It is offered at once.');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final allowed = _isNew
        ? adminMay(context, AdminRoles.subscriptionManage)
        : adminMay(context, AdminRoles.subscriptionRead);
    if (allowed) _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _sort.dispose();
    _code.dispose();
    _unit.dispose();
    _minUnits.dispose();
    _maxUnits.dispose();
    _offerEnds.dispose();
    for (final l in _limits) {
      l.text.dispose();
    }
    for (final b in _benefits) {
      b.text.dispose();
    }
    for (final p in _prices) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final api = adminApi(context);
    final repo = PlansAdmin(api);
    setState(() {
      _loading = true;
      _error = null;
      _notFound = false;
    });
    try {
      final labels = repo.roleLabels();
      final countries = adminCountries(api)
          .catchError((Object _) => <Country>[]);
      final meta = await repo.list();
      final plan = _isNew ? null : await repo.get(widget.id!);
      final names = await labels;
      final currencies = planCurrencyOptions(await countries);
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _labels = names;
        _currencies = currencies;
        _plan = plan;
        _loading = false;
        _fill(plan);
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (f.status == 404) {
          _notFound = true;
        } else {
          _error = f;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  /// Puts [plan] (or a new plan's defaults) into the form.
  void _fill(SubscriptionPlan? plan) {
    _formVersion++;
    _errors = {};
    _name.text = plan?.name ?? '';
    _description.text = plan?.description ?? '';
    _sort.text = plan == null ? '' : '${plan.sortOrder}';
    _kind = plan?.subscriberKind ?? 'INDIVIDUAL';
    _category = plan?.category ?? 'LISTINGS';
    _code.text = plan?.code ?? '';
    _unit.text = plan?.unitLabel ?? '';
    _minUnits.text = plan == null || !plan.perUnit ? '' : '${plan.minUnits}';
    _maxUnits.text = plan?.maxUnits == null ? '' : '${plan!.maxUnits}';
    _offerEnds.text = plan?.offerEndsOn ?? '';
    _roles
      ..clear()
      ..addAll(plan?.eligibleRoles ?? const []);

    final oldLimits = _limits;
    final oldBenefits = _benefits;
    final oldPrices = _prices;
    _later(() {
      for (final l in oldLimits) {
        l.text.dispose();
      }
      for (final b in oldBenefits) {
        b.text.dispose();
      }
      for (final p in oldPrices) {
        p.dispose();
      }
    });
    final codes = [
      ...(_meta.featureCodes.isEmpty
          ? planFeatureLabels.keys
          : _meta.featureCodes),
      for (final f in plan?.features ?? const <PlanFeature>[]) f.code,
    ];
    final ordered = <String>{
      if (codes.contains(activeListingsFeature)) activeListingsFeature,
      ...codes,
    };
    _limits = [
      for (final code in ordered) _limitRow(code, plan?.feature(code)),
    ];

    _benefits = [
      for (final b in plan?.benefits ?? const <String>[])
        _BenefitRow(_nextId++, b),
    ];

    final byCurrency = <String, _PriceRow>{};
    for (final p in plan?.prices ?? const <PlanPrice>[]) {
      final row = byCurrency.putIfAbsent(
        p.currency,
        () => _PriceRow(_nextId++, p.currency),
      );
      // Every period, known or not: a price left out here would be deleted
      // by the next save.
      row.of(p.period)
        ..amount.text = p.amount
        ..founding.text = p.foundingAmount ?? '';
    }
    _prices = byCurrency.isEmpty
        ? [_PriceRow(_nextId++, 'USD')]
        : byCurrency.values.toList();
  }

  /// Runs [f] after the next frame, once the fields using it are gone.
  void _later(VoidCallback f) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => f());

  _LimitRow _limitRow(String code, PlanFeature? f) => _LimitRow(
    code,
    featureLabel(code, f?.label),
    f?.limit == null ? '' : '${f!.limit}',
    unlimited: f != null && f.limit == null,
  );

  bool get _manage => adminMay(context, AdminRoles.subscriptionManage);

  bool get _readOnly => !_manage || (_plan?.retired ?? false);

  List<String> get _roleChoices => [
    ..._meta.professionalRoles,
    for (final r in _plan?.eligibleRoles ?? const <String>[])
      if (!_meta.professionalRoles.contains(r)) r,
  ];

  /// The form's problems, by field.
  Map<String, String> _validate() {
    final e = <String, String>{};
    final name = _name.text.trim();
    if (name.isEmpty) {
      e['name'] = "Enter the package's name.";
    } else if (name.runes.length > 120) {
      e['name'] = 'Use 120 characters or fewer.';
    }
    if (_description.text.trim().runes.length > 2000) {
      e['description'] = 'Use 2000 characters or fewer.';
    }
    final sort = _sort.text.trim();
    if (sort.isNotEmpty && !RegExp(r'^-?\d+$').hasMatch(sort)) {
      e['sort_order'] = 'Enter a whole number, or leave it empty.';
    }
    final code = _code.text.trim().toUpperCase();
    if (code.isNotEmpty && !RegExp(r'^[A-Z][A-Z0-9_]{1,47}$').hasMatch(code)) {
      e['code'] =
          'Use 2 to 48 capital letters, digits and underscores, starting '
          'with a letter, or leave it empty.';
    }
    final unit = _unit.text.trim();
    if (unit.runes.length > 30) {
      e['unit_label'] = 'Use 30 characters or fewer.';
    }
    if (unit.isNotEmpty) {
      int? whole(String t) =>
          RegExp(r'^\d+$').hasMatch(t) ? int.tryParse(t) : null;
      final minText = _minUnits.text.trim();
      final maxText = _maxUnits.text.trim();
      final min = minText.isEmpty ? 1 : whole(minText);
      if (min == null || min < 1 || min > 100000) {
        e['min_units'] = 'Enter a whole number from 1 to 100,000.';
      }
      if (maxText.isNotEmpty) {
        final max = whole(maxText);
        if (max == null || max > 100000 || (min != null && max < min)) {
          e['max_units'] =
              'Enter a whole number from the fewest units to 100,000, or '
              'leave it empty for no upper limit.';
        }
      }
    }
    final ends = _offerEnds.text.trim();
    if (ends.isNotEmpty && !_isDay(ends)) {
      e['offer_ends_on'] =
          'Enter the date as year-month-day, for example 2026-12-30, or '
          'leave it empty.';
    }
    if (_roles.isEmpty) {
      e['eligible_roles'] =
          'Choose at least one role the package is offered to.';
    }
    for (final l in _limits) {
      if (l.unlimited) continue;
      final text = l.text.text.trim();
      if (text.isEmpty) {
        // A listings package priced per property takes its limit from
        // the most units (the API sets it).
        if (l.code == activeListingsFeature && !_listingsPerUnit) {
          e['limit:${l.code}'] =
              'Enter the most active listings, or tick Unlimited.';
        }
        continue;
      }
      final n = RegExp(r'^\d+$').hasMatch(text) ? int.tryParse(text) : null;
      if (n == null || n > 1000000) {
        e['limit:${l.code}'] =
            '${l.label}: enter a whole number from 0 to 1,000,000, or tick '
            'Unlimited.';
      }
    }
    final benefits = [
      for (final b in _benefits)
        if (b.text.text.trim().isNotEmpty) b.text.text.trim(),
    ];
    if (benefits.length > _maxBenefits) {
      e['benefits'] = 'Use 20 benefits or fewer.';
    } else if (benefits.any((b) => b.runes.length > 200)) {
      e['benefits'] = 'Keep each benefit to 200 characters or fewer.';
    }
    final priceError = _priceProblem();
    if (priceError != null) e['prices'] = priceError;
    return e;
  }

  /// A listings package priced per unit: the API sets its live-listing
  /// limit to the most units that can be bought.
  bool get _listingsPerUnit =>
      _category == 'LISTINGS' && _unit.text.trim().isNotEmpty;

  /// Whether [text] is a real day written YYYY-MM-DD.
  static bool _isDay(String text) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) return false;
    final d = DateTime.tryParse('${text}T00:00:00Z');
    return d != null && d.toIso8601String().startsWith(text);
  }

  String? _priceProblem() {
    final seen = <String>{};
    var any = false;
    for (final row in _prices) {
      final entries = [
        for (final period in row.periods)
          (
            row.of(period).amount.text.trim(),
            row.of(period).founding.text.trim(),
            planPeriodWord(period),
          ),
      ];
      if (entries.every((e) => e.$1.isEmpty && e.$2.isEmpty)) continue;
      final currency = row.currency;
      if (currency == null || currency.isEmpty) {
        return 'Choose the currency of each price.';
      }
      if (!seen.add(currency)) {
        return '$currency is listed twice. Use one row per currency.';
      }
      BigInt? minorOf(String amount) =>
          RegExp(r'^[0-9]+(\.[0-9]{1,2})?$').hasMatch(amount)
          ? toMinor(amount)
          : null;
      for (final (amount, founding, period) in entries) {
        if (amount.isEmpty) {
          if (founding.isNotEmpty) {
            return '$currency $period: enter the price before its founding '
                'price.';
          }
          continue;
        }
        final minor = minorOf(amount);
        if (minor == null || minor <= BigInt.zero) {
          return '$currency $period: enter an amount above 0 with at most '
              'two decimals, for example 30.00.';
        }
        any = true;
        if (founding.isEmpty) continue;
        final foundingMinor = minorOf(founding);
        if (foundingMinor == null ||
            foundingMinor <= BigInt.zero ||
            foundingMinor >= minor) {
          return '$currency $period founding price: enter an amount above 0 '
              'and below the price.';
        }
      }
    }
    if (!any) {
      return 'Enter at least one price: a quarterly or a yearly amount in '
          'one currency.';
    }
    return null;
  }

  Map<String, dynamic> _body() {
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'subscriber_kind': _kind,
      'eligible_roles': [
        for (final r in _roleChoices)
          if (_roles.contains(r)) r,
      ],
      'features': [
        for (final l in _limits)
          if (l.unlimited)
            {'code': l.code, 'limit': null}
          else if (l.text.text.trim().isNotEmpty)
            {'code': l.code, 'limit': int.parse(l.text.text.trim())},
      ],
      'benefits': [
        for (final b in _benefits)
          if (b.text.text.trim().isNotEmpty) b.text.text.trim(),
      ],
      'prices': [
        for (final row in _prices)
          for (final period in row.periods)
            if (row.of(period).amount.text.trim().isNotEmpty)
              PlanPrice(
                currency: row.currency!,
                period: period,
                amount: row.of(period).amount.text.trim(),
                foundingAmount: _orNull(row.of(period).founding.text),
              ).toJson(),
      ],
    };
    final sort = _sort.text.trim();
    if (sort.isNotEmpty) body['sort_order'] = int.parse(sort);
    // API 0.70.0. An empty code, unit or day clears it; 0 most units is no
    // upper limit. The units are sent only for a price per unit (the API
    // ignores them for a flat price).
    final unit = _unit.text.trim().toLowerCase();
    body['category'] = _category;
    body['code'] = _code.text.trim().toUpperCase();
    body['unit_label'] = unit;
    if (unit.isNotEmpty) {
      final min = _minUnits.text.trim();
      final max = _maxUnits.text.trim();
      body['min_units'] = min.isEmpty ? 1 : int.parse(min);
      body['max_units'] = max.isEmpty ? 0 : int.parse(max);
    }
    body['offer_ends_on'] = _offerEnds.text.trim();
    // The listing package code follows the package (API 0.63.0): it is
    // never sent, so the API keeps or makes it.
    return body;
  }

  bool _hasError(String anchor) => switch (anchor) {
    'top' => _notice?.tone == Tone.danger,
    'features' => _errors.keys.any(
      (k) => k.startsWith('limit:') || k == 'features',
    ),
    _ => _errors.containsKey(anchor),
  };

  void _focusFirstError() {
    for (final entry in _anchors.entries) {
      final target = entry.value.currentContext;
      if (_hasError(entry.key) && target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 200),
        );
        return;
      }
    }
  }

  Future<void> _save() async {
    final errors = _validate();
    setState(() {
      _errors = errors;
      _notice = null;
    });
    if (errors.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusFirstError());
      return;
    }
    setState(() => _saving = true);
    final repo = PlansAdmin(adminApi(context));
    final navigator = Navigator.of(context);
    try {
      if (_isNew) {
        final saved = await repo.create(_body());
        if (!mounted) return;
        _replaceWith(navigator, AdminPlanScreen(id: saved.id, created: true));
        return;
      }
      final saved = await repo.update(widget.id!, _body());
      if (!mounted) return;
      setState(() {
        _saving = false;
        _plan = saved;
        _fill(saved);
        _notice = done('The package was saved.');
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      final fields = <String, String>{};
      final others = <String>[];
      f.fields.forEach((key, message) {
        final name = key.split(RegExp(r'[.\[]')).first;
        final label = planFieldLabels[name];
        if (label == null) {
          others.add(message);
        } else {
          fields.putIfAbsent(name, () => fieldText(label, message));
        }
      });
      setState(() {
        _saving = false;
        _errors = fields;
        _notice = fields.isEmpty || others.isNotEmpty
            ? failed(
                others.isNotEmpty ? others.join(' ') : planActionMessage(f),
                detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
              )
            : null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusFirstError());
    }
  }

  Future<void> _retire() async {
    final repo = PlansAdmin(adminApi(context));
    await showReasonDialog(
      context,
      title: 'Retire this package?',
      body:
          'It will no longer be offered, requested or renewed. Subscriptions '
          'already taken run to their end. Packages are never deleted, and '
          'a retired package cannot be offered again.',
      confirmLabel: 'Yes, retire it',
      busyLabel: 'Retiring…',
      cancelLabel: 'Keep it',
      danger: true,
      onConfirm: (_) async {
        try {
          final plan = await repo.retire(widget.id!);
          if (mounted) {
            setState(() {
              _plan = plan;
              _fill(plan);
            });
          }
          return null;
        } on ApiFailure catch (f) {
          if (f.code == 'PLAN_RETIRED') return null;
          return DialogProblem(planActionMessage(f));
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _isNew ? 'New pricing package' : 'Pricing package';
    if (_isNew && !_manage) {
      return AdminPageFrame(
        title: title,
        children: const [
          RoleNoAccess(
            what: 'new packages',
            roles: AdminRoles.subscriptionManage,
          ),
        ],
      );
    }
    if (!adminMay(context, AdminRoles.subscriptionRead)) {
      return AdminPageFrame(
        title: title,
        children: const [
          RoleNoAccess(
            what: 'the pricing packages',
            roles: AdminRoles.subscriptionRead,
          ),
        ],
      );
    }
    return AdminPageFrame(title: title, children: _content());
  }

  List<Widget> _content() {
    if (_loading) return const [LoadingBlock('Loading the package')];
    if (_notFound) {
      return [
        EmptyBlock(
          'We could not find that package',
          actionLabel: 'Back to the packages',
          onAction: () => Navigator.of(context).maybePop(),
        ),
      ];
    }
    if (_error != null) return [LoadError(_error!, onRetry: _load)];
    final plan = _plan;
    final readOnly = _readOnly;
    final text = Theme.of(context).textTheme;
    final notice = _notice;
    return [
      SizedBox(key: _anchors['top']),
      if (plan != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x2),
          child: Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ToneBadge(
                planStatusLabel(plan.status),
                tone: plan.retired ? Tone.warning : Tone.success,
              ),
              if (plan.updatedAt.isNotEmpty)
                MetaText('Updated ${formatWhen(plan.updatedAt)}'),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: Space.x3),
        child: Semantics(
          header: true,
          child: Text(
            plan == null ? 'New package' : plan.name,
            style: text.headlineSmall,
          ),
        ),
      ),
      if (notice != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            notice.message,
            tone: notice.tone,
            detail: notice.detail,
            key: const Key('plan-notice'),
          ),
        ),
      if (plan != null && plan.retired)
        const Padding(
          padding: EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            'This package is retired.',
            tone: Tone.info,
            detail:
                'It is no longer offered, requested or renewed, and it cannot '
                'be changed. Subscriptions already taken run to their end.',
          ),
        )
      else if (plan != null)
        const Padding(
          padding: EdgeInsets.only(bottom: Space.x3),
          child: MetaText(
            'Changes apply to new requests and renewals. Subscriptions '
            'already requested keep the name, period and amount they were '
            'invoiced with.',
          ),
        ),
      if (!_manage)
        const Padding(
          padding: EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            'Read-only. Super Administrators, Finance Administrators and '
            'Platform Administrators change packages.',
            tone: Tone.info,
          ),
        ),
      _mainCard(readOnly),
      _unitsCard(readOnly),
      _rolesCard(readOnly),
      _limitsCard(readOnly),
      _benefitsCard(readOnly),
      _pricesCard(readOnly),
      if (!readOnly) _buttons(plan),
    ];
  }

  Widget _gap(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: child,
  );

  Widget _text({
    required String field,
    required TextEditingController controller,
    required String label,
    required bool readOnly,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.none,
  }) => _gap(
    KeyedSubtree(
      key: _anchors[field],
      child: TextField(
        key: Key('plan-$field'),
        controller: controller,
        enabled: !readOnly,
        minLines: maxLines > 1 ? 2 : 1,
        maxLines: maxLines,
        keyboardType: keyboard,
        textCapitalization: caps,
        decoration: InputDecoration(
          labelText: label,
          helperText: hint,
          helperMaxLines: 5,
          errorText: _errors[field],
          errorMaxLines: 4,
        ),
      ),
    ),
  );

  Widget _errorLine(String message) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x2),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _mainCard(bool readOnly) => AdminSection(
    title: 'The package',
    children: [
      _text(
        field: 'name',
        controller: _name,
        label: 'Name',
        readOnly: readOnly,
      ),
      _text(
        field: 'description',
        controller: _description,
        label: 'Description',
        hint: 'Shown to agencies and professionals choosing a package.',
        maxLines: 6,
        readOnly: readOnly,
      ),
      _gap(
        KeyedSubtree(
          key: _anchors['subscriber_kind'],
          child: SearchableSelectField<String>(
            key: Key('plan-kind-$_formVersion'),
            label: 'Who takes it',
            enabled: !readOnly,
            value: _kind,
            options: const [
              SelectOption('INDIVIDUAL', 'For a person'),
              SelectOption(
                'ORGANISATION',
                'For an organisation (its principal takes it)',
              ),
              SelectOption('ANY', 'For a person or an organisation'),
            ],
            onChanged: (v) => setState(() => _kind = v ?? 'INDIVIDUAL'),
          ),
        ),
      ),
      if (_errors['subscriber_kind'] != null)
        _errorLine(_errors['subscriber_kind']!),
      _gap(
        KeyedSubtree(
          key: _anchors['category'],
          child: SearchableSelectField<String>(
            key: Key('plan-category-field-$_formVersion'),
            label: 'Category',
            enabled: !readOnly,
            value: _category,
            options: [
              for (final c in planCategoryLabels.entries)
                SelectOption(c.key, c.value),
              if (!planCategoryLabels.containsKey(_category))
                SelectOption(
                  _category,
                  planCategoryLabel(_category, _plan?.categoryLabel),
                ),
            ],
            onChanged: (v) => setState(() => _category = v ?? 'LISTINGS'),
          ),
        ),
      ),
      if (_errors['category'] != null) _errorLine(_errors['category']!),
      _text(
        field: 'code',
        controller: _code,
        label: 'Code (optional)',
        hint:
            'The stable name the fees schedule finds this package by, such '
            'as FOUNDING_AGENT. Leave it empty on a package made by hand.',
        caps: TextCapitalization.characters,
        readOnly: readOnly,
      ),
      _text(
        field: 'sort_order',
        controller: _sort,
        label: 'Sort order',
        hint: 'Lower numbers are listed first.',
        keyboard: const TextInputType.numberWithOptions(signed: true),
        readOnly: readOnly,
      ),
      if ((_plan?.packageCode ?? '').isNotEmpty)
        KeyedSubtree(
          key: _anchors['package_code'],
          child: MetaText(
            'The live-listing limit is enforced as listing package '
            '${_plan!.packageCode}, which follows this package '
            'automatically.',
            key: const Key('plan-package-code'),
          ),
        ),
      if (_errors['package_code'] != null) _errorLine(_errors['package_code']!),
    ],
  );

  Widget _unitsCard(bool readOnly) => AdminSection(
    title: 'Units and offer',
    children: [
      _text(
        field: 'unit_label',
        controller: _unit,
        label: 'Priced per (optional)',
        hint:
            'What each price is per, such as property, room or person. '
            'Leave it empty for a flat price. With a unit, the amount '
            'invoiced is the price times the quantity asked for.',
        readOnly: readOnly,
      ),
      _text(
        field: 'min_units',
        controller: _minUnits,
        label: 'Fewest units',
        hint: 'Used only with a unit. Empty means 1.',
        keyboard: TextInputType.number,
        readOnly: readOnly,
      ),
      _text(
        field: 'max_units',
        controller: _maxUnits,
        label: 'Most units',
        hint:
            'Used only with a unit. Empty means no upper limit. On a '
            'listings package this is also the live-listing limit.',
        keyboard: TextInputType.number,
        readOnly: readOnly,
      ),
      _text(
        field: 'offer_ends_on',
        controller: _offerEnds,
        label: 'Offer ends on (optional)',
        hint:
            'The last day the package can be taken, as year-month-day, for '
            'example 2026-12-30. After it the package is no longer listed.',
        keyboard: TextInputType.datetime,
        readOnly: readOnly,
      ),
    ],
  );

  String? _orNull(String text) => text.trim().isEmpty ? null : text.trim();

  Widget _amountField(
    String key,
    TextEditingController controller,
    String label,
    String hint,
    bool readOnly,
  ) => _gap(
    TextField(
      key: Key(key),
      controller: controller,
      enabled: !readOnly,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );

  Widget _rolesCard(bool readOnly) {
    final choices = _roleChoices;
    return KeyedSubtree(
      key: _anchors['eligible_roles'],
      child: AdminSection(
        title: 'Offered to',
        children: [
          const MetaText(
            'Only people whose role is approved can take the package.',
          ),
          const SizedBox(height: Space.x2),
          if (choices.isEmpty)
            const Text('No professional roles were sent by the API.'),
          for (final r in choices)
            CheckboxListTile(
              key: Key('plan-role-$r'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _roles.contains(r),
              title: Text(accountRoleLabel(r, _labels)),
              onChanged: readOnly
                  ? null
                  : (v) => setState(() {
                      if (v ?? false) {
                        _roles.add(r);
                      } else {
                        _roles.remove(r);
                      }
                    }),
            ),
          if (_errors['eligible_roles'] != null)
            _errorLine(_errors['eligible_roles']!),
        ],
      ),
    );
  }

  Widget _limitsCard(bool readOnly) => KeyedSubtree(
    key: _anchors['features'],
    child: AdminSection(
      title: 'Limits',
      children: [
        const MetaText(
          'Leave a limit empty to leave it out of the package. The live-'
          'listing limit is enforced; the others are shown to subscribers.',
        ),
        const SizedBox(height: Space.x3),
        for (final l in _limits) ...[
          TextField(
            key: Key('plan-limit-${l.code}'),
            controller: l.text,
            enabled: !readOnly && !l.unlimited,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Most ${l.label.toLowerCase()}',
              errorText: _errors['limit:${l.code}'],
              errorMaxLines: 4,
            ),
          ),
          CheckboxListTile(
            key: Key('plan-unlimited-${l.code}'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: l.unlimited,
            title: const Text('Unlimited'),
            onChanged: readOnly
                ? null
                : (v) => setState(() => l.unlimited = v ?? false),
          ),
          const SizedBox(height: Space.x2),
        ],
        if (_errors['features'] != null) _errorLine(_errors['features']!),
      ],
    ),
  );

  Widget _benefitsCard(bool readOnly) => KeyedSubtree(
    key: _anchors['benefits'],
    child: AdminSection(
      title: 'Benefits',
      children: [
        const MetaText(
          'Short lines shown with the package, up to 20. Empty lines are '
          'left out.',
        ),
        const SizedBox(height: Space.x3),
        if (_benefits.isEmpty) _gap(const Text('No benefits listed.')),
        for (final (i, b) in _benefits.indexed)
          _gap(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: Key('plan-benefit-${b.id}'),
                    controller: b.text,
                    enabled: !readOnly,
                    decoration: InputDecoration(labelText: 'Benefit ${i + 1}'),
                  ),
                ),
                if (!readOnly)
                  IconButton(
                    key: Key('plan-benefit-remove-${b.id}'),
                    tooltip: 'Remove benefit ${i + 1}',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() {
                      _benefits.remove(b);
                      _later(b.text.dispose);
                    }),
                  ),
              ],
            ),
          ),
        if (_errors['benefits'] != null) _errorLine(_errors['benefits']!),
        if (!readOnly && _benefits.length < _maxBenefits)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('plan-add-benefit'),
              onPressed: () =>
                  setState(() => _benefits.add(_BenefitRow(_nextId++, ''))),
              icon: const Icon(Icons.add),
              label: const Text('Add a benefit'),
            ),
          ),
      ],
    ),
  );

  Widget _pricesCard(bool readOnly) => KeyedSubtree(
    key: _anchors['prices'],
    child: AdminSection(
      title: 'Prices',
      children: [
        const MetaText(
          'One row per currency, with a price for each period the package '
          'is sold for: one-off, 1 or 2 weeks, 1, 2 or 3 months, or a year. '
          'A period may be left empty, but the package needs at least one '
          'price. A country with no price in its own currency is '
          'invoiced the US dollar price. A founding price is what the first '
          'subscribers pay while the founding offer is on; it must be below '
          'the price.',
        ),
        const SizedBox(height: Space.x3),
        for (final row in _prices) _priceRow(row, readOnly),
        if (_errors['prices'] != null) _errorLine(_errors['prices']!),
        if (!readOnly)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('plan-add-price'),
              onPressed: () =>
                  setState(() => _prices.add(_PriceRow(_nextId++, null))),
              icon: const Icon(Icons.add),
              label: const Text('Add a currency'),
            ),
          ),
      ],
    ),
  );

  /// Offers the periods [row] has no fields for yet, and adds the one
  /// picked.
  Future<void> _addPeriod(_PriceRow row) async {
    final picked = await showSelectSheet<String>(
      context,
      title: 'Add a period',
      options: [
        for (final p in planPeriods)
          if (!row.periods.contains(p)) SelectOption(p, planPeriodLabel(p)),
      ],
    );
    if (picked != null && mounted) setState(() => row.of(picked));
  }

  Widget _priceRow(_PriceRow row, bool readOnly) {
    final options = [
      ..._currencies,
      if (row.currency != null &&
          !_currencies.any((o) => o.value == row.currency))
        SelectOption(row.currency!, row.currency!),
    ];
    return Container(
      key: Key('plan-price-${row.id}'),
      margin: const EdgeInsets.only(bottom: Space.x3),
      padding: const EdgeInsets.all(Space.x3),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _gap(
            SearchableSelectField<String>(
              key: Key('plan-price-currency-${row.id}-$_formVersion'),
              label: 'Currency',
              enabled: !readOnly,
              value: row.currency,
              options: options,
              onChanged: (v) => setState(() => row.currency = v),
            ),
          ),
          for (final period in row.periods) ...[
            _amountField(
              'plan-price-${period.toLowerCase()}-${row.id}',
              row.of(period).amount,
              planPeriodLabel(period),
              period == 'YEARLY' ? '949.00' : '249.00',
              readOnly,
            ),
            _amountField(
              'plan-price-founding-${period.toLowerCase()}-${row.id}',
              row.of(period).founding,
              'Founding ${planPeriodWord(period)} (optional)',
              period == 'YEARLY' ? '759.00' : '199.00',
              readOnly,
            ),
          ],
          if (!readOnly && planPeriods.any((p) => !row.periods.contains(p)))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: Key('plan-price-add-period-${row.id}'),
                onPressed: () => _addPeriod(row),
                icon: const Icon(Icons.add),
                label: const Text('Add another period'),
              ),
            ),
          if (!readOnly && _prices.length > 1)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: Key('plan-price-remove-${row.id}'),
                onPressed: () => setState(() {
                  _prices.remove(row);
                  _later(row.dispose);
                }),
                child: const Text('Remove'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buttons(SubscriptionPlan? plan) => Wrap(
    spacing: Space.x2,
    runSpacing: Space.x2,
    children: [
      FilledButton(
        key: const Key('plan-save'),
        onPressed: _saving ? null : _save,
        child: Text(
          _saving
              ? 'Saving…'
              : plan == null
              ? 'Create the package'
              : 'Save changes',
        ),
      ),
      OutlinedButton(
        key: const Key('plan-cancel'),
        onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
        child: const Text('Cancel'),
      ),
      if (plan != null)
        DangerButton(
          key: const Key('plan-retire'),
          label: 'Retire the package',
          onPressed: _saving ? null : _retire,
        ),
    ],
  );
}

/// The founding offer (API 0.63.0): whether founding prices are offered, to
/// how many subscribers, and for how long a subscriber keeps the founding
/// price. Everyone who reads the packages sees it; Super and Finance
/// Administrators change it. The API counts the places.
class FoundingOfferCard extends StatefulWidget {
  const FoundingOfferCard({super.key, required this.canEdit});

  final bool canEdit;

  @override
  State<FoundingOfferCard> createState() => _FoundingOfferCardState();
}

class _FoundingOfferCardState extends State<FoundingOfferCard> {
  FoundingOffer? _offer;
  Object? _error;
  bool _started = false;
  bool _enabled = false;
  bool _saving = false;
  final _places = TextEditingController();
  final _months = TextEditingController();
  Map<String, String> _errors = {};
  Outcome? _notice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  void dispose() {
    _places.dispose();
    _months.dispose();
    super.dispose();
  }

  void _show(FoundingOffer offer) {
    _offer = offer;
    _enabled = offer.enabled;
    _places.text = '${offer.places}';
    _months.text = '${offer.lockMonths}';
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final offer = await PlansAdmin(adminApi(context)).founding();
      if (!mounted) return;
      setState(() => _show(offer));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    final places = _places.text.trim();
    final months = _months.text.trim();
    final errors = <String, String>{};
    final p = RegExp(r'^\d+$').hasMatch(places) ? int.tryParse(places) : null;
    if (p == null || p > 100000) {
      errors['places'] = 'Enter a whole number from 0 to 100,000.';
    }
    final m = RegExp(r'^\d+$').hasMatch(months) ? int.tryParse(months) : null;
    if (m == null || m < 1 || m > 120) {
      errors['lock_months'] = 'Enter a whole number of months from 1 to 120.';
    }
    setState(() {
      _errors = errors;
      _notice = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    try {
      final offer = await PlansAdmin(adminApi(context))
          .setFounding(enabled: _enabled, places: p!, lockMonths: m!);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _show(offer);
        _notice = done('The founding offer is saved.');
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        final fields = {
          for (final k in const ['places', 'lock_months'])
            if (f.fields[k] != null) k: f.fields[k]!,
        };
        _errors = fields;
        _notice = fields.isEmpty
            ? failed(
                planActionMessage(f),
                detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
              )
            : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    final readOnly = !widget.canEdit;
    final notice = _notice;
    return AdminSection(
      key: const Key('founding-offer'),
      title: 'Founding offer',
      children: [
        if (offer != null)
          Text(offer.summary, key: const Key('founding-summary')),
        const MetaText(
          "The first subscribers pay each package's founding price and keep "
          "it for a set time. Set a package's founding price beside its "
          'price, on the package itself.',
        ),
        const SizedBox(height: Space.x2),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (offer == null)
          const LoadingBlock('Loading the founding offer')
        else ...[
          CheckboxListTile(
            key: const Key('founding-enabled'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _enabled,
            title: const Text('Offer founding prices'),
            subtitle: const Text(
              'While this is on and places remain, a new subscriber is '
              'invoiced the founding price of the package they choose.',
            ),
            onChanged: readOnly
                ? null
                : (v) => setState(() => _enabled = v ?? false),
          ),
          const SizedBox(height: Space.x2),
          TextField(
            key: const Key('founding-places'),
            controller: _places,
            enabled: !readOnly,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Places',
              helperText: 'How many subscribers get the founding price.',
              helperMaxLines: 3,
              errorText: _errors['places'],
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: Space.x3),
          TextField(
            key: const Key('founding-months'),
            controller: _months,
            enabled: !readOnly,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Kept for (months)',
              helperText:
                  'From the first payment. Renewals in that time stay at the '
                  'founding price.',
              helperMaxLines: 3,
              errorText: _errors['lock_months'],
              errorMaxLines: 3,
            ),
          ),
          if (notice != null) ...[
            const SizedBox(height: Space.x3),
            Notice(
              notice.message,
              tone: notice.tone,
              detail: notice.detail,
              key: const Key('founding-notice'),
            ),
          ],
          if (!readOnly) ...[
            const SizedBox(height: Space.x3),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('founding-save'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save the founding offer'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
