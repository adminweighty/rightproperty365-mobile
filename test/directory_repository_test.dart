import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/core/api/offline.dart';
import 'package:rightproperty365/features/directory/data/directory_repository.dart';
import 'package:rightproperty365/features/directory/data/profile.dart';
import 'package:rightproperty365/features/directory/presentation/directory_screens.dart';
import 'package:rightproperty365/features/directory/presentation/profile_screen.dart';
import 'package:rightproperty365/features/listings/data/api_listing_repository.dart';
import 'package:rightproperty365/features/listings/data/listing.dart';
import 'package:rightproperty365/features/listings/data/listing_repository.dart';
import 'package:rightproperty365/features/listings/presentation/home_screen.dart';
import 'package:rightproperty365/features/listings/presentation/listing_detail_screen.dart';
import 'package:rightproperty365/features/listings/presentation/search_screen.dart';

import 'api_routes.dart';
import 'map_search_test.dart' show apiListing;
import 'support.dart';
import 'work_test.dart' show serve, settle;

/// The shapes below are the ones staging answered on 25 Dec 2026.
const kindsJson = {
  'kinds': [
    {
      'code': 'agencies',
      'label': 'Real Estate Agencies',
      'singular_label': 'Real Estate Agency',
      'description': 'Registered agencies.',
      'count': 6,
    },
    {
      'code': 'agents',
      'label': 'Independent Agents',
      'singular_label': 'Independent Agent',
      'description': 'Individual agents.',
      'count': 7,
    },
    {
      'code': 'a-future-kind',
      'label': 'Something new',
      'singular_label': 'New',
      'description': 'x',
      'count': 1,
    },
    {
      'code': 'service-providers',
      'label': 'Tradesmen',
      'singular_label': 'Tradesman',
      'description': 'Builders and plumbers.',
      'count': 15,
    },
  ],
};

const logo = {
  'url': '/v1/directory/agencies/sample-estates/logo?v=1',
  'width': 256,
  'height': 256,
};

Map<String, dynamic> profileJson({
  String kind = 'agencies',
  String slug = 'sample-estates',
  String name = 'Sample Estates',
  bool sponsored = true,
  Object? agency,
  Object? withLogo = logo,
}) => {
  'kind': kind,
  'slug': slug,
  'name': name,
  'role': 'Residential sales and lettings',
  'tagline': 'Homes in Harare.',
  'description': 'Sells and lets houses.',
  'city': {'code': 'harare', 'label': 'Harare'},
  'region': {'code': 'harare', 'label': 'Harare'},
  'country': {'code': 'ZW', 'name': 'Zimbabwe'},
  'areas': ['Borrowdale', 'Avondale'],
  'services': ['Residential sales', 'Valuations'],
  'offerings': <Object>[],
  'trade': null,
  'specialism': null,
  'verified': true,
  'sponsored': sponsored,
  'since': 2009,
  'logo': withLogo,
  'agency': agency,
  'listing_count': 6,
  'rating': {'average': null, 'count': 0},
  'updated_at': '2026-12-05T00:00:00Z',
};

const agencyRef = {
  'kind': 'agencies',
  'slug': 'sample-estates',
  'name': 'Sample Estates',
  'verified': true,
  'logo': logo,
};

Map<String, RouteAnswer> directoryRoutes() => {
  'GET /v1/directory': (_) => kindsJson,
  'GET /v1/directory/agencies': (request) {
    final page = request.url.queryParameters['page'];
    return {
      'kind': kindsJson['kinds']![0],
      'items': [
        if (page == '2')
          profileJson(slug: 'sample-realty', name: 'Sample Realty')
        else
          profileJson(),
      ],
      'page': int.parse(page ?? '1'),
      'page_size': 24,
      'total': 2,
      'total_pages': 2,
    };
  },
  'GET /v1/directory/agents': (_) => {
    'kind': kindsJson['kinds']![1],
    'items': <Object>[],
    'page': 1,
    'total': 0,
    'total_pages': 1,
  },
  'GET /v1/directory/agencies/sample-estates': (_) => {
    'profile': {
      ...profileJson(),
      'agents': [
        {
          'kind': 'agents',
          'slug': 'chipo-dube',
          'name': 'Chipo Dube',
          'verified': true,
          'logo': null,
        },
      ],
      'listings': [apiListing('07')],
    },
  },
  'GET /v1/directory/agents/chipo-dube': (_) => {
    'profile': profileJson(
      kind: 'agents',
      slug: 'chipo-dube',
      name: 'Chipo Dube',
      sponsored: false,
      agency: agencyRef,
      withLogo: null,
    ),
  },
  'GET /v1/directory/agencies/gone': (_) => apiError(410, 'GONE'),
};

