import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_links.dart' show openAdminUser;
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'packages_data.dart';

const _what = 'the listing packages';

Widget _heading(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x2),
  child: Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  ),
);

/// Every listing package, grouped by country, and a search to reach one
/// account's package.
class AdminPackagesScreen extends StatefulWidget {
  const AdminPackagesScreen({super.key});

  @override
  State<AdminPackagesScreen> createState() => _AdminPackagesScreenState();
}

class _AdminPackagesScreenState extends State<AdminPackagesScreen> {
  AdminPackages? _data;
  Object? _error;
  String? _market;
  String? _status;

  String? _query;
  List<AccountMatch>? _found;
  Object? _findError;
  bool _finding = false;

  PackagesAdmin get _repo => PackagesAdmin(adminApi(context));

  @override
  void initState() {
    super.initState();
    packagesChanged.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && adminMay(context, AdminRoles.package)) _load();
    });
  }

  @override
  void dispose() {
    packagesChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _error = null);
    try {
      final data = await _repo.list();
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _find(String q) async {
    if (q.isEmpty) return;
    setState(() {
      _query = q;
      _finding = true;
      _findError = null;
    });
    try {
      final found = await _repo.findAccounts(q);
      if (mounted) setState(() => _found = found);
    } catch (e) {
      if (mounted) setState(() => _findError = e);
    }
    if (mounted) setState(() => _finding = false);
  }

  void _new() => pushAdmin(context, AdminPackageScreen(market: _market));

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.package)) {
      return const AdminPageFrame(
        title: 'Package overrides',
        children: [RoleNoAccess(what: _what, roles: AdminRoles.package)],
      );
    }
    final data = _data;
    return AdminPageFrame(
      title: 'Package overrides',
      onRefresh: _load,
      children: [
        const AdminIntro(
          'Package overrides',
          'The listing packages that enforce how many listings an account '
              'may have live at once, per country. Those made from a pricing '
              'package follow it and are changed there. Here you give one '
              'account a different package from the one it pays for.',
        ),
        if (data?.markets != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Text(
              'You manage the packages of: '
              '${data!.markets!.isEmpty ? 'no countries' : data.markets!.join(', ')}.',
              key: const Key('package-scope'),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('new-package'),
            onPressed: _new,
            icon: const Icon(Icons.add),
            label: const Text('New package'),
          ),
        ),
        const SizedBox(height: Space.x4),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (data == null)
          const LoadingBlock('Loading the packages')
        else
          ..._list(data),
        const SizedBox(height: Space.x4),
        _assignSection(),
      ],
    );
  }

  List<Widget> _list(AdminPackages data) {
    if (data.items.isEmpty) {
      return [
        EmptyBlock(
          'No packages yet',
          body: 'A country with no packages has no listing limit.',
          actionLabel: 'Create a package',
          onAction: _new,
        ),
      ];
    }
    final countries = <String, PackageMarket>{};
    for (final p in data.items) {
      countries.putIfAbsent(p.market.code, () => p.market);
    }
    final countryList = countries.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final inCountry = [
      for (final p in data.items)
        if (_market == null || p.market.code == _market) p,
    ];
    final active = inCountry.where((p) => p.active).length;
    final shown = [
      for (final p in inCountry)
        if (_status == null ||
            (_status == 'active' && p.active) ||
            (_status == 'inactive' && !p.active))
          p,
    ];
    final groups = <String, List<ListingPackage>>{};
    for (final p in shown) {
      groups.putIfAbsent(p.market.code, () => []).add(p);
    }
    return [
      SearchableSelectField<String>(
        key: Key('package-country-filter-${_market ?? 'all'}'),
        label: 'Country',
        anyLabel: 'Every country',
        value: _market,
        options: [
          for (final c in countryList)
            SelectOption(c.code, c.name, keywords: c.code),
        ],
        onChanged: (v) => setState(() => _market = v),
      ),
      const SizedBox(height: Space.x3),
      ChipBar<String?>(
        label: 'Package status',
        keyPrefix: 'package-status',
        selected: _status,
        onSelected: (v) => setState(() => _status = v),
        choices: [
          (value: null, label: 'All (${inCountry.length})'),
          (value: 'active', label: 'Active ($active)'),
          (value: 'inactive', label: 'Inactive (${inCountry.length - active})'),
        ],
      ),
      if (shown.isEmpty)
        EmptyBlock(
          'No packages match',
          actionLabel: 'Show every package',
          onAction: () => setState(() {
            _market = null;
            _status = null;
          }),
        ),
      for (final entry in groups.entries) ...[
        _heading(
          context,
          '${entry.value.first.market.name} (${entry.key}, prices in '
          '${entry.value.first.market.currency})',
        ),
        if (!data.items.any((p) => p.market.code == entry.key && p.isDefault))
          Padding(
            key: Key('no-default-${entry.key}'),
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: const Notice(
              'No default package: accounts without a package are not '
              'limited here.',
              tone: Tone.warning,
            ),
          ),
        for (final p in entry.value) _row(p),
      ],
    ];
  }

  Widget _row(ListingPackage p) {
    void open() => pushAdmin(context, AdminPackageScreen(id: p.id));
    return AdminRow(
      key: Key('package-${p.id}'),
      title: p.name,
      onTap: open,
      badges: [
        if (p.isDefault) const ToneBadge('Default', tone: Tone.primary),
        p.active
            ? const ToneBadge('Active', tone: Tone.success)
            : const ToneBadge('Inactive'),
      ],
      lines: [
        MetaText(p.code),
        Text(
          '${packageLimitText(p.listingLimit, unlimited: p.unlimited)} · '
          '${plural(p.currentAssignments, 'account assigned', 'accounts assigned')}',
        ),
        Text(
          p.prices.isEmpty
              ? 'No prices yet'
              : [
                  for (final price in p.prices)
                    '${priceWithTerm(price)}${price.sample ? ' (sample)' : ''}',
                ].join(' · '),
        ),
      ],
      trailing: OutlinedButton(
        key: Key('package-open-${p.id}'),
        onPressed: open,
        child: Text(p.canEdit ? 'Edit' : 'View'),
      ),
    );
  }

  Widget _assignSection() {
    final mayFind = adminMay(context, AdminRoles.userRead);
    return AdminSection(
      title: 'Assign a package to an account',
      children: [
        if (!mayFind)
          const Text(
            'To assign a package, open the listing under review and follow '
            '“Their package and history”, or ask a Platform Administrator to '
            'find the account.',
            key: Key('assign-no-search'),
          )
        else ...[
          const Text(
            'Find the person who lists (a direct owner) or a member of the '
            'organisation. Their account page links to the package of their '
            'own listings and of each organisation they belong to.',
          ),
          const SizedBox(height: Space.x3),
          SearchBox(
            label: 'Name or email',
            buttonLabel: 'Find',
            fieldKey: const Key('account-search'),
            onSearch: _find,
          ),
          if (_finding)
            const LoadingBlock('Finding accounts')
          else if (_findError != null)
            LoadError(_findError!, onRetry: () => _find(_query ?? ''))
          else if (_found != null && _found!.isEmpty)
            Text('No account matches “$_query”.', key: const Key('no-account'))
          else if (_found != null)
            for (final a in _found!)
              AdminRow(
                key: Key('account-${a.id}'),
                title: a.name,
                lines: [if (a.email.isNotEmpty) MetaText(a.email)],
                trailing: OutlinedButton(
                  key: Key('account-packages-${a.id}'),
                  onPressed: () => openAdminUser(context, a.id),
                  child: const Text('Packages'),
                ),
              ),
        ],
      ],
    );
  }
}

