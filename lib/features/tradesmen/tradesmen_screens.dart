import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/searchable_select.dart';
import '../directory/data/business_enquiry_repository.dart';
import '../directory/presentation/widgets/profile_widgets.dart';
import '../enquiries/presentation/enquiry_form.dart';
import '../listings/data/listing.dart';
import '../listings/presentation/widgets/listing_card.dart';
import 'tradesmen_repository.dart';
import '../legal/privacy_notice.dart';

const _intro =
    'The trades and services around a property: who builds it, fixes it, '
    'secures it and keeps it running. Everyone here has been verified, and you '
    'reach them with an enquiry: no phone number or email address is shown.';

/// "Plumbing in Harare, Zimbabwe", "Electrical Services", "Tradesmen".
String tradesmenHeading(
  List<ServiceCategory> categories, {
  String? category,
  String? service,
  String? place,
}) {
  String? what;
  for (final c in categories) {
    for (final s in c.services) {
      if (s.code == service) what = s.label;
    }
    if (what == null && c.code == category) what = c.label;
  }
  what ??= 'Tradesmen';
  return place == null || place.isEmpty ? what : '$what in $place';
}

/// The Tradesmen directory (`GET /v1/tradesmen`): everybody who chose to
/// list their services, by category, service, place and keyword.
class TradesmenScreen extends StatefulWidget {
  const TradesmenScreen({
    super.key,
    this.category,
    this.service,
    this.query = '',
  });

  final String? category;
  final String? service;
  final String query;

  @override
  State<TradesmenScreen> createState() => _TradesmenScreenState();
}

class _TradesmenScreenState extends State<TradesmenScreen> {
  late final _q = TextEditingController(text: widget.query);
  late String? _category = widget.category;
  late String? _service = widget.service;
  String? _country;
  String? _region;

  List<ServiceCategory>? _catalogue;
  List<({String code, String name})> _countries = const [];
  List<({String code, String label})> _regions = const [];

  final List<Tradesman> _items = [];
  int _page = 0;
  int _totalPages = 0;
  int _total = 0;
  bool _loading = false;
  Object? _error;
  int _asked = 0;
  bool _started = false;

  /// Whether the service and place filters are unfolded. Open from the
  /// start when the screen was asked for one service.
  late bool _showFilters = widget.service != null;

  /// Where each category's chip is, to bring the chosen one into view.
  final Map<String, GlobalKey> _chipKeys = {};

