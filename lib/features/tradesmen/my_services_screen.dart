import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/searchable_select.dart';
import 'tradesmen_repository.dart';

/// The page's title, in the portal's menu and on the screen.
const myServicesTitle = 'List My Services in the Tradesmen Directory';

/// "List My Services in the Tradesmen Directory": opt in with the services
/// offered, change them, or opt out (`GET|PUT|DELETE
/// /v1/me/tradesman-listing`). The API decides who may.
class MyServicesScreen extends StatefulWidget {
  const MyServicesScreen({super.key});

  @override
  State<MyServicesScreen> createState() => _MyServicesScreenState();
}

class _MyServicesScreenState extends State<MyServicesScreen> {
  MyTradesmanListing? _mine;
  List<ServiceCategory> _catalogue = const [];
  List<({String code, String name})> _countries = const [];
  Object? _loadError;
  bool _started = false;

  /// The services chosen, in the order they were picked.
  List<String> _chosen = [];

  /// Labels of every service known: the catalogue's and the selection's.
  final Map<String, OfferedService> _known = {};

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _city = TextEditingController();
  final _region = TextEditingController();
  String _country = '';

  /// The towns of [_country] from the API, and the one picked. [_otherTown]
  /// is the choice "my town is not listed", which shows the typed fields.
  List<({String code, String label, String? region})> _towns = const [];
  String _town = '';
  bool _townsLoaded = false;
  static const _otherTown = '\u0000other';

  Future<void> _pickCountry(String code) async {
    setState(() {
      _country = code;
      _town = '';
      _towns = const [];
      _townsLoaded = false;
    });
    if (code.isEmpty) return;
    List<({String code, String label, String? region})> found;
    try {
      found = await _repo.cities(code);
    } on ApiFailure {
      // Without the list the town is typed.
      found = const [];
    }
    if (!mounted || _country != code) return;
    setState(() {
      _towns = found;
      _townsLoaded = true;
    });
  }

  /// Whether the town is typed: no list for the country, or "not listed".
  bool get _typedTown => _towns.isEmpty || _town == _otherTown;

  Map<String, String> _errors = const {};
  String? _problem;
  String? _done;
  bool _saving = false;

