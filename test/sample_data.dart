import 'dart:convert';
import 'dart:io';

import 'package:rightproperty365/core/format.dart';
import 'package:rightproperty365/core/terminology.dart';
import 'package:rightproperty365/features/directory/data/directory_repository.dart';
import 'package:rightproperty365/features/directory/data/profile.dart';
import 'package:rightproperty365/features/listings/data/api_listing_repository.dart';
import 'package:rightproperty365/features/listings/data/listing.dart';
import 'package:rightproperty365/features/listings/data/listing_repository.dart';

/// SAMPLE DATA FOR TESTS ONLY. The app itself reads listings and profiles
/// from the API; these serve test/fixtures/listings.json and
/// test/fixtures/directory.json through the same interfaces.

SampleListingRepository sampleListings() => SampleListingRepository.fromJson(
  File('test/fixtures/listings.json').readAsStringSync(),
);

SampleDirectoryRepository sampleDirectory() =>
    SampleDirectoryRepository.fromJson(
      File('test/fixtures/directory.json').readAsStringSync(),
      listings: sampleListings().listings,
    );

/// One entry of test/fixtures/listings.json.
Listing sampleListing(Map<String, dynamic> json) {
  final price = json['price'] as Map<String, dynamic>;
  final advertiser = json['advertiser'] as Map<String, dynamic>;
  final image = json['image'] as Map<String, dynamic>;
  return Listing(
    id: json['id'] as String,
    slug: json['slug'] as String,
    image: ListingImage(
      asset: 'assets/images/${image['file']}',
      alt: image['alt'] as String,
    ),
    reference: json['reference'] as String,
    listedBy: json['listedBy'] as String,
    publishedAt: DateTime.parse(json['publishedAt'] as String),
    title: json['title'] as String,
    deal: DealType.values.byName(json['deal'] as String),
    category: ListingCategory.values.byName(json['category'] as String),
    propertyType: json['propertyType'] as String,
    price: Money(price['amount'] as String, price['currency'] as String),
    pricePerMonth: json['pricePeriod'] == 'month',
    suburb: json['suburb'] as String,
    city: json['city'] as String,
    marketCode: json['marketCode'] as String,
    bedrooms: json['bedrooms'] as int?,
    bathrooms: json['bathrooms'] as int?,
    floorArea: json['floorArea'] as int?,
    landArea: json['landArea'] as int?,
    summary: json['summary'] as String,
    description: json['description'] as String,
    features: List<String>.from(json['features'] as List),
    advertiser: Advertiser(
      name: advertiser['name'] as String,
      kind: advertiser['kind'] == 'agency'
          ? AdvertiserKind.agency
          : AdvertiserKind.privateSeller,
      verified: advertiser['verified'] as bool,
    ),
    featured: json['featured'] as bool? ?? false,
  );
}

class SampleListingRepository implements ListingRepository {
  SampleListingRepository(this.listings);

  factory SampleListingRepository.fromJson(String source) =>
      SampleListingRepository([
        for (final listing in jsonDecode(source) as List)
          sampleListing(listing as Map<String, dynamic>),
      ]);

  final List<Listing> listings;

  /// What [suggest] and [trust] answer.
  List<SearchSuggestion> suggestions = const [];
  TrustSummary? summary;

  @override
  Future<ListingPage> page([
    ListingFilters filters = const ListingFilters(),
    int page = 1,
  ]) async => ListingPage(listings: listings.where(filters.matches).toList());

  @override
  Future<List<Listing>> search([
    ListingFilters filters = const ListingFilters(),
  ]) async => (await page(filters)).listings;

  @override
  Future<Listing?> bySlug(String slug) async {
    for (final listing in listings) {
      if (listing.slug == slug) return listing;
    }
    return null;
  }

  @override
  Future<List<SearchSuggestion>> suggest(String term) async => suggestions;

  @override
  Future<TrustSummary?> trust() async => summary;
}

/// The sample listings for browsing, with the (fake) API behind them for a
/// listing the sample does not have.
class SampleThenApiListingRepository implements ListingRepository {
  SampleThenApiListingRepository(this.sample, this.api);

  final SampleListingRepository sample;
  final ApiListingSearch api;

  @override
  Future<ListingPage> page([
    ListingFilters filters = const ListingFilters(),
    int page = 1,
  ]) => sample.page(filters, page);

  @override
  Future<List<Listing>> search([
    ListingFilters filters = const ListingFilters(),
  ]) => sample.search(filters);

  @override
  Future<Listing?> bySlug(String slug) async =>
      await sample.bySlug(slug) ?? await api.bySlug(slug);

  @override
  Future<List<SearchSuggestion>> suggest(String term) => sample.suggest(term);

  @override
  Future<TrustSummary?> trust() => sample.trust();
}

/// The Solicitors directory, used when the fixture does not define it.
const solicitorsDirectory = DirectoryInfo(
  kind: DirectoryKind.solicitors,
  title: Terms.solicitors,
  singular: Terms.solicitor,
  description: 'Solicitors and conveyancers for property transfers, leases, title checks and legal advice.',
);