  /// Scrolls the row of categories to the chosen one, once it is laid out.
  void _showChosenCategory() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _chipKeys[_category]?.currentContext;
      if (!mounted || chip == null) return;
      Scrollable.ensureVisible(
        chip,
        alignment: 0.5,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  TradesmenRepository get _repo => AppScope.of(context).tradesmen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _loadCatalogue();
    _repo.countries().then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogue() async {
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      final catalogue = await _repo.catalogue();
      if (!mounted) return;
      // A service names its category; an unknown one is dropped.
      String? owner;
      for (final c in catalogue) {
        if (c.services.any((s) => s.code == _service)) owner = c.code;
      }
      setState(() {
        _catalogue = catalogue;
        if (owner != null) {
          _category = owner;
        } else {
          _service = null;
          if (!catalogue.any((c) => c.code == _category)) _category = null;
        }
      });
      _showChosenCategory();
      await _search();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  TradesmenFilters get _filters => TradesmenFilters(
    category: _category,
    service: _service,
    q: _q.text,
    country: _country,
    region: _region,
  );

  /// The first page for the current filters, or the next one with [more].
  Future<void> _search({bool more = false}) async {
    final asked = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _items.clear();
        _page = 0;
      }
    });
    try {
      final page = await _repo.search(_filters, page: more ? _page + 1 : 1);
      if (!mounted || asked != _asked) return;
      setState(() {
        _items.addAll(page.items);
        _page = page.page;
        _totalPages = page.totalPages;
        _total = page.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || asked != _asked) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _chooseCategory(String? code) {
    _category = code;
    _service = null;
    _search();
  }

  void _chooseService(String? code) {
    _service = code;
    if (code != null) {
      for (final c in _catalogue ?? const <ServiceCategory>[]) {
        if (c.services.any((s) => s.code == code)) _category = c.code;
      }
    }
    _showChosenCategory();
    _search();
  }

  Future<void> _chooseCountry(String? code) async {
    _country = code;
    _region = null;
    _regions = const [];
    _search();
    if (code == null) return;
    try {
      final regions = await _repo.regions(code);
      if (mounted && _country == code) setState(() => _regions = regions);
    } catch (_) {
      // No regions: the country alone narrows the list.
    }
  }

  void _clear() {
    _q.clear();
    _category = null;
    _service = null;
    _country = null;
    _region = null;
    _regions = const [];
    _search();
  }

  String? get _place {
    final country = _countries.where((c) => c.code == _country).firstOrNull;
    final region = _regions.where((r) => r.code == _region).firstOrNull;
    return [?region?.label, ?country?.name].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final catalogue = _catalogue;
    if (catalogue == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tradesmen')),
        body: _error != null
            ? MessageView(
                key: const Key('tradesmen-error'),
                icon: Icons.cloud_off_outlined,
                title: 'We could not load the tradesmen',
                body: 'Check your connection and try again.',
                actionLabel: 'Try again',
                onAction: _loadCatalogue,
              )
            : Center(
                child: Semantics(
                  label: 'Loading',
                  child: const CircularProgressIndicator(),
                ),
              ),
      );
    }
    final category = catalogue.where((x) => x.code == _category).firstOrNull;
    final heading = tradesmenHeading(
      catalogue,
      category: _category,
      service: _service,
      place: _place,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Tradesmen')),
      body: RefreshIndicator(
        onRefresh: _search,
        child: ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            Semantics(
              header: true,
              child: Text(
                heading,
                key: const Key('tradesmen-heading'),
                style: text.headlineSmall,
              ),
            ),
            const SizedBox(height: Space.x2),
            Text(
              (category?.description.isNotEmpty ?? false)
                  ? category!.description
                  : _intro,
              style: text.bodyMedium?.copyWith(color: c.muted),
            ),
            const SizedBox(height: Space.x4),
            // One row that scrolls sideways: wrapped, ten categories push
            // the tradesmen themselves off a phone's first screen.
            if (catalogue.isNotEmpty)
              Semantics(
                container: true,
                label: 'Categories',
                child: SingleChildScrollView(
                  key: const Key('tradesmen-categories'),
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    children: [
                      for (final item in catalogue)
                        Padding(
                          key: _chipKeys[item.code] ??= GlobalKey(),
                          padding: const EdgeInsetsDirectional.only(
                            end: Space.x2,
                          ),
                          child: FilterChip(
                            key: Key('tradesmen-category-${item.code}'),
                            label: Text('${item.label} (${item.count})'),
                            tooltip:
                                '${item.label}, ${item.count == 1 ? '1 tradesman' : '${item.count} tradesmen'}',
                            selected: item.code == _category,
                            onSelected: (on) =>
                                _chooseCategory(on ? item.code : null),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: Space.x4),
            TextField(
              key: const Key('tradesmen-q'),
              controller: _q,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'Keyword',
                hintText: 'A name, a job, a place',
                counterText: '',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  key: const Key('tradesmen-search'),
                  tooltip: 'Search',
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _search,
                ),
              ),
            ),
            // Service and place stay folded away until asked for, so the
            // tradesmen show on a phone's first screen.
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                expanded: _showFilters,
                child: TextButton.icon(
                  key: const Key('tradesmen-filters'),
                  onPressed: () => setState(() => _showFilters = !_showFilters),
                  icon: Icon(_showFilters ? Icons.expand_less : Icons.tune),
                  label: Text(
                    _showFilters
                        ? 'Hide service and place'
                        : 'Filter by service or place',
                  ),
                ),
              ),
            ),
            if (_showFilters) ...[
              const SizedBox(height: Space.x2),
              KeyedSubtree(
                key: ValueKey('service-$_service'),
                child: SearchableSelectField<String>(
                  key: const Key('tradesmen-service'),
                  label: 'Service',
                  anyLabel: 'Any service',
                  value: _service,
                  options: [
                    for (final cat in catalogue)
                      for (final s in cat.services)
                        SelectOption(
                          s.code,
                          '${s.label} (${s.count})',
                          group: cat.label,
                          keywords: cat.label,
                        ),
                  ],
                  onChanged: _chooseService,
                ),
              ),
              const SizedBox(height: Space.x3),
              KeyedSubtree(
                key: ValueKey('country-$_country-${_countries.length}'),
                child: SearchableSelectField<String>(
                  key: const Key('tradesmen-country'),
                  label: 'Country',
                  anyLabel: 'Any country',
                  value: _country,
                  options: [
                    for (final x in _countries)
                      SelectOption(x.code, x.name, keywords: x.code),
                  ],
                  onChanged: _chooseCountry,
                ),
              ),
              if (_regions.isNotEmpty) ...[
                const SizedBox(height: Space.x3),
                KeyedSubtree(
                  key: ValueKey('region-$_country-$_region'),
                  child: SearchableSelectField<String>(
                    key: const Key('tradesmen-region'),
                    label: 'Province or region',
                    anyLabel: 'Anywhere in the country',
                    value: _region,
                    options: [
                      for (final r in _regions) SelectOption(r.code, r.label),
                    ],
                    onChanged: (code) {
                      _region = code;
                      _search();
                    },
                  ),
                ),
              ],
            ],
            if (!_filters.isEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const Key('tradesmen-clear'),
                  onPressed: _clear,
                  child: const Text('Clear filters'),
                ),
              ),
            const SizedBox(height: Space.x3),
            ..._results(text),
          ],
        ),
      ),
    );
  }

  List<Widget> _results(TextTheme text) {
    if (_error != null) {
      return [
        MessageView(
          key: const Key('tradesmen-error'),
          icon: Icons.cloud_off_outlined,
          title: 'We could not load the tradesmen',
          body: 'Check your connection and try again.',
          actionLabel: 'Try again',
          onAction: () => _search(more: _items.isNotEmpty),
        ),
      ];
    }
    if (_items.isEmpty && _loading) {
      return [
        Padding(
          padding: const EdgeInsets.all(Space.x6),
          child: Center(
            child: Semantics(
              label: 'Loading',
              child: const CircularProgressIndicator(),
            ),
          ),
        ),
      ];
    }
    if (_items.isEmpty) {
      return [
        MessageView(
          key: const Key('tradesmen-empty'),
          icon: Icons.handyman_outlined,
          title: 'No tradesmen match',
          body: _filters.isEmpty
              ? 'Nobody has listed their services yet. Please look again soon.'
              : 'Try another service or place, or clear the filters.',
          actionLabel: _filters.isEmpty ? null : 'Clear filters',
          onAction: _filters.isEmpty ? null : _clear,
        ),
      ];
    }
    return [
      Semantics(
        liveRegion: true,
        child: Text(
          [
            _total == 1 ? '1 tradesman' : '$_total tradesmen',
            if (_totalPages > 1) 'page $_page of $_totalPages',
            if (_items.any((t) => t.sponsored))
              'sponsored profiles are shown first',
          ].join(' · '),
          key: const Key('tradesmen-count'),
          style: text.bodySmall,
        ),
      ),
      const SizedBox(height: Space.x3),
      for (final t in _items)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: TradesmanCard(
            key: Key('tradesman-${t.kind}-${t.slug}'),
            tradesman: t,
            onTap: () => context.push(Routes.tradesman(t.kind, t.slug)),
          ),
        ),
      if (_page < _totalPages)
        Center(
          child: _loading
              ? Semantics(
                  label: 'Loading more',
                  child: const CircularProgressIndicator(),
                )
              : OutlinedButton(
                  key: const Key('tradesmen-more'),
                  onPressed: () => _search(more: true),
                  child: const Text('Show more tradesmen'),
                ),
        ),
    ];
  }
}