  TradesmenRepository get _repo => AppScope.of(context).tradesmen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _city.dispose();
    _region.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loadError = null;
      _mine = null;
    });
    try {
      final mine = await _repo.mine();
      if (!mounted) return;
      List<ServiceCategory> catalogue = const [];
      if (mine.eligible) {
        catalogue = await _repo.catalogue();
        if (mine.needsBusiness && _countries.isEmpty) {
          _repo.countries().then((list) {
            if (mounted) setState(() => _countries = list);
          }, onError: (Object _) {});
        }
      }
      if (!mounted) return;
      setState(() => _show(mine, catalogue));
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _show(MyTradesmanListing mine, [List<ServiceCategory>? catalogue]) {
    _mine = mine;
    if (catalogue != null) _catalogue = catalogue;
    for (final c in _catalogue) {
      for (final s in c.services) {
        _known[s.code] = OfferedService(
          code: s.code,
          label: s.label,
          categoryCode: c.code,
          categoryLabel: c.label,
        );
      }
    }
    for (final s in mine.services) {
      _known[s.code] = s;
    }
    _chosen = [for (final s in mine.services) s.code];
  }

  Future<void> _pick() async {
    final mine = _mine!;
    final picked = await showMultiSelectSheet<String>(
      context,
      title: 'Services you offer',
      max: mine.maxServices,
      selected: _chosen.toSet(),
      options: [
        for (final c in _catalogue)
          for (final s in c.services)
            SelectOption(s.code, s.label, group: c.label, keywords: c.label),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _chosen = [
        ..._chosen.where(picked.contains),
        ...picked.where((code) => !_chosen.contains(code)),
      ];
      _errors = {..._errors}..remove('services');
      _done = null;
    });
  }

  TradesmanBusiness get _business => TradesmanBusiness(
    name: _name.text,
    description: _description.text,
    country: _country,
    city: _typedTown ? '' : _town,
    cityName: _typedTown ? _city.text : '',
    regionName: _typedTown ? _region.text : '',
  );

  Future<void> _save() async {
    final mine = _mine!;
    final business = mine.needsBusiness ? _business : null;
    final errors = <String, String>{
      if (_chosen.isEmpty) 'services': 'Choose at least one service.',
      if (_chosen.length > mine.maxServices)
        'services': 'Choose at most ${mine.maxServices} services.',
      ...?business?.problems(
        maxName: mine.maxName,
        maxDescription: mine.maxDescription,
      ),
    };
    // A town on the list is chosen, not typed.
    if (errors['city'] != null && !_typedTown) {
      errors['city'] = 'Choose your city or town.';
    }
    setState(() {
      _errors = errors;
      _problem = errors.isEmpty ? null : 'Check the highlighted details.';
      _done = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    try {
      final saved = await _repo.save(_chosen, business: business);
      if (!mounted) return;
      setState(() {
        _show(saved);
        _saving = false;
        _done = saved.profile?.public == false
            ? 'Your services are saved. They will be shown once your profile '
                  'is public.'
            : 'Your services are listed in the Tradesmen directory.';
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      if (f.status == 403) {
        // No longer allowed (a role was suspended, say): show why.
        setState(() => _saving = false);
        await _load();
        if (mounted) setState(() => _problem = f.message);
        return;
      }
      final fields = businessFieldErrors(f.fields);
      setState(() {
        _saving = false;
        _errors = fields;
        _problem = fields.isEmpty
            ? f.message
            : 'Check the highlighted details.';
      });
    }
  }

  Future<void> _leave() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove you from the Tradesmen directory?'),
        content: const Text(
          'Your profile stops showing in the directory at once. Your chosen '
          'services are kept, so you can list them again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep me listed'),
          ),
          FilledButton(
            key: const Key('my-services-leave-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove me'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _saving = true;
      _problem = null;
      _done = null;
    });
    try {
      await _repo.leave();
      if (!mounted) return;
      final mine = _mine!;
      setState(() {
        _saving = false;
        _mine = MyTradesmanListing(
          eligible: mine.eligible,
          reason: mine.reason,
          needsBusiness: mine.needsBusiness,
          profile: mine.profile,
          services: mine.services,
          maxServices: mine.maxServices,
          maxName: mine.maxName,
          maxDescription: mine.maxDescription,
        );
        _done =
            'You are no longer listed. Your services are kept for next time.';
      });
    } on ApiFailure catch (f) {
      if (mounted) {
        setState(() {
          _saving = false;
          _problem = f.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('List my services')),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final error = _loadError;
    if (error is ApiFailure && error.status == 401) {
      return MessageView(
        key: const Key('my-services-sign-in'),
        icon: Icons.lock_outline,
        title: 'Sign in to list your services',
        body:
            'Listing your services in the Tradesmen directory needs your '
            'account.',
        actionLabel: 'Sign in',
        onAction: () => context.push(Routes.signIn),
      );
    }
    if (error != null) {
      return MessageView(
        key: const Key('my-services-error'),
        icon: Icons.cloud_off_outlined,
        title: 'We could not load your listing',
        body: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: _load,
      );
    }
    final mine = _mine;
    if (mine == null) {
      return Center(
        child: Semantics(
          label: 'Loading',
          child: const CircularProgressIndicator(),
        ),
      );
    }
    final closed = ineligibleMessage(mine.reason);
    if (!mine.eligible) {
      return MessageView(
        key: const Key('my-services-ineligible'),
        icon: Icons.handyman_outlined,
        title: closed?.title ?? 'You cannot list services yet',
        body: _problem ?? closed?.body ?? 'Please try again later.',
      );
    }
    return _form(context, mine);
  }

  Widget _form(BuildContext context, MyTradesmanListing mine) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final profile = mine.profile;
    final byCategory = <String, List<OfferedService>>{};
    for (final code in _chosen) {
      final s = _known[code];
      if (s == null) continue;
      (byCategory[s.categoryLabel.isEmpty ? 'Services' : s.categoryLabel] ??=
              [])
          .add(s);
    }
    return ListView(
      padding: const EdgeInsets.all(Space.x4),
      children: [
        Semantics(
          header: true,
          child: Text(myServicesTitle, style: text.headlineSmall),
        ),
        const SizedBox(height: Space.x2),
        Text(
          'Choose the services you offer and people find you in the '
          'Tradesmen directory. They reach you by enquiry: your phone number '
          'and email address are never shown.',
          style: text.bodyMedium?.copyWith(color: c.muted),
        ),
        const SizedBox(height: Space.x4),
        Wrap(
          spacing: Space.x1,
          runSpacing: Space.x1,
          children: [
            AppBadge(
              mine.listed ? 'Listed' : 'Not listed',
              key: const Key('my-services-status'),
              tone: mine.listed ? BadgeTone.success : BadgeTone.neutral,
            ),
            if (profile != null && !profile.public)
              const AppBadge('Profile not public yet', tone: BadgeTone.accent),
          ],
        ),
        if (profile != null) ...[
          const SizedBox(height: Space.x2),
          Text(
            profile.public
                ? 'Shown on the profile of ${profile.name}.'
                : 'Your listing uses the profile of ${profile.name}, which is '
                      'not public yet. It is saved and shown once the profile '
                      'is.',
            style: text.bodyMedium,
          ),
          if (mine.listed && profile.public)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const Key('my-services-view'),
                onPressed: () =>
                    context.push(Routes.tradesman(profile.kind, profile.slug)),
                child: const Text('See how it looks'),
              ),
            ),
        ],
        if (_done != null) ...[
          const SizedBox(height: Space.x3),
          _Notice(_done!, key: const Key('my-services-done'), ok: true),
        ],
        if (_problem != null) ...[
          const SizedBox(height: Space.x3),
          _Notice(_problem!, key: const Key('my-services-problem'), ok: false),
        ],
        const SizedBox(height: Space.x5),
        const SectionHeading('Services you offer'),
        const SizedBox(height: Space.x2),
        Text(
          'Up to ${mine.maxServices}. Find them by name or by category.',
          style: text.bodySmall,
        ),
        const SizedBox(height: Space.x2),
        if (_chosen.isEmpty)
          Text(
            'No services chosen yet.',
            key: const Key('my-services-none'),
            style: text.bodyMedium,
          )
        else
          for (final MapEntry(key: category, value: services)
              in byCategory.entries) ...[
            Text(category, style: text.titleSmall),
            const SizedBox(height: Space.x1),
            Wrap(
              spacing: Space.x1,
              runSpacing: Space.x1,
              children: [
                for (final s in services)
                  InputChip(
                    key: Key('my-service-${s.code}'),
                    label: Text(
                      s.active ? s.label : '${s.label} (no longer offered)',
                    ),
                    onDeleted: () => setState(() {
                      _chosen.remove(s.code);
                      _done = null;
                    }),
                    deleteButtonTooltipMessage: 'Remove ${s.label}',
                  ),
              ],
            ),
            const SizedBox(height: Space.x2),
          ],
        if (_errors['services'] case final message?)
          Padding(
            padding: const EdgeInsets.only(top: Space.x1),
            child: Text(
              message,
              key: const Key('my-services-services-error'),
              style: text.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: Space.x2),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const Key('my-services-choose'),
            icon: const Icon(Icons.checklist),
            label: Text(
              _chosen.isEmpty ? 'Choose services' : 'Change services',
            ),
            onPressed: _saving || _catalogue.isEmpty ? null : _pick,
          ),
        ),
        if (_catalogue.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.x2),
            child: Text(
              'No services can be chosen at the moment. Please try again '
              'later.',
              style: text.bodySmall,
            ),
          ),
        if (mine.needsBusiness) ..._businessForm(text, mine),
        const SizedBox(height: Space.x5),
        FilledButton(
          key: const Key('my-services-save'),
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? 'Saving…'
                : mine.listed
                ? 'Save changes'
                : 'List my services',
          ),
        ),
        if (mine.listed) ...[
          const SizedBox(height: Space.x3),
          OutlinedButton(
            key: const Key('my-services-leave'),
            onPressed: _saving ? null : _leave,
            child: const Text('Remove me from the directory'),
          ),
        ],
      ],
    );
  }

  List<Widget> _businessForm(TextTheme text, MyTradesmanListing mine) => [
    const SizedBox(height: Space.x5),
    const SectionHeading('Your business'),
    const SizedBox(height: Space.x2),
    Text(
      'You have no business profile yet, so we make one from these details. '
      'It is public at once.',
      style: text.bodySmall,
    ),
    const SizedBox(height: Space.x3),
    TextField(
      key: const Key('my-services-name'),
      controller: _name,
      maxLength: mine.maxName,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(
        labelText: 'Business name',
        errorText: _errors['name'],
      ),
    ),
    const SizedBox(height: Space.x2),
    TextField(
      key: const Key('my-services-description'),
      controller: _description,
      maxLength: mine.maxDescription,
      minLines: 3,
      maxLines: 8,
      decoration: InputDecoration(
        labelText: 'What you do',
        alignLabelWithHint: true,
        errorText: _errors['description'],
      ),
    ),
    const SizedBox(height: Space.x2),
    KeyedSubtree(
      key: ValueKey(
        'business-country-${_countries.length}-${_errors['country']}',
      ),
      child: SearchableSelectField<String>(
        key: const Key('my-services-country'),
        label: 'Country you work in',
        value: _country.isEmpty ? null : _country,
        options: [
          for (final x in _countries)
            SelectOption(x.code, x.name, keywords: x.code),
        ],
        helperText: _errors['country'] == null ? null : ' ',
        onChanged: (code) => _pickCountry(code ?? ''),
      ),
    ),
    if (_errors['country'] case final message?)
      Text(
        message,
        key: const Key('my-services-country-error'),
        style: text.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    const SizedBox(height: Space.x3),
    if (_towns.isNotEmpty) ...[
      KeyedSubtree(
        key: ValueKey('business-town-$_country-${_towns.length}'),
        child: SearchableSelectField<String>(
          key: const Key('my-services-town'),
          label: 'City or town',
          value: _town.isEmpty ? null : _town,
          options: [
            for (final t in _towns) SelectOption(t.code, t.label),
            const SelectOption(_otherTown, 'My town is not listed'),
          ],
          helperText: _errors['city'] == null || _typedTown ? null : ' ',
          onChanged: (code) => setState(() => _town = code ?? ''),
        ),
      ),
      if (!_typedTown)
        if (_errors['city'] case final message?)
          Text(
            message,
            key: const Key('my-services-town-error'),
            style: text.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
      const SizedBox(height: Space.x3),
    ],
    // Typed only when the country has no list of towns (or it is still
    // loading and none was found), or the town is not on it.
    if (_country.isNotEmpty && _townsLoaded && _typedTown) ...[
      TextField(
        key: const Key('my-services-city'),
        controller: _city,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: _towns.isEmpty ? 'City or town' : 'Name of your town',
          errorText: _errors['city'],
        ),
      ),
      const SizedBox(height: Space.x3),
      TextField(
        key: const Key('my-services-region'),
        controller: _region,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Province or region (optional)',
        ),
      ),
    ],
  ];
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {super.key, required this.ok});

  final String message;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.x3),
        decoration: BoxDecoration(
          color: ok ? scheme.secondaryContainer : scheme.errorContainer,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              ok ? Icons.check_circle_outline : Icons.error_outline,
              color: ok ? scheme.onSecondaryContainer : scheme.onErrorContainer,
            ),
            const SizedBox(width: Space.x2),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: ok
                      ? scheme.onSecondaryContainer
                      : scheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