/// One profile of test/fixtures/directory.json.
Profile sampleProfile(Map<String, dynamic> json) => Profile(
  slug: json['slug'] as String,
  kind: DirectoryKind.fromSlug(json['kind'] as String)!,
  name: json['name'] as String,
  role: json['role'] as String,
  tagline: json['tagline'] as String,
  about: json['about'] as String,
  city: json['city'] as String,
  areas: List<String>.from(json['areas'] as List),
  services: List<String>.from(json['services'] as List),
  category: json['category'] as String?,
  offerings: [
    for (final offering in (json['offerings'] as List?) ?? const [])
      Offering(offering['name'] as String, offering['description'] as String),
  ],
  verified: json['verified'] as bool,
  sponsored: json['sponsored'] as bool? ?? false,
  since: json['since'] as int?,
  agency: json['agencySlug'] == null
      ? null
      : ProfileRef(
          kind: DirectoryKind.agencies,
          slug: json['agencySlug'] as String,
          name: '',
        ),
);

class SampleDirectoryRepository implements DirectoryRepository {
  SampleDirectoryRepository({
    required this.infos,
    required this.profiles,
    required this.tradeOrder,
    this.listings = const [],
  });

  factory SampleDirectoryRepository.fromJson(
    String source, {
    List<Listing> listings = const [],
  }) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    // A kind this version of the app does not know is skipped, not a crash.
    bool known(dynamic item) =>
        DirectoryKind.fromSlug(item['kind'] as String?) != null;
    final infos = [
      for (final kind in (json['kinds'] as List).where(known))
        DirectoryInfo(
          kind: DirectoryKind.fromSlug(kind['kind'] as String)!,
          title:
              directoryTitles[kind['kind']]?.title ?? kind['title'] as String,
          singular:
              directoryTitles[kind['kind']]?.singular ??
              kind['singular'] as String,
          description: kind['description'] as String,
        ),
    ];
    // The Solicitors directory always exists, even before any are listed.
    if (!infos.any((d) => d.kind == DirectoryKind.solicitors)) {
      infos.add(solicitorsDirectory);
    }
    infos.sort((a, b) => a.kind.index.compareTo(b.kind.index));
    return SampleDirectoryRepository(
      infos: infos,
      profiles: [
        for (final profile in (json['profiles'] as List).where(known))
          sampleProfile(profile as Map<String, dynamic>),
      ],
      tradeOrder: List<String>.from(json['tradeOrder'] as List),
      listings: listings,
    );
  }

  final List<DirectoryInfo> infos;
  final List<Profile> profiles;
  final List<String> tradeOrder;

  /// The listings profiles are matched against.
  final List<Listing> listings;

  DirectoryInfo info(DirectoryKind kind) =>
      infos.firstWhere((directory) => directory.kind == kind);

  /// Sponsored profiles first, then alphabetical.
  List<Profile> profilesOf(DirectoryKind kind) =>
      profiles.where((profile) => profile.kind == kind).toList()..sort((a, b) {
        if (a.sponsored != b.sponsored) return a.sponsored ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

  Profile? profile(DirectoryKind kind, String slug) {
    for (final profile in profiles) {
      if (profile.kind == kind && profile.slug == slug) return profile;
    }
    return null;
  }

  /// Service providers grouped by trade, in the order trades are shown.
  List<TradeGroup> serviceCategories() {
    final groups = <String, List<Profile>>{};
    for (final profile in profilesOf(DirectoryKind.serviceProviders)) {
      groups
          .putIfAbsent(profile.category ?? 'Other services', () => [])
          .add(profile);
    }
    int rank(String category) {
      final index = tradeOrder.indexOf(category);
      return index < 0 ? tradeOrder.length : index;
    }

    final categories = groups.keys.toList()
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : a.compareTo(b);
      });
    return [
      for (final category in categories)
        TradeGroup(category, groups[category]!),
    ];
  }

  List<Profile> agentsOfAgency(Profile agency) => profiles
      .where(
        (p) => p.kind == DirectoryKind.agents && p.agencySlug == agency.slug,
      )
      .toList();

  Profile? agencyOfAgent(Profile agent) => agent.agencySlug == null
      ? null
      : profile(DirectoryKind.agencies, agent.agencySlug!);

  /// The listings an agency or agent is marketing.
  List<Listing> listingsFor(Profile profile) => switch (profile.kind) {
    DirectoryKind.agencies =>
      listings.where((l) => l.advertiser.name == profile.name).toList(),
    DirectoryKind.agents =>
      listings.where((l) => l.listedBy == profile.name).toList(),
    _ => const [],
  };

  @override
  Future<List<DirectoryInfo>> directories() async => [
    for (final i in infos)
      DirectoryInfo(
        kind: i.kind,
        title: i.title,
        singular: i.singular,
        description: i.description,
        count: profilesOf(i.kind).length,
      ),
  ];

  @override
  Future<DirectoryPage> ofKind(DirectoryKind kind, {int page = 1}) async {
    final profiles = profilesOf(kind);
    return DirectoryPage(
      info: info(kind),
      profiles: profiles,
      total: profiles.length,
    );
  }

  @override
  Future<ProfileDetail?> find(DirectoryKind kind, String slug) async {
    final found = profile(kind, slug);
    if (found == null) return null;
    final agency = agencyOfAgent(found);
    return ProfileDetail(
      profile: agency == null
          ? found
          : Profile(
              slug: found.slug,
              kind: found.kind,
              name: found.name,
              role: found.role,
              tagline: found.tagline,
              about: found.about,
              city: found.city,
              areas: found.areas,
              services: found.services,
              category: found.category,
              offerings: found.offerings,
              verified: found.verified,
              sponsored: found.sponsored,
              since: found.since,
              agency: agency.ref,
            ),
      agents: [for (final a in agentsOfAgency(found)) a.ref],
      listings: listingsFor(found),
    );
  }
}
