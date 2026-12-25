import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/router.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/brand.dart';
import '../../analytics/analytics_tracker.dart';
import '../../analytics/impressions.dart';
import '../data/listing.dart';
import '../data/listing_repository.dart';
import '../../saved/saved_searches_screen.dart' show saveSearch;
import 'map_search_view.dart';
import 'widgets/listing_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initial = const ListingFilters()});

  /// Filters carried in the route, for example from the home screen.
  final ListingFilters initial;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final _query = TextEditingController(text: widget.initial.query);
  late DealType? _deal = widget.initial.deal;
  late ListingCategory? _category = widget.initial.category;

  /// The tab of Rentals & Short-Lets; only while [_deal] is rent.
  late RentalTab _rental = widget.initial.rental ?? RentalTab.all;
  Future<ListingPage>? _results;

  /// The pages after the first, and the paging state.
  final _more = <Listing>[];
  int _page = 1;
  bool _loadingMore = false;
  bool _moreFailed = false;

  /// Places and words offered for what is being typed.
  List<SearchSuggestion> _suggestions = const [];
  Timer? _suggestTimer;
  int _suggestRound = 0;

  /// The list is the default and always works; the map needs a tile source
  /// and the API.
  bool _map = false;

  ListingFilters get _filters => ListingFilters(
    deal: _deal,
    category: _category,
    query: _query.text,
    rental: _deal == DealType.rent ? _rental : null,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _results ??= AppScope.of(context).listings.page(_filters);
  }

  /// Asks for suggestions a moment after the last key, so each letter is
  /// not a request.
  void _typed(String text) {
    _suggestTimer?.cancel();
    final round = ++_suggestRound;
    if (text.trim().length < 2) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = const []);
      return;
    }
    final listings = AppScope.of(context).listings;
    _suggestTimer = Timer(const Duration(milliseconds: 300), () async {
      final found = await listings.suggest(text);
      if (!mounted || round != _suggestRound) return;
      setState(() => _suggestions = found);
    });
  }

  void _choose(SearchSuggestion suggestion) {
    _query.text = suggestion.label.split(',').first.trim();
    _load();
  }

  Future<void> _loadMore() async {
    final filters = _filters;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final next = await AppScope.of(context).listings.page(filters, _page + 1);
      if (!mounted) return;
      setState(() {
        _page = next.page;
        _more.addAll(next.listings);
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  @override
  void didUpdateWidget(SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initial;
    final previous = oldWidget.initial;
    if (next.deal != previous.deal ||
        next.category != previous.category ||
        next.rental != previous.rental ||
        next.query != previous.query) {
      _deal = next.deal;
      _category = next.category;
      _rental = next.rental ?? RentalTab.all;
      _query.text = next.query;
      _load();
    }
  }

  @override
  void dispose() {
    _suggestTimer?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _load() {
    _suggestTimer?.cancel();
    _suggestRound++;
    setState(() {
      _suggestions = const [];
      _more.clear();
      _page = 1;
      _loadingMore = false;
      _moreFailed = false;
      _results = AppScope.of(context).listings.page(_filters);
    });
  }

  void _clear() {
    _query.clear();
    _deal = null;
    _category = null;
    _rental = RentalTab.all;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tiles = AppScope.of(context).mapTiles;
    final showMap = _map && tiles != null;
    const categories = ListingCategory.values;
    return Scaffold(
      appBar: AppBar(
        title: Text(_deal == DealType.rent ? rentalsLabel : 'Search'),
        actions: [
          IconButton(
            key: const Key('save-search'),
            tooltip: 'Save this search',
            icon: const Icon(Icons.bookmark_add_outlined),
            onPressed: () => saveSearch(context, _filters),
          ),
        ],
      ),
      body: ImpressionScope(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.x4,
                Space.x4,
                Space.x4,
                Space.x2,
              ),
              child: BrandSearchField(
                controller: _query,
                onSubmitted: _load,
                onChanged: _typed,
              ),
            ),
            if (_suggestions.isNotEmpty)
              Semantics(
                container: true,
                label: 'Suggestions',
                child: SingleChildScrollView(
                  key: const Key('search-suggestions'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                    Space.x4,
                    0,
                    Space.x4,
                    Space.x2,
                  ),
                  child: Row(
                    children: [
                      for (final s in _suggestions.take(6))
                        Padding(
                          padding: const EdgeInsets.only(right: Space.x2),
                          child: ActionChip(
                            key: Key('suggestion-${s.type}-${s.value}'),
                            avatar: Icon(
                              s.type == 'city' ||
                                      s.type == 'suburb' ||
                                      s.type == 'region'
                                  ? Icons.place_outlined
                                  : Icons.search,
                              size: 18,
                            ),
                            label: Text(s.label),
                            onPressed: () => _choose(s),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.x4),
              child: Row(
                children: [
                  for (final deal in DealType.values)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.x2),
                      child: FilterChip(
                        key: Key('deal-${deal.name}'),
                        label: Text(deal.sectionLabel),
                        selected: _deal == deal,
                        onSelected: (selected) {
                          _deal = selected ? deal : null;
                          _load();
                        },
                      ),
                    ),
                  for (final category in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.x2),
                      child: FilterChip(
                        label: Text(category.label),
                        selected: _category == category,
                        onSelected: (selected) {
                          _category = selected ? category : null;
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_deal == DealType.rent) _rentalTabs(text),
            if (tiles != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.x4,
                  Space.x2,
                  Space.x4,
                  0,
                ),
                child: SegmentedButton<bool>(
                  key: const Key('search-view'),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('List'),
                      icon: Icon(Icons.view_list_outlined),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('Map'),
                      icon: Icon(Icons.map_outlined),
                    ),
                  ],
                  selected: {_map},
                  onSelectionChanged: (v) => setState(() => _map = v.first),
                ),
              ),
            const SizedBox(height: Space.x2),
            const Divider(),
            if (showMap)
              Expanded(
                child: MapSearchView(filters: _filters, tiles: tiles),
              )
            else
              Expanded(
                child: AsyncView<ListingPage>(
                  future: _results!,
                  onRetry: _load,
                  builder: (context, first) {
                    final listings = [...first.listings, ..._more];
                    final more = _page < first.totalPages;
                    if (listings.isEmpty) {
                      return MessageView(
                        icon: Icons.search_off,
                        title: _deal == DealType.rent
                            ? 'No ${_rental == RentalTab.all ? 'rentals' : _rental.label.toLowerCase()} match that search'
                            : 'No properties match that search',
                        body: 'Try a nearby suburb, a different category, or clear the filters to see everything.',
                        actionLabel: 'Clear filters',
                        onAction: _clear,
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.all(Space.x4),
                      itemCount: listings.length + 1 + (more ? 1 : 0),
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Space.x4),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Semantics(
                            liveRegion: true,
                            child: Text(
                              first.total == 1
                                  ? '1 property found'
                                  : '${first.total} properties found',
                              style: text.bodyMedium,
                            ),
                          );
                        }
                        if (index > listings.length) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_moreFailed)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: Space.x2,
                                  ),
                                  child: Text(
                                    'We could not load more. Check your connection and try again.',
                                    style: text.bodyMedium?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error,
                                    ),
                                  ),
                                ),
                              OutlinedButton(
                                key: const Key('search-more'),
                                onPressed: _loadingMore ? null : _loadMore,
                                child: Text(
                                  _loadingMore
                                      ? 'Loading…'
                                      : 'Show more (${listings.length} of ${first.total})',
                                ),
                              ),
                            ],
                          );
                        }
                        final listing = listings[index - 1];
                        return ListingCard(
                          listing: listing,
                          heroScope: 'search',
                          placement: AnalyticsPlacement.search,
                          rank: index - 1,
                          onTap: () => context.push(
                            Routes.listing(listing.slug, heroScope: 'search'),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// All, Long-term rentals and Short-lets, with a line saying what the
  /// chosen one holds, and the way to venues, which are let by the hour.
  Widget _rentalTabs(TextTheme text) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.x4, Space.x2, Space.x4, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            for (final tab in RentalTab.values)
              ChoiceChip(
                key: Key('rental-tab-${tab.code}'),
                label: Text(tab.label),
                selected: _rental == tab,
                onSelected: (_) {
                  _rental = tab;
                  _load();
                },
              ),
          ],
        ),
        const SizedBox(height: Space.x1),
        Text(
          _rental.note,
          key: const Key('rental-note'),
          style: text.bodySmall,
        ),
        TextButton.icon(
          key: const Key('rental-venues'),
          icon: const Icon(Icons.meeting_room_outlined),
          label: const Text('Need a space by the hour? See venues'),
          onPressed: () => context.push(Routes.venues),
        ),
      ],
    ),
  );
}
