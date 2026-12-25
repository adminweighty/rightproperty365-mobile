import '../../../core/api/api_client.dart';
import 'listing.dart';
import 'listing_repository.dart';

/// The area shown on the map, in decimal degrees. The API does not search
/// across the antimeridian, so west is always less than east.
class MapBounds {
  const MapBounds({
    required this.west,
    required this.south,
    required this.east,
    required this.north,
  });

  final double west;
  final double south;
  final double east;
  final double north;

  /// `bbox=west,south,east,north`, at most 6 decimals, clamped to the
  /// ranges the API accepts.
  String get query {
    String f(double v, double limit) =>
        v.clamp(-limit, limit).toStringAsFixed(6);
    return '${f(west, 180)},${f(south, 90)},${f(east, 180)},${f(north, 90)}';
  }

  bool get valid => west < east && south < north;
}

/// One page of map search results.
class MapSearchPage {
  const MapSearchPage({
    required this.listings,
    required this.total,
    required this.mappableTotal,
  });

  final List<Listing> listings;
  final int total;

  /// How many of the matching listings have a location at all.
  final int mappableTotal;
}

/// Listings from the API (`GET /v1/listings` and `/v1/listings/{slug}`).
class ApiListingSearch {
  ApiListingSearch(this._api, {required this.apiBase});

  final ApiClient _api;
  final String apiBase;

  /// The API's maximum page size for listing search.
  static const pageSize = 48;

  Map<String, String> _filters(ListingFilters filters) => filters.apiQuery;

  /// Listings with a location matching [filters]: inside [bounds] when
  /// given, otherwise all of them (the first map view).
  Future<MapSearchPage> mappable(
    ListingFilters filters, {
    MapBounds? bounds,
  }) async {
    final query = {
      ..._filters(filters),
      if (bounds != null) 'bbox': bounds.query else 'has_location': 'true',
      'page_size': '$pageSize',
    };
    final body = (await _api.get(
      Uri(path: '/v1/listings', queryParameters: query).toString(),
    )).body;
    final listings = [
      for (final item in (body['items'] as List?) ?? const [])
        Listing.fromApi(item as Map<String, dynamic>, apiBase: apiBase),
    ];
    return MapSearchPage(
      listings: listings,
      total: body['total'] as int? ?? listings.length,
      mappableTotal: body['mappable_total'] as int? ?? listings.length,
    );
  }

  /// One page of the listings matching [filters].
  Future<ListingPage> page(ListingFilters filters, {int page = 1}) async {
    final body = (await _api.get(
      Uri(
        path: '/v1/listings',
        queryParameters: {
          ..._filters(filters),
          'page': '$page',
          'page_size': '$pageSize',
        },
      ).toString(),
    )).body;
    final listings = [
      for (final item in (body['items'] as List?) ?? const [])
        if (item is Map<String, dynamic>)
          Listing.fromApi(item, apiBase: apiBase),
    ];
    return ListingPage(
      listings: listings,
      page: (body['page'] as num?)?.toInt() ?? page,
      total: (body['total'] as num?)?.toInt() ?? listings.length,
      totalPages: (body['total_pages'] as num?)?.toInt() ?? 1,
    );
  }

  /// How many results the same filters have in all, and how many of them
  /// can be shown on a map.
  Future<({int total, int mappable})> counts(ListingFilters filters) async {
    final body = (await _api.get(
      Uri(
        path: '/v1/listings',
        queryParameters: {..._filters(filters), 'page_size': '1'},
      ).toString(),
    )).body;
    return (
      total: body['total'] as int? ?? 0,
      mappable: body['mappable_total'] as int? ?? 0,
    );
  }

  /// One page of the hourly-bookable venues (`rental=venue`, API 0.68.0),
  /// narrowed by [query], the kind of space and the place.
  Future<({List<Listing> listings, int total, int totalPages})> venues({
    String query = '',
    String? propertyType,
    String? country,
    String? region,
    String? city,
    int page = 1,
    int pageSize = 12,
  }) async {
    final body = (await _api.get(
      Uri(
        path: '/v1/listings',
        queryParameters: {
          'rental': 'venue',
          if (query.trim().isNotEmpty) 'q': query.trim(),
          'property_type': ?propertyType,
          'country': ?country,
          'region': ?region,
          'city': ?city,
          'page': '$page',
          'page_size': '$pageSize',
        },
      ).toString(),
    )).body;
    final listings = [
      for (final item in (body['items'] as List?) ?? const [])
        Listing.fromApi(item as Map<String, dynamic>, apiBase: apiBase),
    ];
    return (
      listings: listings,
      total: (body['total'] as num?)?.toInt() ?? listings.length,
      totalPages: (body['total_pages'] as num?)?.toInt() ?? 1,
    );
  }

  /// The kinds of space that can be hired by the hour: the property types
  /// the API marks `hourly_bookable`, in its order.
  Future<List<({String code, String label})>> venueTypes() async {
    final body = (await _api.get('/v1/reference/property_types')).body;
    return [
      for (final t in (body['items'] as List?) ?? const [])
        if (t is Map<String, dynamic> && t['hourly_bookable'] == true)
          (
            code: '${t['code']}',
            label: t['label'] as String? ?? '${t['code']}',
          ),
    ];
  }

  /// One public listing, or null when it is not public (404 / 410).
  Future<Listing?> bySlug(String slug) async {
    try {
      final body = (await _api.get('/v1/listings/${Uri.encodeComponent(slug)}'))
          .body;
      return Listing.fromApi(
        body['listing'] as Map<String, dynamic>,
        apiBase: apiBase,
      );
    } on ApiFailure catch (failure) {
      if (failure.status == 404 || failure.status == 410) return null;
      rethrow;
    }
  }
}

/// Listings from the API, for Home, Search and the listing page. Offline,
/// the API client answers with this phone's last copy of the same request.
class ApiListingRepository implements ListingRepository {
  ApiListingRepository(this._api, this._search);

  final ApiClient _api;
  final ApiListingSearch _search;

  @override
  Future<ListingPage> page([
    ListingFilters filters = const ListingFilters(),
    int page = 1,
  ]) => _search.page(filters, page: page);

  @override
  Future<List<Listing>> search([
    ListingFilters filters = const ListingFilters(),
  ]) async => (await page(filters)).listings;

  @override
  Future<Listing?> bySlug(String slug) => _search.bySlug(slug);

  @override
  Future<List<SearchSuggestion>> suggest(String term) async {
    final q = term.trim();
    if (q.length < 2) return const [];
    try {
      final body = (await _api.get(
        Uri(path: '/v1/listings/suggest', queryParameters: {'q': q}).toString(),
      )).body;
      return [
        for (final item in (body['suggestions'] as List?) ?? const [])
          if (item is Map<String, dynamic> && item['label'] is String)
            (
              type: item['type'] as String? ?? '',
              label: item['label'] as String,
              value: item['value'] as String? ?? item['label'] as String,
            ),
      ];
    } on ApiFailure {
      return const []; // Suggestions are a help, never an error.
    }
  }

  @override
  Future<TrustSummary?> trust() async {
    try {
      return TrustSummary.fromJson((await _api.get('/v1/trust/summary')).body);
    } on ApiFailure {
      return null;
    }
  }
}