/// One tradesman in the list: name, place, badges and what they offer.
class TradesmanCard extends StatelessWidget {
  const TradesmanCard({
    super.key,
    required this.tradesman,
    required this.onTap,
  });

  final Tradesman tradesman;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final t = tradesman;
    final services = t.services.map((s) => s.label).toList();
    return BrandCard(
      onTap: onTap,
      emphasised: t.sponsored,
      semanticLabel: [
        if (t.sponsored) 'Sponsored',
        t.name,
        if (t.place.isNotEmpty) t.place,
        if (t.verified) 'Verified',
        if (services.isNotEmpty) 'Offers ${services.join(', ')}',
      ].join(', '),
      child: Padding(
        padding: const EdgeInsets.all(Space.x4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileAvatar.named(name: t.name, logoUrl: t.logoUrl),
            const SizedBox(width: Space.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name, style: text.titleMedium),
                  if (t.place.isNotEmpty)
                    Text(
                      t.place,
                      style: text.bodyMedium?.copyWith(color: c.muted),
                    ),
                  if (t.sponsored || t.verified) ...[
                    const SizedBox(height: Space.x1),
                    Wrap(
                      spacing: Space.x1,
                      runSpacing: Space.x1,
                      children: [
                        if (t.sponsored) const SponsoredBadge(),
                        if (t.verified) const VerifiedBadge(),
                      ],
                    ),
                  ],
                  if (services.isNotEmpty) ...[
                    const SizedBox(height: Space.x2),
                    Text(
                      services.take(4).join(' · ') +
                          (services.length > 4
                              ? ' and ${services.length - 4} more'
                              : ''),
                      style: text.bodyMedium,
                    ),
                  ],
                  if (t.description.isNotEmpty) ...[
                    const SizedBox(height: Space.x1),
                    Text(
                      t.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: c.subtle),
          ],
        ),
      ),
    );
  }
}

