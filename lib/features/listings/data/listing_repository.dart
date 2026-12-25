import 'listing.dart';

/// One page of listings, with how many match in all.
class ListingPage {
  const ListingPage({
    required this.listings,
    this.page = 1,
    int? total,
    this.totalPages = 1,
  }) : total = total ?? listings.length;

  final List<Listing> listings;
  final int page;

  /// How many listings match, on every page together.
  final int total;
  final int totalPages;

  bool get hasMore => page < totalPages;
}

/// A place or word the search offers while someone types
/// (`GET /v1/listings/suggest`).
typedef SearchSuggestion = ({String type, String label, String value});

/// Where listings come from. Screens only know this interface.
abstract interface class ListingRepository {
  /// One page of the listings matching [filters], newest and featured as
  /// the API orders them.
  Future<ListingPage> page([
    ListingFilters filters = const ListingFilters(),
    int page = 1,
  ]);

  /// The first page of [page], as a list.
  Future<List<Listing>> search([
    ListingFilters filters = const ListingFilters(),
  ]);

  /// One public listing, or null when it is not public any more.
  Future<Listing?> bySlug(String slug);

  /// Places and words to offer for what was typed. Empty when there are
  /// none, and when they cannot be read.
  Future<List<SearchSuggestion>> suggest(String term);

  /// The public figures of the home page; null when they cannot be read.
  Future<TrustSummary?> trust();
}

/// How much on the platform is verified (`GET /v1/trust/summary`).
class TrustSummary {
  const TrustSummary({
    required this.publicListings,
    required this.verifiedAdvertisers,
  });

  static TrustSummary? fromJson(Map<String, dynamic> json) {
    final listings = (json['public_listings'] as num?)?.toInt();
    final advertisers = json['verified_advertisers'];
    if (listings == null || advertisers is! Map) return null;
    return TrustSummary(
      publicListings: listings,
      verifiedAdvertisers:
          ((advertisers['organisations'] as num?)?.toInt() ?? 0) +
          ((advertisers['direct_owners'] as num?)?.toInt() ?? 0),
    );
  }

  final int publicListings;

  /// Verified organisations and direct owners together.
  final int verifiedAdvertisers;
}