/// The app's real repositories on a fake API.
TestServices live(Map<String, RouteAnswer> routes) {
  final test = TestServices(live: true);
  serve(test, routes);
  return test;
}

/// A widget announced as [label].
Finder labelled(String label) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == label,
);

void main() {
  group('the directory from the API', () {
    test(
      'reads the directories with their counts, skipping unknown kinds',
      () async {
        final (:api, :requests) = routedApi(directoryRoutes());
        final directory = ApiDirectoryRepository(
          api,
          apiBase: 'http://api.test',
        );
        final kinds = await directory.directories();
        expect(kinds.map((k) => k.kind), [
          DirectoryKind.agencies,
          DirectoryKind.agents,
          DirectoryKind.serviceProviders,
        ]);
        expect(kinds.first.title, 'Real Estate Agencies');
        expect(kinds.first.count, 6);
        expect(kinds.first.singular, 'Real Estate Agency');
        expect(requests.single.url.path, '/v1/directory');
      },
    );

    test('reads a page of profiles, and a profile with its agents and '
        'listings', () async {
      final (:api, :requests) = routedApi(directoryRoutes());
      final directory = ApiDirectoryRepository(api, apiBase: 'http://api.test');

      final page = await directory.ofKind(DirectoryKind.agencies);
      expect(page.info.title, 'Real Estate Agencies');
      expect(page.total, 2);
      expect(page.totalPages, 2);
      final agency = page.profiles.single;
      expect(agency.name, 'Sample Estates');
      expect(agency.city, 'Harare');
      expect(agency.about, 'Sells and lets houses.');
      expect(agency.areas, ['Borrowdale', 'Avondale']);
      expect(agency.sponsored, isTrue);
      expect(agency.since, 2009);
      expect(agency.listingCount, 6);
      expect(
        agency.logoUrl,
        'http://api.test/v1/directory/agencies/sample-estates/logo?v=1',
      );
      expect(requests.last.url.queryParameters, {
        'page': '1',
        'page_size': '24',
      });
      final second = await directory.ofKind(DirectoryKind.agencies, page: 2);
      expect(second.profiles.single.slug, 'sample-realty');
      expect(second.page, 2);

      final detail = (await directory.find(
        DirectoryKind.agencies,
        'sample-estates',
      ))!;
      expect(detail.agents.single.name, 'Chipo Dube');
      expect(detail.agents.single.kind, DirectoryKind.agents);
      expect(detail.listings.single.title, 'Listing 07');

      final agent = (await directory.find(DirectoryKind.agents, 'chipo-dube'))!;
      expect(agent.profile.agency!.name, 'Sample Estates');
      expect(agent.profile.agencySlug, 'sample-estates');
      expect(agent.profile.logoUrl, isNull);

      // Not public any more, and never listed: no profile, no error.
      expect(await directory.find(DirectoryKind.agencies, 'gone'), isNull);
      expect(await directory.find(DirectoryKind.agencies, 'nobody'), isNull);
    });

    test('a profile carries no contact details, whatever the API sends', () {
      final profile = Profile.fromApi({
        ...profileJson(),
        'phone': '+263770000000',
        'email': 'someone@example.com',
        'address': '1 Sample Road',
      }, apiBase: 'http://api.test')!;
      final shown = [
        profile.name,
        profile.role,
        profile.tagline,
        profile.about,
        profile.city,
        ...profile.areas,
        ...profile.services,
      ].join(' ');
      expect(shown, isNot(contains('263770000000')));
      expect(shown, isNot(contains('example.com')));
      expect(shown, isNot(contains('Sample Road')));
      expect(Profile.fromApi(const {'kind': 'nope'}, apiBase: ''), isNull);
      expect(Profile.fromApi(null, apiBase: ''), isNull);
    });

    test('other failures are thrown, and the public pages are kept for '
        'offline', () async {
      final (:api, requests: _) = routedApi({
        'GET /v1/directory': (_) => apiError(500, 'BOOM'),
      });
      final directory = ApiDirectoryRepository(api, apiBase: 'http://api.test');
      await expectLater(directory.directories(), throwsA(isA<ApiFailure>()));

      expect(keptOffline('/v1/directory'), isTrue);
      expect(keptOffline('/v1/directory/agencies?page=1'), isTrue);
      expect(keptOffline('/v1/directory/agencies/sample-estates'), isTrue);
      expect(keptOffline('/v1/trust/summary'), isTrue);
      expect(keptOffline('/v1/listings?page=1&page_size=48'), isTrue);
      expect(keptOffline('/v1/business-enquiries'), isFalse);
    });
  });

  group('listings from the API', () {
    test('pages, suggestions, the figures and a listing', () async {
      final (:api, :requests) = routedApi({
        'GET /v1/listings': (request) => {
          'items': [
            apiListing(
              request.url.queryParameters['page'] == '2' ? '02' : '01',
            ),
          ],
          'page': int.parse(request.url.queryParameters['page'] ?? '1'),
          'page_size': 48,
          'total': 60,
          'total_pages': 2,
        },
        'GET /v1/listings/listing-01': (_) => {
          'listing': {
            ...apiListing('01'),
            'advertiser': {
              'type': 'agency',
              'name': 'Sample Estates',
              'verified': true,
              'agency': agencyRef,
              'agent': {
                'kind': 'agents',
                'slug': 'chipo-dube',
                'name': 'Chipo Dube',
                'verified': true,
                'logo': null,
              },
            },
          },
        },
        'GET /v1/listings/suggest': (_) => {
          'suggestions': [
            {'type': 'city', 'label': 'Harare', 'value': 'harare'},
            {'type': 'region', 'label': 'Harare, Zimbabwe', 'value': 'harare'},
          ],
        },
        'GET /v1/trust/summary': (_) => {
          'verified_advertisers': {'organisations': 32, 'direct_owners': 4},
          'public_listings': 26,
        },
      });
      final listings = ApiListingRepository(
        api,
        ApiListingSearch(api, apiBase: 'http://api.test'),
      );

      final first = await listings.page(
        const ListingFilters(deal: DealType.rent, query: ' harare '),
      );
      expect(first.listings.single.slug, 'listing-01');
      expect(first.total, 60);
      expect(first.hasMore, isTrue);
      expect(requests.last.url.queryParameters, {
        'q': 'harare',
        'deal': 'rent',
        'page': '1',
        'page_size': '48',
      });
      final second = await listings.page(const ListingFilters(), 2);
      expect(second.listings.single.slug, 'listing-02');
      expect(second.hasMore, isFalse);
      expect((await listings.search()).single.slug, 'listing-01');

      final listing = (await listings.bySlug('listing-01'))!;
      expect(listing.agencyProfile!.slug, 'sample-estates');
      expect(listing.agencyProfile!.logoUrl, startsWith('http://api.test/v1/'));
      expect(listing.agentProfile!.name, 'Chipo Dube');
      expect(await listings.bySlug('nope'), isNull);

      final suggestions = await listings.suggest('har');
      expect(suggestions.first, (
        type: 'city',
        label: 'Harare',
        value: 'harare',
      ));
      // One letter is not asked about.
      final before = requests.length;
      expect(await listings.suggest('h'), isEmpty);
      expect(requests.length, before);

      final trust = (await listings.trust())!;
      expect(trust.publicListings, 26);
      expect(trust.verifiedAdvertisers, 36);
    });

    test('suggestions and the figures never fail the page', () async {
      final (:api, requests: _) = routedApi({});
      final listings = ApiListingRepository(
        api,
        ApiListingSearch(api, apiBase: 'http://api.test'),
      );
      expect(await listings.suggest('harare'), isEmpty);
      expect(await listings.trust(), isNull);
      expect(TrustSummary.fromJson(const {}), isNull);
      await expectLater(listings.page(), throwsA(isA<ApiFailure>()));
    });
  });

  group('the screens on live data', () {
    final listingRoutes = <String, RouteAnswer>{
      'GET /v1/listings': (request) {
        final page = request.url.queryParameters['page'] ?? '1';
        return {
          'items': [apiListing(page == '2' ? '02' : '01')],
          'page': int.parse(page),
          'total': 2,
          'total_pages': 2,
        };
      },
      'GET /v1/listings/suggest': (_) => {
        'suggestions': [
          {'type': 'city', 'label': 'Harare', 'value': 'harare'},
        ],
      },
      'GET /v1/trust/summary': (_) => {
        'verified_advertisers': {'organisations': 32, 'direct_owners': 4},
        'public_listings': 26,
      },
      'GET /v1/listings/listing-01': (_) => {
        'listing': {
          ...apiListing('01'),
          'advertiser': {
            'type': 'agency',
            'name': 'Sample Estates',
            'verified': true,
            'agency': agencyRef,
            'display': {'name': 'Sample Estates'},
            'agent_display': {'name': 'Chipo Dube'},
          },
        },
      },
    };

    testWidgets('Home shows the API listings, figures and directories', (
      tester,
    ) async {
      final test = live({...directoryRoutes(), ...listingRoutes});
      await pumpInApp(
        tester,
        test,
        const HomeScreen(),
        size: const Size(390, 6000),
      );
      await settle(tester);
      expect(find.text('Listing 01'), findsWidgets);
      expect(labelled('26 properties'), findsOneWidget);
      expect(labelled('36 verified advertisers'), findsOneWidget);
      expect(find.text('Real Estate Agencies'), findsOneWidget);
      expect(find.text('Tradesmen'), findsOneWidget);
      expect(find.textContaining('sample data'), findsNothing);
    });

    testWidgets('Home still opens when the directory and figures fail', (
      tester,
    ) async {
      final test = live({
        'GET /v1/listings': listingRoutes['GET /v1/listings']!,
      });
      await pumpInApp(
        tester,
        test,
        const HomeScreen(),
        size: const Size(390, 6000),
      );
      await settle(tester);
      expect(find.text('Listing 01'), findsWidgets);
      expect(labelled('2 properties'), findsOneWidget);
    });

    testWidgets('Home says so when listings cannot be loaded, and retries', (
      tester,
    ) async {
      var fail = true;
      final test = live({
        'GET /v1/listings': (request) => fail
            ? apiError(500, 'BOOM')
            : listingRoutes['GET /v1/listings']!(request),
      });
      await pumpInApp(tester, test, const HomeScreen());
      await settle(tester);
      expect(find.text('We could not load this'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.text('Listing 01'), findsWidgets);
    });

    testWidgets('Search counts every match, loads more and suggests places', (
      tester,
    ) async {
      final test = live(listingRoutes);
      await pumpInApp(
        tester,
        test,
        const SearchScreen(),
        size: const Size(390, 3000),
      );
      await settle(tester);
      expect(find.text('2 properties found'), findsOneWidget);
      expect(find.text('Listing 01'), findsOneWidget);
      expect(find.text('Listing 02'), findsNothing);
      // Short stays are searched in the list too.
      expect(find.text('Short stay'), findsOneWidget);

      await tester.tap(find.byKey(const Key('search-more')));
      await settle(tester);
      expect(find.text('Listing 02'), findsOneWidget);
      expect(find.byKey(const Key('search-more')), findsNothing);

      await tester.enterText(find.byType(TextField), 'har');
      await tester.pump(const Duration(milliseconds: 350));
      await settle(tester);
      expect(find.byKey(const Key('suggestion-city-harare')), findsOneWidget);
      await tester.tap(find.byKey(const Key('suggestion-city-harare')));
      await settle(tester);
      expect(find.byKey(const Key('search-suggestions')), findsNothing);
      final asked = test.workRequests.lastWhere(
        (r) => r.url.path == '/v1/listings',
      );
      expect(asked.url.queryParameters['q'], 'Harare');
      expect(asked.url.queryParameters['page'], '1');
    });

    testWidgets('a listing links to its agency page', (tester) async {
      final test = live({...directoryRoutes(), ...listingRoutes});
      tester.view.physicalSize = const Size(390, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = buildRouter();
      await tester.pumpWidget(appWith(test, router));
      await settle(tester);
      router.push(Routes.listing('listing-01'));
      await settle(tester);
      expect(find.byType(ListingDetailScreen), findsOneWidget);
      final agency = find.text('Sample Estates').last;
      await tester.ensureVisible(agency);
      await tester.tap(agency);
      await settle(tester);
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('Sells and lets houses.'), findsOneWidget);
    });

    testWidgets('the directory lists the kinds, a page of profiles and more', (
      tester,
    ) async {
      final test = live(directoryRoutes());
      await pumpInApp(tester, test, const DirectoryHubScreen());
      await settle(tester);
      expect(find.text('Real Estate Agencies'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(find.textContaining('sample data'), findsNothing);

      await pumpInApp(
        tester,
        test,
        const DirectoryListScreen(kind: DirectoryKind.agencies),
        size: const Size(390, 3000),
      );
      await settle(tester);
      expect(find.text('2 listed'), findsOneWidget);
      expect(find.text('Sample Estates'), findsOneWidget);
      expect(find.text('Sponsored'), findsOneWidget);
      await tester.tap(find.byKey(const Key('directory-more')));
      await settle(tester);
      expect(find.text('Sample Realty'), findsOneWidget);
      expect(find.byKey(const Key('directory-more')), findsNothing);
    });

    testWidgets('an empty directory, a missing profile and a failed load', (
      tester,
    ) async {
      var fail = true;
      final test = live({
        ...directoryRoutes(),
        'GET /v1/directory/agents/chipo-dube': (request) => fail
            ? apiError(500, 'BOOM')
            : directoryRoutes()['GET /v1/directory/agents/chipo-dube']!(
                request,
              ),
      });
      await pumpInApp(
        tester,
        test,
        const DirectoryListScreen(kind: DirectoryKind.agents),
      );
      await settle(tester);
      expect(find.text('No Independent Agents listed yet'), findsOneWidget);

      await pumpInApp(
        tester,
        test,
        const ProfileScreen(kind: DirectoryKind.agencies, slug: 'gone'),
      );
      await settle(tester);
      expect(find.text('We could not find that profile'), findsOneWidget);

      await pumpInApp(
        tester,
        test,
        const ProfileScreen(kind: DirectoryKind.agents, slug: 'chipo-dube'),
        size: const Size(390, 3000),
      );
      await settle(tester);
      expect(find.text('We could not load this'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.text('Chipo Dube'), findsOneWidget);
      expect(find.textContaining('at Sample Estates'), findsOneWidget);
    });

    testWidgets('a profile shows its agents and listings, and no contact '
        'details', (tester) async {
      final test = live(directoryRoutes());
      await pumpInApp(
        tester,
        test,
        const ProfileScreen(
          kind: DirectoryKind.agencies,
          slug: 'sample-estates',
        ),
        size: const Size(390, 6000),
      );
      await settle(tester);
      expect(find.text('Sample Estates'), findsWidgets);
      expect(find.byKey(const Key('profile-agent-chipo-dube')), findsOneWidget);
      expect(find.text('Listing 07'), findsOneWidget);
      expect(find.textContaining('@'), findsNothing);
      expect(find.textContaining('+263'), findsNothing);
      expect(find.text('Send an enquiry to Sample Estates'), findsOneWidget);
    });
  });
}