Widget _notFound(BuildContext context) => const MessageView(
  key: Key('tradesman-not-found'),
  icon: Icons.handyman_outlined,
  title: 'This tradesman is not listed',
  body:
      'The profile may have been taken out of the directory. Go back to find '
      'another tradesman.',
);

/// A tradesman's public profile: who they are, where they work and the
/// services they offer. Reached only by enquiry.
class TradesmanProfileScreen extends StatefulWidget {
  const TradesmanProfileScreen({
    super.key,
    required this.kind,
    required this.slug,
  });

  final String kind;
  final String slug;

  @override
  State<TradesmanProfileScreen> createState() => _TradesmanProfileScreenState();
}

class _TradesmanProfileScreenState extends State<TradesmanProfileScreen> {
  Future<Tradesman?>? _profile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _profile ??= _load();
  }

  Future<Tradesman?> _load() =>
      AppScope.of(context).tradesmen.profile(widget.kind, widget.slug);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Tradesman')),
      body: AsyncView<Tradesman?>(
        future: _profile!,
        onRetry: () => setState(() => _profile = _load()),
        builder: (context, t) {
          if (t == null) return _notFound(context);
          final groups = t.servicesByCategory;
          return ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProfileAvatar.named(name: t.name, logoUrl: t.logoUrl),
                  const SizedBox(width: Space.x3),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(t.name, style: text.headlineSmall),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.x2),
              Wrap(
                spacing: Space.x1,
                runSpacing: Space.x1,
                children: [
                  if (t.sponsored) const SponsoredBadge(),
                  if (t.verified) const VerifiedBadge(),
                  if (t.rating != null)
                    AppBadge(
                      '${t.rating} from ${t.ratingCount} '
                      '${t.ratingCount == 1 ? 'review' : 'reviews'}',
                      icon: Icons.star_outline,
                    ),
                ],
              ),
              if (t.place.isNotEmpty) ...[
                const SizedBox(height: Space.x3),
                Row(
                  children: [
                    Icon(Icons.place_outlined, color: c.muted),
                    const SizedBox(width: Space.x2),
                    Expanded(
                      child: Text(
                        t.place,
                        key: const Key('tradesman-place'),
                        style: text.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ],
              if (t.description.isNotEmpty) ...[
                const SizedBox(height: Space.x5),
                const SectionHeading('About'),
                const SizedBox(height: Space.x2),
                Text(t.description, style: text.bodyLarge),
              ],
              const SizedBox(height: Space.x5),
              const SectionHeading('Services offered'),
              const SizedBox(height: Space.x2),
              if (groups.isEmpty)
                Text(
                  'No services are listed at the moment.',
                  style: text.bodyMedium,
                )
              else
                for (final MapEntry(key: category, value: services)
                    in groups.entries) ...[
                  Text(category, style: text.titleSmall),
                  const SizedBox(height: Space.x1),
                  Wrap(
                    spacing: Space.x1,
                    runSpacing: Space.x1,
                    children: [
                      for (final s in services)
                        AppBadge(s.label, key: Key('offered-${s.code}')),
                    ],
                  ),
                  const SizedBox(height: Space.x3),
                ],
              const SizedBox(height: Space.x4),
              Text(
                'No phone number or email address is shown. Send an enquiry '
                'and the reply comes through RightProperty365.',
                style: text.bodySmall?.copyWith(color: c.muted),
              ),
              const SizedBox(height: Space.x3),
              FilledButton.icon(
                key: const Key('tradesman-enquire'),
                icon: const Icon(Icons.mail_outline),
                label: const Text('Send an enquiry'),
                onPressed: t.directoryKind == null
                    ? null
                    : () =>
                          context.push(Routes.tradesmanEnquiry(t.kind, t.slug)),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The enquiry form for a tradesman: `POST /v1/business-enquiries` with
/// the profile's own kind and slug.
class TradesmanEnquiryScreen extends StatefulWidget {
  const TradesmanEnquiryScreen({
    super.key,
    required this.kind,
    required this.slug,
  });

  final String kind;
  final String slug;

  @override
  State<TradesmanEnquiryScreen> createState() => _TradesmanEnquiryScreenState();
}

class _TradesmanEnquiryScreenState extends State<TradesmanEnquiryScreen> {
  Future<Tradesman?>? _profile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _profile ??= _load();
  }

  Future<Tradesman?> _load() =>
      AppScope.of(context).tradesmen.profile(widget.kind, widget.slug);

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Send an enquiry')),
      body: AsyncView<Tradesman?>(
        future: _profile!,
        onRetry: () => setState(() => _profile = _load()),
        builder: (context, t) {
          if (t == null || t.directoryKind == null) return _notFound(context);
          final recipient = t.toRecipient();
          return SingleChildScrollView(
            padding: const EdgeInsets.all(Space.x4),
            child: EnquiryForm(
              title: t.name,
              subtitle: t.place,
              recipientName: t.name,
              defaultMessage: 'Hello, I would like to ask about your services.',
              services: [for (final s in t.services) s.label],
              submitLabel: 'Send enquiry',
              onSubmit: (input) async {
                final receipt = await services.businessEnquiries.submit(
                  BusinessEnquiryDraft(
                    recipient: recipient,
                    service: input.service,
                    message: input.message,
                    contactMethod: input.contactMethod,
                    contact: input.contact,
                    consentAccepted: input.consentAccepted,
                    privacyVersion: PrivacyNotice.version,
                  ),
                );
                await services.activity.recordRequest(
                  receipt: receipt,
                  title: input.service ?? 'Enquiry',
                  recipient: t.name,
                  route: Routes.tradesman(t.kind, t.slug),
                );
                return receipt;
              },
            ),
          );
        },
      ),
    );
  }
}

/// Venues: halls, showrooms and spaces booked by the hour
/// (`GET /v1/listings?rental=venue`).
class VenuesScreen extends StatefulWidget {
  const VenuesScreen({
    super.key,
    this.query = '',
    this.propertyType,
    this.country,
    this.region,
    this.city,
  });

  final String query;

  /// Filters to start with, as the website's /venues link carries them.
  final String? propertyType;
  final String? country;
  final String? region;
  final String? city;

  @override
  State<VenuesScreen> createState() => _VenuesScreenState();
}

class _VenuesScreenState extends State<VenuesScreen> {
  late final _q = TextEditingController(text: widget.query);
  final List<Listing> _items = [];
  int _page = 0;
  int _totalPages = 0;
  int _total = 0;
  bool _loading = false;
  Object? _error;
  int _asked = 0;
  bool _started = false;

  /// The filters: the kind of space and the place. The lists come from the
  /// API; without them the search field still works.
  late String? _type = widget.propertyType;
  late String? _country = widget.country?.toUpperCase();
  late String? _region = widget.region;
  late String? _city = widget.city;
  late bool _showFilters = _filterCount > 0;
  List<({String code, String label})> _types = const [];
  List<({String code, String name})> _countries = const [];
  List<({String code, String label})> _regions = const [];
  List<({String code, String label, String? region})> _cities = const [];

  int get _filterCount =>
      [_type, _country, _region, _city].where((v) => v != null).length;

  /// The towns offered: those of the chosen province, or all the country's.
  List<({String code, String label, String? region})> get _citiesShown => [
    for (final c in _cities)
      if (_region == null || c.region == _region) c,
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final services = AppScope.of(context);
    services.listingSearch.venueTypes().then((list) {
      if (mounted) setState(() => _types = list);
    }, onError: (Object _) {});
    services.tradesmen.countries().then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
    _search();
    if (_country case final code?) _loadPlaces(code);
  }

  Future<void> _chooseCountry(String? code) async {
    _country = code;
    _region = null;
    _city = null;
    _regions = const [];
    _cities = const [];
    _search();
    if (code != null) await _loadPlaces(code);
  }

  /// The provinces and towns of [code], for the two place fields.
  Future<void> _loadPlaces(String code) async {
    final places = AppScope.of(context).tradesmen;
    try {
      final regions = await places.regions(code);
      if (mounted && _country == code) setState(() => _regions = regions);
    } catch (_) {
      // No provinces: the country alone narrows the list.
    }
    try {
      final cities = await places.cities(code);
      if (mounted && _country == code) setState(() => _cities = cities);
    } catch (_) {
      // No towns either.
    }
  }

  void _clearFilters() {
    _type = null;
    _country = null;
    _region = null;
    _city = null;
    _regions = const [];
    _cities = const [];
    _search();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _search({bool more = false}) async {
    final asked = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _items.clear();
        _page = 0;
      }
    });
    try {
      final page = await AppScope.of(context).listingSearch.venues(
        query: _q.text,
        propertyType: _type,
        country: _country,
        region: _region,
        city: _city,
        page: more ? _page + 1 : 1,
      );
      if (!mounted || asked != _asked) return;
      setState(() {
        _items.addAll(page.listings);
        _page = more ? _page + 1 : 1;
        _totalPages = page.totalPages;
        _total = page.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || asked != _asked) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Venues')),
      body: RefreshIndicator(
        onRefresh: _search,
        child: ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            Text(
              'Halls, showrooms and other spaces you can book by the hour.',
              style: text.bodyLarge?.copyWith(color: c.muted),
            ),
            const SizedBox(height: Space.x4),
            TextField(
              key: const Key('venues-q'),
              controller: _q,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'Search venues',
                hintText: 'A place or a kind of space',
                counterText: '',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  key: const Key('venues-search'),
                  tooltip: 'Search',
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _search,
                ),
              ),
            ),
            const SizedBox(height: Space.x2),
            Wrap(
              spacing: Space.x2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  key: const Key('venues-filters'),
                  onPressed: () => setState(() => _showFilters = !_showFilters),
                  icon: Icon(_showFilters ? Icons.expand_less : Icons.tune),
                  label: Text(
                    _filterCount == 0
                        ? 'Kind of space and place'
                        : 'Kind of space and place ($_filterCount chosen)',
                  ),
                ),
                if (_filterCount > 0)
                  TextButton(
                    key: const Key('venues-clear'),
                    onPressed: _clearFilters,
                    child: const Text('Clear'),
                  ),
              ],
            ),
            if (_showFilters) ...[
              const SizedBox(height: Space.x2),
              KeyedSubtree(
                key: ValueKey('venue-type-$_type-${_types.length}'),
                child: SearchableSelectField<String>(
                  key: const Key('venues-type'),
                  label: 'Kind of space',
                  anyLabel: 'Any kind',
                  value: _type,
                  options: [
                    for (final t in _types) SelectOption(t.code, t.label),
                  ],
                  onChanged: (code) {
                    _type = code;
                    _search();
                  },
                ),
              ),
              const SizedBox(height: Space.x3),
              KeyedSubtree(
                key: ValueKey('venue-country-$_country-${_countries.length}'),
                child: SearchableSelectField<String>(
                  key: const Key('venues-country'),
                  label: 'Country',
                  anyLabel: 'Any country',
                  value: _country,
                  options: [
                    for (final x in _countries)
                      SelectOption(x.code, x.name, keywords: x.code),
                  ],
                  onChanged: _chooseCountry,
                ),
              ),
              if (_regions.isNotEmpty) ...[
                const SizedBox(height: Space.x3),
                KeyedSubtree(
                  key: ValueKey('venue-region-$_country-$_region'),
                  child: SearchableSelectField<String>(
                    key: const Key('venues-region'),
                    label: 'Province or region',
                    anyLabel: 'Anywhere in the country',
                    value: _region,
                    options: [
                      for (final r in _regions) SelectOption(r.code, r.label),
                    ],
                    onChanged: (code) {
                      _region = code;
                      // A town of another province no longer fits.
                      if (!_citiesShown.any((c) => c.code == _city)) {
                        _city = null;
                      }
                      _search();
                    },
                  ),
                ),
              ],
              if (_citiesShown.isNotEmpty) ...[
                const SizedBox(height: Space.x3),
                KeyedSubtree(
                  key: ValueKey('venue-city-$_country-$_region-$_city'),
                  child: SearchableSelectField<String>(
                    key: const Key('venues-city'),
                    label: 'City or town',
                    anyLabel: 'Any town',
                    value: _city,
                    options: [
                      for (final c in _citiesShown)
                        SelectOption(c.code, c.label),
                    ],
                    onChanged: (code) {
                      _city = code;
                      _search();
                    },
                  ),
                ),
              ],
            ],
            const SizedBox(height: Space.x4),
            if (_error != null)
              MessageView(
                key: const Key('venues-error'),
                icon: Icons.cloud_off_outlined,
                title: 'We could not load the venues',
                body: 'Check your connection and try again.',
                actionLabel: 'Try again',
                onAction: () => _search(more: _items.isNotEmpty),
              )
            else if (_items.isEmpty && _loading)
              Padding(
                padding: const EdgeInsets.all(Space.x6),
                child: Center(
                  child: Semantics(
                    label: 'Loading',
                    child: const CircularProgressIndicator(),
                  ),
                ),
              )
            else if (_items.isEmpty)
              MessageView(
                key: const Key('venues-empty'),
                icon: Icons.meeting_room_outlined,
                title: 'No venues match',
                body: _q.text.trim().isEmpty && _filterCount == 0
                    ? 'No venues are listed at the moment. Please look again soon.'
                    : 'Try another place, kind of space or word.',
              )
            else ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  _total == 1 ? '1 venue' : '$_total venues',
                  key: const Key('venues-count'),
                  style: text.bodySmall,
                ),
              ),
              const SizedBox(height: Space.x3),
              for (final listing in _items)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: ListingCard(
                    key: Key('venue-${listing.id}'),
                    listing: listing,
                    heroScope: 'venues',
                    onTap: () => context.push(
                      Routes.listing(listing.slug, heroScope: 'venues'),
                    ),
                  ),
                ),
              if (_page < _totalPages)
                Center(
                  child: _loading
                      ? Semantics(
                          label: 'Loading more',
                          child: const CircularProgressIndicator(),
                        )
                      : OutlinedButton(
                          key: const Key('venues-more'),
                          onPressed: () => _search(more: true),
                          child: const Text('Show more venues'),
                        ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