/// One listing package: create, edit, or view when it is in a country the
/// administrator does not manage.
class AdminPackageScreen extends StatefulWidget {
  const AdminPackageScreen({
    super.key,
    this.id,
    this.market,
    this.created = false,
  });

  /// Null: a new package.
  final String? id;

  /// The country a new package starts in.
  final String? market;

  /// Just created: says so above the form.
  final bool created;

  @override
  State<AdminPackageScreen> createState() => _AdminPackageScreenState();
}

class _AdminPackageScreenState extends State<AdminPackageScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _limit = TextEditingController();
  final _sort = TextEditingController(text: '100');
  final _description = TextEditingController();
  final _prices = {
    for (final t in billingTerms) t.code: TextEditingController(),
  };
  bool _active = true;
  bool _default = false;
  String? _market;

  bool _loading = true;
  Object? _error;
  bool _missing = false;
  ListingPackage? _package;
  AdminPackages? _scope;
  List<Country> _countries = const [];

  bool _busy = false;
  Map<String, String> _errors = {};
  Outcome? _outcome;

  bool get _isNew => widget.id == null;
  PackagesAdmin get _repo => PackagesAdmin(adminApi(context));

  @override
  void initState() {
    super.initState();
    if (widget.created) _outcome = done('The package was created.');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && adminMay(context, AdminRoles.package)) _load();
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _code, _limit, _sort, _description]) {
      c.dispose();
    }
    for (final c in _prices.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _missing = false;
    });
    final api = adminApi(context);
    Future<AdminPackages?> scope() async {
      try {
        return await _repo.list();
      } catch (_) {
        return null;
      }
    }

    try {
      if (_isNew) {
        final results = await Future.wait<Object?>([
          scope(),
          adminCountries(api),
        ]);
        if (!mounted) return;
        _scope = results[0] as AdminPackages?;
        _countries = [
          for (final c in results[1] as List<Country>)
            if (_scope?.manages(c.code) ?? true) c,
        ];
        if (widget.market != null &&
            _countries.any((c) => c.code == widget.market)) {
          _market = widget.market;
        } else if (_countries.length == 1) {
          _market = _countries.single.code;
        }
      } else {
        final results = await Future.wait<Object?>([
          _repo.get(widget.id!),
          scope(),
        ]);
        if (!mounted) return;
        _scope = results[1] as AdminPackages?;
        _fill(results[0] as ListingPackage);
      }
      setState(() => _loading = false);
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (f.status == 404) {
          _missing = true;
        } else {
          _error = f;
        }
      });
    }
  }

  void _fill(ListingPackage p) {
    _package = p;
    _name.text = p.name;
    _code.text = p.code;
    _limit.text = '${p.listingLimit}';
    _sort.text = '${p.sort}';
    _description.text = p.description;
    _active = p.active;
    _default = p.isDefault;
    _market = p.market.code;
    for (final t in billingTerms) {
      _prices[t.code]!.text = p.priceFor(t.code)?.amount ?? '';
    }
  }

  String get _currency {
    final p = _package;
    if (p != null) return p.market.currency;
    for (final c in _countries) {
      if (c.code == _market) return c.currency;
    }
    return '';
  }

  int get _decimals {
    final p = _package;
    if (p != null) return p.market.minorUnit;
    for (final other in _scope?.items ?? const <ListingPackage>[]) {
      if (other.market.code == _market) return other.market.minorUnit;
    }
    return _currency.isEmpty ? 2 : currencyDecimals(_currency);
  }

  bool get _readOnly => _package != null && !_package!.canEdit;

  Map<String, String> _check() {
    final e = <String, String>{};
    final name = _name.text.trim();
    if (name.isEmpty) {
      e['name'] = 'Enter the package name.';
    } else if (name.runes.length > 80) {
      e['name'] = 'Keep the name to 80 characters or fewer.';
    }
    if (_isNew) {
      final code = _code.text.trim();
      if (code.isEmpty) {
        e['code'] = 'Enter a code, such as STARTER.';
      } else if (!RegExp(r'^[A-Z][A-Z0-9_]{1,31}$').hasMatch(code)) {
        e['code'] =
            'Use 2 to 32 capital letters, digits or underscores, starting '
            'with a letter.';
      }
      if (_market == null) e['country'] = 'Choose the country.';
    }
    final limitText = _limit.text.trim();
    if (!RegExp(r'^\d{1,6}$').hasMatch(limitText) ||
        int.parse(limitText) > 100000) {
      e['limit'] = 'Enter a whole number from 0 to 100000.';
    }
    final sortText = _sort.text.trim();
    if (!RegExp(r'^\d{1,5}$').hasMatch(sortText) ||
        int.parse(sortText) > 10000) {
      e['sort'] = 'Enter a whole number from 0 to 10000.';
    }
    if (_description.text.trim().runes.length > 1000) {
      e['description'] = 'Keep the description to 1000 characters or fewer.';
    }
    if (_default && !_active) {
      e['default'] = 'Only an active package can be the default.';
    }
    for (final t in billingTerms) {
      final problem = priceProblem(
        _prices[t.code]!.text,
        _currency.isEmpty ? 'The currency' : _currency,
        _decimals,
      );
      if (problem != null) e[t.code] = problem;
    }
    return e;
  }

  void _showErrors(Map<String, String> errors) {
    setState(() => _errors = errors);
    _form.currentState?.validate();
  }

  Future<void> _save() async {
    setState(() => _outcome = null);
    final errors = _check();
    _showErrors(errors);
    if (errors.isNotEmpty) return;
    final terms = [
      for (final t in billingTerms)
        if (cleanPrice(_prices[t.code]!.text).isNotEmpty) t.code,
    ];
    final body = <String, dynamic>{
      if (_isNew) 'code': _code.text.trim(),
      if (_isNew) 'market_code': _market,
      'name': _name.text.trim(),
      'listing_limit': int.parse(_limit.text.trim()),
      'description': _description.text.trim(),
      'active': _active,
      'is_default': _default,
      'sort': int.parse(_sort.text.trim()),
      'prices': [
        for (final term in terms)
          {'billing_term': term, 'amount': cleanPrice(_prices[term]!.text)},
      ],
    };
    setState(() => _busy = true);
    try {
      if (_isNew) {
        final saved = await _repo.create(body);
        packagesChanged.value++;
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => AdminPackageScreen(id: saved.id, created: true),
          ),
        );
        return;
      }
      final saved = await _repo.update(widget.id!, body);
      packagesChanged.value++;
      if (!mounted) return;
      setState(() {
        _fill(saved);
        _busy = false;
        _outcome = done('The package was saved.');
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      final fields = _fieldErrors(f, terms);
      setState(() {
        _busy = false;
        if (fields.isEmpty) {
          _outcome = failed(
            packageErrorText(f),
            detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
          );
        }
      });
      if (fields.isNotEmpty) _showErrors(fields);
    }
  }

  Map<String, String> _fieldErrors(ApiFailure f, List<String> terms) {
    final e = <String, String>{};
    if (f.code == 'PACKAGE_CODE_TAKEN') {
      e['code'] = packageMessage['PACKAGE_CODE_TAKEN']!;
    }
    const labels = {
      'name': ('name', 'Name'),
      'code': ('code', 'Code'),
      'market_code': ('country', 'Country'),
      'listing_limit': ('limit', 'Listing limit'),
      'description': ('description', 'Description'),
      'is_default': ('default', 'Default'),
      'active': ('default', 'Active'),
      'sort': ('sort', 'Sort order'),
      'prices': ('prices', 'Prices'),
    };
    for (final entry in f.fields.entries) {
      final price = RegExp(r'^prices\[(\d+)\]').firstMatch(entry.key);
      if (price != null) {
        final i = int.parse(price[1]!);
        final term = i < terms.length ? terms[i] : 'prices';
        e[term] = fieldText('The price', entry.value);
        continue;
      }
      final target = labels[entry.key];
      if (target != null) e[target.$1] = fieldText(target.$2, entry.value);
    }
    return e;
  }

  Future<void> _delete() async {
    final p = _package!;
    final deleted = await showReasonDialog(
      context,
      title: 'Delete this package?',
      body: p.name,
      after:
          'The package and its prices are removed for good. This cannot be '
          'undone.',
      confirmLabel: 'Yes, delete it',
      busyLabel: 'Deleting…',
      danger: true,
      onConfirm: (_) async {
        try {
          await _repo.delete(p.id);
          return null;
        } on ApiFailure catch (f) {
          final times = (f.details['assignments'] as num?)?.toInt();
          if (f.code == 'PACKAGE_IN_USE' && times != null) {
            return DialogProblem(
              'This package has been assigned '
              '${times == 1 ? 'once' : '$times times'}, so it cannot be '
              'deleted. Deactivate it instead.',
            );
          }
          return DialogProblem(packageErrorText(f));
        }
      },
    );
    if (!deleted || !mounted) return;
    packagesChanged.value++;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final title = _isNew ? 'New listing package' : 'Listing package';
    if (!adminMay(context, AdminRoles.package)) {
      return AdminPageFrame(
        title: title,
        children: const [RoleNoAccess(what: _what, roles: AdminRoles.package)],
      );
    }
    if (_loading) {
      return AdminPageFrame(
        title: title,
        children: const [LoadingBlock('Loading the package')],
      );
    }
    if (_missing) {
      return AdminPageFrame(
        title: title,
        children: [
          EmptyBlock(
            'We could not find that package',
            body:
                'It may have been deleted, or it is in a country you do not '
                'manage.',
            actionLabel: 'Back to listing packages',
            onAction: () => Navigator.of(context).maybePop(),
          ),
        ],
      );
    }
    if (_error != null) {
      return AdminPageFrame(
        title: title,
        children: [LoadError(_error!, onRetry: _load)],
      );
    }
    final p = _package;
    final text = Theme.of(context).textTheme;
    return AdminPageFrame(
      title: title,
      children: [
        if (p != null) ...[
          Wrap(
            spacing: Space.x1,
            runSpacing: Space.x1,
            children: [
              if (p.isDefault) const ToneBadge('Default', tone: Tone.primary),
              p.active
                  ? const ToneBadge('Active', tone: Tone.success)
                  : const ToneBadge('Inactive'),
            ],
          ),
          const SizedBox(height: Space.x2),
          MetaText(
            '${p.market.name} · ${p.code} · updated ${formatWhen(p.updatedAt)}',
          ),
          const SizedBox(height: Space.x1),
        ],
        Semantics(
          header: true,
          child: Text(p?.name ?? 'New package', style: text.headlineSmall),
        ),
        const SizedBox(height: Space.x2),
        if (p != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Text(
              '${p.currentAssignments == 1 ? '1 account holds' : '${p.currentAssignments} accounts hold'}'
              ' this package today'
              '${p.isDefault ? ', and every account without a package of its own in this country uses it' : ''}'
              '. A new listing limit applies to them at once; listings '
              'already live stay live if the limit is lowered.',
              key: const Key('package-holders'),
            ),
          ),
        if (_readOnly)
          const Padding(
            padding: EdgeInsets.only(bottom: Space.x3),
            child: Notice(
              'Read-only: this package is in a country you do not manage.',
              tone: Tone.info,
            ),
          ),
        if (_outcome != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Notice(
              _outcome!.message,
              tone: _outcome!.tone,
              detail: _outcome!.detail,
            ),
          ),
        Form(key: _form, child: _fields(p)),
        if (p != null && p.canEdit) _deleteCard(p),
      ],
    );
  }

  Widget _fields(ListingPackage? p) {
    final enabled = !_readOnly && !_busy;
    final currency = _currency;
    final decimals = _decimals;
    InputDecoration deco(String label, String key, {String? helper}) =>
        InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 4,
          errorText: _errors[key],
          errorMaxLines: 4,
        );
    final unticking = p != null && p.isDefault && !_default;
    return AdminSection(
      title: 'Package',
      children: [
        TextField(
          key: const Key('package-name'),
          controller: _name,
          enabled: enabled,
          maxLength: 80,
          decoration: deco(
            'Name',
            'name',
            helper: 'Shown to advertisers and on the pricing page.',
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('package-code'),
          controller: _code,
          enabled: enabled && _isNew,
          maxLength: 32,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [_UpperCase()],
          decoration: deco(
            'Code',
            'code',
            helper: _isNew
                ? 'Capital letters, digits and underscores, such as STARTER. '
                      'It cannot be changed later.'
                : 'The code cannot be changed.',
          ),
        ),
        const SizedBox(height: Space.x3),
        if (_isNew)
          SearchableSelectField<String>(
            key: const Key('package-market'),
            label: 'Country',
            value: _market,
            enabled: enabled,
            helperText: currency.isEmpty
                ? "Prices are in the country's currency."
                : 'Prices are in $currency.',
            options: countryOptions(_countries),
            validator: (_) => _errors['country'],
            onChanged: (v) {
              _market = v;
              _showErrors({..._errors}..remove('country'));
            },
          )
        else
          LabelValue(
            'Country',
            '${p!.market.name} (${p.market.code})',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${p.market.name} (${p.market.code})'),
                const MetaText('The country cannot be changed.'),
              ],
            ),
          ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('package-limit'),
          controller: _limit,
          enabled: enabled,
          keyboardType: TextInputType.number,
          decoration: deco(
            'Listing limit',
            'limit',
            helper: 'Listings live at once. 0 means none can be published.',
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('package-sort'),
          controller: _sort,
          enabled: enabled,
          keyboardType: TextInputType.number,
          decoration: deco(
            'Sort order',
            'sort',
            helper: 'Lower numbers are listed first.',
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('package-description'),
          controller: _description,
          enabled: enabled,
          minLines: 2,
          maxLines: 5,
          maxLength: 1000,
          decoration: deco(
            'Description (optional)',
            'description',
            helper: 'Who it suits. Shown on the pricing page.',
          ),
        ),
        CheckboxListTile(
          key: const Key('package-active'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _active,
          onChanged: enabled
              ? (v) => setState(() => _active = v ?? false)
              : null,
          title: const Text('Active (offered, and can be assigned)'),
        ),
        CheckboxListTile(
          key: const Key('package-default'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _default,
          onChanged: enabled
              ? (v) => setState(() => _default = v ?? false)
              : null,
          title: const Text('Default package for this country'),
          subtitle: Text(
            unticking
                ? 'Without a default, accounts with no package of their own '
                      'are not limited in this country.'
                : 'Every account without a package of its own uses the '
                      'default. The previous default loses the flag.',
          ),
        ),
        if (_errors['default'] != null)
          Text(
            _errors['default']!,
            key: const Key('package-default-error'),
            style: TextStyle(color: context.colors.danger),
          ),
        const SizedBox(height: Space.x3),
        _heading(
          context,
          'Prices in ${currency.isEmpty ? "the country's currency" : currency}',
        ),
        Text(
          'Exact amounts with at most ${decimalPlaces(decimals)}. Leave a '
          'term empty when the package is not offered for it. Advertisers '
          'and the pricing page see exactly what is entered here.',
        ),
        if (_errors['prices'] != null)
          Text(
            _errors['prices']!,
            style: TextStyle(color: context.colors.danger),
          ),
        for (final t in billingTerms) ...[
          const SizedBox(height: Space.x3),
          TextField(
            key: Key('price-${t.code}'),
            controller: _prices[t.code],
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: deco(
              t.label,
              t.code,
              helper: p?.priceFor(t.code)?.sample ?? false
                  ? 'Sample price from the development data. Saving replaces '
                        'it.'
                  : null,
            ).copyWith(hintText: decimals == 0 ? '2500' : '25.00'),
          ),
        ],
        if (!_readOnly) ...[
          const SizedBox(height: Space.x4),
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              FilledButton(
                key: const Key('package-save'),
                onPressed: _busy ? null : _save,
                child: Text(
                  _busy
                      ? 'Saving…'
                      : (_isNew ? 'Create the package' : 'Save the package'),
                ),
              ),
              OutlinedButton(
                key: const Key('package-cancel'),
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).maybePop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _deleteCard(ListingPackage p) => AdminSection(
    title: 'Delete the package',
    children: [
      if (p.canDelete) ...[
        const Text('It has never been assigned, so it can be deleted.'),
        const SizedBox(height: Space.x3),
        Align(
          alignment: Alignment.centerLeft,
          child: DangerButton(
            key: const Key('package-delete'),
            label: 'Delete the package',
            onPressed: _delete,
          ),
        ),
      ] else
        Text(
          p.isDefault
              ? 'The default package cannot be deleted. Make another package '
                    'the default first.'
              : 'A package that has been assigned cannot be deleted. Untick '
                    'Active to stop offering it.',
          key: const Key('package-no-delete'),
        ),
    ],
  );
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// One organisation's listing package, or a direct owner's: usage per
/// country, the history and a form to assign a package.
class AdminAccountPackageScreen extends StatefulWidget {
  const AdminAccountPackageScreen({
    super.key,
    required this.id,
    required this.organisation,
  });

  final String id;

  /// An organisation; false: a direct owner (a user's own listings).
  final bool organisation;

  @override
  State<AdminAccountPackageScreen> createState() =>
      _AdminAccountPackageScreenState();
}

class _AdminAccountPackageScreenState extends State<AdminAccountPackageScreen> {
  AdminAccountPackage? _data;
  List<ListingPackage> _active = const [];
  Object? _error;
  bool _missing = false;
  Outcome? _outcome;

  final _note = TextEditingController();
  String? _packageId;
  String? _from;
  String? _until;
  Map<String, String> _errors = {};
  String? _assignError;
  bool _assigning = false;
  int _formRound = 0;
  final _form = GlobalKey<FormState>();

  PackagesAdmin get _repo => PackagesAdmin(adminApi(context));

  static String _today() => isoDay(DateTime.now().toUtc());

  @override
  void initState() {
    super.initState();
    _from = _today();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && adminMay(context, AdminRoles.package)) _load();
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _missing = false;
    });
    Future<List<ListingPackage>> active() async {
      try {
        return (await _repo.list(includeInactive: false)).items
            .where((p) => p.active)
            .toList();
      } catch (_) {
        return const [];
      }
    }

    try {
      final results = await Future.wait<Object>([
        _repo.account(widget.id, widget.organisation),
        active(),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0] as AdminAccountPackage;
        _active = results[1] as List<ListingPackage>;
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        if (f.status == 404) {
          _missing = true;
        } else {
          _error = f;
        }
      });
    }
  }

  Future<void> _end(MarketUsage u) async {
    String? message;
    final ended = await showReasonDialog(
      context,
      title: 'End the package in ${u.market.name}?',
      body:
          'The current package ends yesterday (or is cancelled if it started '
          'today), and any package scheduled to start later is cancelled. The '
          "account then uses the country's default package. Listings already "
          'live stay live.',
      reasonLabel: 'Note (optional)',
      reasonRequired: false,
      reasonMin: 0,
      reasonMax: 500,
      longReason: 'Keep the note to 500 characters or fewer.',
      confirmLabel: 'Yes, end it',
      busyLabel: 'Ending…',
      danger: true,
      onConfirm: (input) async {
        try {
          final usage = await _repo.end(
            widget.id,
            widget.organisation,
            marketCode: u.market.code,
            note: input.reason,
          );
          final now = usage.package;
          message = now == null || usage.basis == 'NONE'
              ? 'The package in ${u.market.name} was ended. No listing limit '
                    'applies there now.'
              : 'The package in ${u.market.name} was ended. The account now '
                    'uses ${now.name}.';
          return null;
        } on ApiFailure catch (f) {
          if (f.fields['note'] != null) {
            return DialogProblem(f.fields['note']!, field: 'reason');
          }
          return DialogProblem(packageErrorText(f));
        }
      },
    );
    if (!ended || !mounted) return;
    setState(() => _outcome = done(message!));
    await _load();
  }

  Future<void> _assign() async {
    final e = <String, String>{};
    final today = _today();
    if (_packageId == null) e['package'] = 'Choose the package.';
    if (_from != null && _from!.isNotEmpty) {
      if (parseDay(_from) == null) {
        e['from'] = 'Enter the start date as a date.';
      } else if (_from!.compareTo(today) < 0) {
        e['from'] = 'The start date cannot be in the past.';
      }
    }
    if (_until != null && _until!.isNotEmpty) {
      if (parseDay(_until) == null) {
        e['until'] = 'Enter the end date as a date.';
      } else if (_from != null && _until!.compareTo(_from!) < 0) {
        e['until'] = 'The end date must be on or after the start date.';
      }
    }
    if (_note.text.trim().runes.length > 500) {
      e['note'] = 'Keep the note to 500 characters or fewer.';
    }
    setState(() {
      _errors = e;
      _assignError = null;
      _outcome = null;
    });
    _form.currentState?.validate();
    if (e.isNotEmpty) return;
    setState(() => _assigning = true);
    try {
      final (assignment, usage) = await _repo.assign(
        widget.id,
        widget.organisation,
        packageId: _packageId!,
        startsOn: _from,
        endsOn: _until,
        note: _note.text.trim(),
      );
      if (!mounted) return;
      final dates = assignmentDates(
        assignment.startsOn,
        assignment.endsOn,
      ).replaceFirst('From ', 'from ');
      setState(() {
        _assigning = false;
        _outcome = done(
          '${assignment.package.name} was assigned in ${usage.market.name}, '
          '$dates.',
        );
        _packageId = null;
        _from = _today();
        _until = null;
        _note.clear();
        _formRound++;
      });
      await _load();
    } on ApiFailure catch (f) {
      if (!mounted) return;
      const keys = {
        'package_id': 'package',
        'starts_on': 'from',
        'ends_on': 'until',
        'note': 'note',
      };
      final fields = <String, String>{
        for (final entry in f.fields.entries)
          if (keys[entry.key] != null) keys[entry.key]!: entry.value,
      };
      setState(() {
        _assigning = false;
        _errors = fields;
        if (fields.isEmpty) _assignError = packageErrorText(f);
      });
      _form.currentState?.validate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.organisation
        ? 'Organisation package'
        : 'Direct owner package';
    if (!adminMay(context, AdminRoles.package)) {
      return AdminPageFrame(
        title: title,
        children: const [RoleNoAccess(what: _what, roles: AdminRoles.package)],
      );
    }
    if (_missing) {
      return AdminPageFrame(
        title: title,
        children: [
          EmptyBlock(
            widget.organisation
                ? 'We could not find that organisation'
                : 'We could not find that account',
            body: 'It may have been deleted.',
            actionLabel: 'Back to listing packages',
            onAction: () => Navigator.of(context).maybePop(),
          ),
        ],
      );
    }
    if (_error != null) {
      return AdminPageFrame(
        title: title,
        children: [LoadError(_error!, onRetry: _load)],
      );
    }
    final data = _data;
    if (data == null) {
      return AdminPageFrame(
        title: title,
        children: const [LoadingBlock('Loading the package')],
      );
    }
    final text = Theme.of(context).textTheme;
    return AdminPageFrame(
      title: title,
      onRefresh: _load,
      children: [
        MetaText(
          widget.organisation
              ? 'Organisation'
              : 'Direct owner (their own listings)',
        ),
        const SizedBox(height: Space.x1),
        Semantics(
          header: true,
          child: Text(data.accountName, style: text.headlineSmall),
        ),
        if (!widget.organisation)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('their-account'),
              onPressed: () => openAdminUser(context, widget.id),
              child: const Text('Their account'),
            ),
          ),
        const SizedBox(height: Space.x3),
        if (_outcome != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Notice(_outcome!.message, tone: _outcome!.tone),
          ),
        AdminSection(
          title: 'Package and usage',
          children: [
            if (data.markets.isEmpty)
              const Text(
                'No listings and no package in any country you manage.',
              ),
            for (final u in data.markets) _UsageCard(usage: u, onEnd: _end),
          ],
        ),
        AdminSection(
          title: 'History',
          children: [
            if (data.assignments.isEmpty)
              const Text(
                "No package has been assigned yet. The country's default "
                'applies.',
              ),
            for (final a in data.assignments) _historyRow(a),
          ],
        ),
        _assignCard(),
      ],
    );
  }

  Widget _historyRow(PackageAssignment a) {
    final (label, tone) =
        assignmentStatuses[a.status] ?? (a.status, Tone.neutral);
    return AdminRow(
      key: Key('assignment-${a.id}'),
      title: a.package.name,
      badges: [
        ToneBadge(label, tone: tone),
        if (a.source == 'INVOICE')
          const ToneBadge('From an invoice', tone: Tone.info),
      ],
      lines: [
        MetaText(a.marketCode),
        Text(assignmentDates(a.startsOn, a.endsOn)),
        MetaText(
          'Assigned by ${a.assignedBy} · ${formatWhen(a.createdAt)}'
          '${a.cancelledAt != null ? ' · cancelled ${formatWhen(a.cancelledAt)}' : ''}',
        ),
        if (a.note.isNotEmpty) Text(a.note),
      ],
    );
  }

  Widget _assignCard() {
    if (_active.isEmpty) {
      return AdminSection(
        title: 'Assign a package',
        children: [
          EmptyBlock(
            'There is no active package you can assign',
            actionLabel: 'Create a package',
            onAction: () => pushAdmin(context, const AdminPackageScreen()),
          ),
        ],
      );
    }
    final today = parseDay(_today())!;
    final from = parseDay(_from) ?? today;
    final sorted = [..._active]
      ..sort((a, b) => a.market.name.compareTo(b.market.name));
    final options = [
      for (final p in sorted)
        SelectOption(
          p.id,
          '${p.name} (${p.unlimited ? 'no limit' : plural(p.listingLimit, 'listing')}'
          '${p.isDefault ? ', default' : ''})',
          group: p.market.name,
          keywords: p.code,
        ),
    ];
    return AdminSection(
      title: 'Assign a package',
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SearchableSelectField<String>(
                key: Key('assign-package-$_formRound'),
                label: 'Package',
                value: _packageId,
                options: options,
                enabled: !_assigning,
                validator: (_) => _errors['package'],
                onChanged: (v) {
                  setState(() {
                    _packageId = v;
                    _errors = {..._errors}..remove('package');
                  });
                  _form.currentState?.validate();
                },
              ),
              const SizedBox(height: Space.x3),
              DayField(
                key: const Key('assign-from'),
                label: 'From',
                value: _from,
                first: DateTime(today.year, today.month, today.day),
                helper: 'Today or later (UTC dates).',
                error: _errors['from'],
                enabled: !_assigning,
                onChanged: (v) => setState(() => _from = v),
              ),
              const SizedBox(height: Space.x3),
              DayField(
                key: const Key('assign-until'),
                label: 'Until (optional)',
                value: _until,
                first: DateTime(from.year, from.month, from.day),
                helper: 'Inclusive. Empty: open-ended.',
                error: _errors['until'],
                clearable: true,
                enabled: !_assigning,
                onChanged: (v) => setState(() => _until = v),
              ),
              const SizedBox(height: Space.x3),
              TextField(
                key: const Key('assign-note'),
                controller: _note,
                enabled: !_assigning,
                maxLength: 500,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Note (optional)',
                  helperText:
                      'For administrators, such as the agreement it comes '
                      'from.',
                  helperMaxLines: 3,
                  errorText: _errors['note'],
                  errorMaxLines: 3,
                ),
              ),
              const SizedBox(height: Space.x2),
              const Text(
                'It replaces whatever package the account has in that '
                'country from the start date on. Listings already live stay '
                'live, even if the new limit is lower.',
              ),
              if (_assignError != null) ...[
                const SizedBox(height: Space.x3),
                Notice(_assignError!, tone: Tone.danger),
              ],
              const SizedBox(height: Space.x3),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: const Key('assign-submit'),
                  onPressed: _assigning ? null : _assign,
                  child: Text(_assigning ? 'Assigning…' : 'Assign the package'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({required this.usage, required this.onEnd});

  final MarketUsage usage;
  final ValueChanged<MarketUsage> onEnd;

  @override
  Widget build(BuildContext context) {
    final u = usage;
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final name = u.package?.name;
    final pkg = name == null ? 'their package' : 'the $name package';
    final limit = u.limit;
    final state = u.state;
    final color = switch (state) {
      'over' || 'full' => c.danger,
      'near' => c.warning,
      _ => c.success,
    };
    final grace = u.graceUntil == null
        ? ''
        : ' If nothing changes, that will be by ${formatDay(u.graceUntil)}.';
    final explanation = switch (state) {
      'full' =>
        'They are at the limit of $pkg. They can still submit listings, but '
            'new ones can only go live when a live listing is archived or '
            'expires.',
      'over' =>
        'They have more live listings than $pkg allows, because the limit '
            'was lowered or a package ended. The listings already live stay '
            'live until they expire or they archive them. New listings can '
            'go live once fewer than $limit are live.$grace',
      'near' => 'They are close to the limit of $pkg.',
      _ => null,
    };
    final (badge, tone) = switch (u.basis) {
      'ASSIGNED' => ('Assigned', Tone.primary),
      'DEFAULT' => ('The standard package in this country', Tone.neutral),
      _ => ('No package', Tone.neutral),
    };
    final assignment = u.assignment;
    final scheduled = u.scheduled;
    return Container(
      key: Key('usage-${u.market.code}'),
      margin: const EdgeInsets.only(bottom: Space.x3),
      padding: const EdgeInsets.all(Space.x3),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              '${u.market.name} · ${name == null ? 'No package' : '$name package'}',
              style: text.titleSmall,
            ),
          ),
          const SizedBox(height: Space.x1),
          Align(
            alignment: Alignment.centerLeft,
            child: ToneBadge(badge, tone: tone),
          ),
          const SizedBox(height: Space.x2),
          if (!u.limited || limit == null)
            Text(
              u.package?.unlimited ?? false
                  ? '${plural(u.used, 'active listing')}, no limit. The '
                        '$name package has no listing limit.'
                  : '${plural(u.used, 'active listing')}, no limit. No '
                        'listing limit applies in this country.',
            )
          else ...[
            Semantics(
              label: '${u.used} of $limit used',
              child: LinearProgressIndicator(
                value: limit == 0 ? 1 : (u.used / limit).clamp(0, 1),
                color: color,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: Space.x2),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Space.x3,
              children: [
                Text(
                  '${u.used} of $limit active '
                  '${limit == 1 ? 'listing' : 'listings'} used',
                ),
                Text(
                  u.used > limit
                      ? '${u.used - limit} over the limit'
                      : (u.used == limit
                            ? 'None left'
                            : '${limit - u.used} left'),
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            if (explanation != null) ...[
              const SizedBox(height: Space.x2),
              Text(explanation, style: TextStyle(color: color)),
            ],
          ],
          if (assignment != null) ...[
            const SizedBox(height: Space.x2),
            MetaText(assignmentDates(assignment.startsOn, assignment.endsOn)),
          ],
          if (scheduled != null) ...[
            const SizedBox(height: Space.x1),
            MetaText(
              'From ${formatUtcDay(scheduled.startsOn)}: '
              '${scheduled.package?.name ?? ''} '
              '(${packageLimitText(scheduled.package?.listingLimit ?? 0, unlimited: scheduled.package?.unlimited ?? false)}).',
            ),
          ],
          if (assignment != null || scheduled != null) ...[
            const SizedBox(height: Space.x2),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: Key('end-${u.market.code}'),
                onPressed: () => onEnd(u),
                child: const Text('End the package'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
