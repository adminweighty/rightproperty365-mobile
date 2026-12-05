import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/terminology.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/setup/reference_data.dart';
import 'package:rightproperty365/features/auth/data/auth_models.dart';
import 'package:rightproperty365/features/directory/data/profile.dart';
import 'package:rightproperty365/features/directory/presentation/directory_screens.dart';
import 'package:rightproperty365/features/listings/data/listing.dart';
import 'package:rightproperty365/features/listings/presentation/search_screen.dart';
import 'package:rightproperty365/features/portal/portal_nav.dart';
import 'package:rightproperty365/features/tradesmen/my_services_screen.dart';
import 'package:rightproperty365/features/tradesmen/tradesmen_repository.dart';
import 'package:rightproperty365/features/tradesmen/tradesmen_screens.dart';
import 'package:rightproperty365/features/workspace/workspace.dart';

import 'map_search_test.dart' show apiListing;
import 'support.dart';
import 'work_test.dart' show bodyOf, failure, serve, settle;

final catalogue = {
  'categories': [
    {
      'code': 'plumbing-services',
      'label': 'Plumbing Services',
      'description': 'Pipes, geysers and drains.',
      'count': 2,
      'services': [
        {'code': 'plumbing', 'label': 'Plumbing', 'count': 2},
        {'code': 'geysers', 'label': 'Geyser repairs', 'count': 1},
      ],
    },
    {
      'code': 'electrical-services',
      'label': 'Electrical Services',
      'description': '',
      'count': 1,
      'services': [
        {'code': 'wiring', 'label': 'Wiring', 'count': 1},
      ],
    },
  ],
};

Map<String, dynamic> tradesmanJson(
  String slug, {
  String kind = 'service-providers',
  bool sponsored = false,
}) => {
  'kind': kind,
  'slug': slug,
  'name': 'Sample $slug',
  'role': 'Plumber',
  'tagline': 'Fast and tidy',
  'description': 'We fix pipes and geysers.',
  'city': {'code': 'harare', 'label': 'Harare'},
  'region': {'code': 'harare-province', 'label': 'Harare Province'},
  'country': {'code': 'ZW', 'name': 'Zimbabwe'},
  'verified': true,
  'sponsored': sponsored,
  'logo': null,
  'rating': {'average': '4.5', 'count': 2},
  'offered_services': [
    {
      'code': 'plumbing',
      'label': 'Plumbing',
      'category': {'code': 'plumbing-services', 'label': 'Plumbing Services'},
    },
    {
      'code': 'geysers',
      'label': 'Geyser repairs',
      'category': {'code': 'plumbing-services', 'label': 'Plumbing Services'},
    },
  ],
};

Map<String, dynamic> page(
  List<Map<String, dynamic>> items, {
  int p = 1,
  int pages = 1,
}) => {
  'items': items,
  'page': p,
  'page_size': 12,
  'total': pages > 1 ? 13 : items.length,
  'total_pages': pages,
};

Map<String, dynamic> mine({
  bool eligible = true,
  String? reason,
  bool listed = false,
  bool needsBusiness = false,
  bool public = true,
  List<Map<String, dynamic>> services = const [],
}) => {
  'eligible': eligible,
  'reason': reason,
  'listed': listed,
  'needs_business': needsBusiness,
  'profile': needsBusiness
      ? null
      : {
          'kind': 'agencies',
          'slug': 'sample-estates',
          'name': 'Sample Estates',
          'public': public,
        },
  'services': services,
  'limits': {'services': 20, 'name': 120, 'description': 2000},
};

const plumbing = {
  'code': 'plumbing',
  'label': 'Plumbing',
  'category': {'code': 'plumbing-services', 'label': 'Plumbing Services'},
  'active': true,
};

final countries = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
    {'code': 'ZA', 'name': 'South Africa', 'currency_code': 'ZAR'},
  ],
};

Iterable<http.Request> sent(TestServices test, String method, String path) =>
    test.workRequests.where((r) => r.method == method && r.url.path == path);

Future<void> pickInSheet(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(BottomSheet), matching: find.text(label)),
  );
  await settle(tester);
}

void main() {
  setUp(forgetAdminCountries);

  group('Rentals & Short-Lets', () {
    test('the section is renamed; the stored code stays rent', () {
      expect(DealType.rent.sectionLabel, 'Rentals & Short-Lets');
      expect(DealType.rent.label, 'To rent');
      expect(DealType.rent.name, 'rent');
    });

    test('the tabs map to rental=let|long|short, only with deal=rent', () {
      expect(RentalTab.values.map((t) => t.code), ['let', 'long', 'short']);
      expect(RentalTab.fromCode('short'), RentalTab.short);
      expect(RentalTab.fromCode('venue'), isNull);
      expect(
        const ListingFilters(
          deal: DealType.rent,
          rental: RentalTab.all,
        ).apiQuery['rental'],
        'let',
      );
      expect(
        const ListingFilters(
          deal: DealType.sale,
          rental: RentalTab.short,
        ).apiQuery.containsKey('rental'),
        isFalse,
      );
      expect(
        Routes.search(deal: DealType.rent, rental: RentalTab.short),
        '/search?deal=rent&rental=short',
      );
      expect(
        Routes.search(deal: DealType.sale, rental: RentalTab.short),
        '/search?deal=sale',
      );
    });

    test('a card says which kind of rental, and per what', () {
      Listing listing(String? kind, {String category = 'residential'}) =>
          Listing.fromApi({
            ...apiListing('01', category: category),
            'price_period': null,
            'rental_kind': kind,
          }, apiBase: 'http://api.test');
      expect(listing('long').dealBadge, 'Long-term rental');
      expect(listing('short').dealBadge, 'Short-let');
      expect(listing('short').pricePer, 'per night');
      expect(listing('venue').dealBadge, 'Venue');
      expect(listing('venue').pricePer, 'per hour');
      // An older API with no rental_kind: a short stay is still a short-let.
      expect(
        listing(null, category: 'short-stay').rentalKind,
        RentalKind.short,
      );
      expect(listing(null).rentalKind, RentalKind.long);
    });

    testWidgets('the search screen offers All, Long-term and Short-lets', (
      tester,
    ) async {
      final test = TestServices();
      await pumpInApp(
        tester,
        test,
        const SearchScreen(initial: ListingFilters(deal: DealType.rent)),
      );
      await settle(tester);
      expect(find.text('Rentals & Short-Lets'), findsWidgets);
      expect(find.byKey(const Key('rental-tab-let')), findsOneWidget);
      expect(
        find.text('Long-term rentals and short-lets together'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('rental-tab-short')));
      await settle(tester);
      expect(find.text('Let by the night'), findsOneWidget);
      // Only short-lets are left: no long-term badge on any card.
      expect(find.text('Long-term rental'), findsNothing);
      expect(find.byKey(const Key('rental-venues')), findsOneWidget);
    });

    testWidgets('no tabs for a sale', (tester) async {
      final test = TestServices();
      await pumpInApp(
        tester,
        test,
        const SearchScreen(initial: ListingFilters(deal: DealType.sale)),
      );
      await settle(tester);
      expect(find.byKey(const Key('rental-tab-let')), findsNothing);
    });
  });

  group('Hosts and Tradesmen in the directory', () {
    test('are labelled Hosts and Tradesmen', () {
      expect(directoryTitles['hosts']?.title, 'Hosts');
      expect(directoryTitles['service-providers']?.title, 'Tradesmen');
      expect(directoryTitles['service-providers']?.singular, 'Tradesman');
    });

    testWidgets('the hub opens the live Tradesmen screen, once', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/tradesmen': (_) => page([tradesmanJson('plumbers')]),
        'GET /v1/countries': (_) => countries,
      });
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = buildRouter();
      await tester.pumpWidget(appWith(test, router));
      await settle(tester);
      router.go(Routes.directory);
      await settle(tester);
      expect(find.byType(DirectoryHubScreen), findsOneWidget);
      expect(find.text('Tradesmen'), findsOneWidget);
      expect(find.text('Hosts'), findsOneWidget);
      expect(find.text('Hosts and Venues'), findsNothing);
      await tester.tap(find.text('Tradesmen'));
      await settle(tester);
      expect(find.byType(TradesmenScreen), findsOneWidget);
    });
  });

  group('the Tradesmen directory', () {
    testWidgets('lists, filters by category and service, and pages', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/countries': (_) => countries,
        'GET /v1/tradesmen': (request) =>
            request.url.queryParameters['page'] == '2'
            ? page([tradesmanJson('second')], p: 2, pages: 2)
            : page([
                tradesmanJson('plumbers', sponsored: true),
                tradesmanJson('agency', kind: 'agencies'),
              ], pages: 2),
      });
      await pumpInApp(tester, test, const TradesmenScreen());
      await settle(tester);

      expect(find.byKey(const Key('tradesmen-heading')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('tradesmen-heading'))).data,
        'Tradesmen',
      );
      expect(
        find.byKey(const Key('tradesman-service-providers-plumbers')),
        findsOneWidget,
      );
      // An agency that opted in keeps its own kind.
      expect(
        find.byKey(const Key('tradesman-agencies-agency')),
        findsOneWidget,
      );
      expect(find.text('Sponsored'), findsOneWidget);
      expect(
        find.textContaining('sponsored profiles are shown first'),
        findsOneWidget,
      );
      // No contact details anywhere.
      expect(find.textContaining('@'), findsNothing);

      await tester.tap(find.byKey(const Key('tradesmen-more')));
      await settle(tester);
      expect(
        find.byKey(const Key('tradesman-service-providers-second')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('tradesmen-more')), findsNothing);

      await tester.tap(
        find.byKey(const Key('tradesmen-category-plumbing-services')),
      );
      await settle(tester);
      final byCategory = sent(test, 'GET', '/v1/tradesmen').last;
      expect(byCategory.url.queryParameters['category'], 'plumbing-services');
      expect(byCategory.url.queryParameters['page'], '1');
      expect(find.text('Pipes, geysers and drains.'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('tradesmen-heading'))).data,
        'Plumbing Services',
      );

      // Service and place are folded away until asked for.
      expect(find.byKey(const Key('tradesmen-service')), findsNothing);
      expect(find.byKey(const Key('tradesmen-country')), findsNothing);
      await tester.tap(find.byKey(const Key('tradesmen-filters')));
      await settle(tester);

      await tester.tap(find.byKey(const Key('tradesmen-service')));
      await settle(tester);
      await pickInSheet(tester, 'Wiring (1)');
      final byService = sent(test, 'GET', '/v1/tradesmen').last;
      expect(byService.url.queryParameters['service'], 'wiring');
      // A service names its category.
      expect(byService.url.queryParameters['category'], 'electrical-services');

      await tester.tap(find.byKey(const Key('tradesmen-country')));
      await settle(tester);
      await pickInSheet(tester, 'Zimbabwe');
      expect(
        sent(test, 'GET', '/v1/tradesmen').last.url.queryParameters['country'],
        'ZW',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('tradesmen-heading'))).data,
        'Wiring in Zimbabwe',
      );

      await tester.enterText(find.byKey(const Key('tradesmen-q')), 'geyser');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(
        sent(test, 'GET', '/v1/tradesmen').last.url.queryParameters['q'],
        'geyser',
      );
    });

    testWidgets('a phone shows tradesmen on the first screen, with ten '
        'categories in one row', (tester) async {
      final test = TestServices();
      final names = [
        'Building and Construction Services',
        'Security Services',
        'Interior Design',
        'Architects and Surveyors',
        'Plumbing Services',
        'Electrical Services',
        'Property Maintenance',
        'Landscaping and Gardening',
        'Cleaning Services',
        'Legal and Professional Services',
      ];
      serve(test, {
        'GET /v1/tradesmen/services': (_) => {
          'categories': [
            for (final (i, name) in names.indexed)
              {
                'code': 'category-$i',
                'label': name,
                'description': '',
                'count': 3,
                'services': [
                  {'code': 'service-$i', 'label': 'Service $i', 'count': 3},
                ],
              },
          ],
        },
        'GET /v1/tradesmen': (_) => page([tradesmanJson('plumbers')]),
      });
      const phone = Size(390, 844);
      await pumpInApp(tester, test, const TradesmenScreen(), size: phone);
      await settle(tester);
      expect(tester.takeException(), isNull);

      // Every category sits in one row, however many there are.
      final rows = {
        for (var i = 0; i < names.length; i++)
          tester
              .getTopLeft(find.byKey(Key('tradesmen-category-category-$i')))
              .dy,
      };
      expect(rows, hasLength(1));

      // The first tradesman starts on the first screen, without scrolling.
      final card = find.byKey(
        const Key('tradesman-service-providers-plumbers'),
      );
      expect(card, findsOneWidget);
      expect(tester.getTopLeft(card).dy, lessThan(phone.height));

      // A category off the edge is reached by scrolling the row sideways.
      final last = find.byKey(const Key('tradesmen-category-category-9'));
      await tester.dragUntilVisible(
        last,
        find.byKey(const Key('tradesmen-categories')),
        const Offset(-300, 0),
      );
      await settle(tester);
      await tester.tap(last);
      await settle(tester);
      expect(
        sent(test, 'GET', '/v1/tradesmen').last.url.queryParameters['category'],
        'category-9',
      );
    });

    testWidgets('opened for one service, the filters start unfolded', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/tradesmen': (_) => page([tradesmanJson('plumbers')]),
      });
      await pumpInApp(tester, test, const TradesmenScreen(service: 'wiring'));
      await settle(tester);
      expect(find.byKey(const Key('tradesmen-service')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tradesmen-filters')));
      await settle(tester);
      expect(find.byKey(const Key('tradesmen-service')), findsNothing);
    });

    testWidgets('says so when nobody matches, and clears the filters', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/tradesmen': (_) => page([]),
      });
      await pumpInApp(tester, test, const TradesmenScreen(service: 'wiring'));
      await settle(tester);
      expect(find.byKey(const Key('tradesmen-empty')), findsOneWidget);
      expect(
        find.text('Try another service or place, or clear the filters.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Clear filters').last);
      await settle(tester);
      final last = sent(test, 'GET', '/v1/tradesmen').last;
      expect(last.url.queryParameters.containsKey('service'), isFalse);
    });

    testWidgets('an error offers to try again', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/tradesmen/services': (_) => failure(503, 'UNAVAILABLE'),
      });
      await pumpInApp(tester, test, const TradesmenScreen());
      await settle(tester);
      expect(find.byKey(const Key('tradesmen-error')), findsOneWidget);
      serve(test, {
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/tradesmen': (_) => page([tradesmanJson('plumbers')]),
      });
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(
        find.byKey(const Key('tradesman-service-providers-plumbers')),
        findsOneWidget,
      );
    });

    testWidgets('works at 200% text', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/tradesmen': (_) => page([tradesmanJson('plumbers')]),
      });
      await pumpInApp(
        tester,
        test,
        const TradesmenScreen(),
        textScale: 2,
        size: const Size(390, 5000),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('tradesman-service-providers-plumbers')),
        findsOneWidget,
      );
    });

    testWidgets('a profile shows its services and takes an enquiry', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/directory/agencies/sample-estates': (_) => {
          'profile': {
            ...tradesmanJson('sample-estates', kind: 'agencies'),
            'offered_services': null,
            'tradesman': {
              'services': [plumbing],
            },
          },
        },
      });
      final router = buildRouter();
      await tester.pumpWidget(appWith(test, router));
      await settle(tester);
      router.push(Routes.tradesman('agencies', 'sample-estates'));
      await settle(tester);
      expect(find.text('Services offered'), findsOneWidget);
      expect(find.byKey(const Key('offered-plumbing')), findsOneWidget);
      expect(find.text('Plumbing Services'), findsOneWidget);
      expect(find.byKey(const Key('tradesman-place')), findsOneWidget);
      expect(find.text('Harare, Zimbabwe'), findsOneWidget);
      expect(
        find.textContaining('No phone number or email address'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('tradesman-enquire')));
      await settle(tester);
      expect(find.text('Send an enquiry'), findsWidgets);
    });

    testWidgets('a profile that is not listed says so', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/directory/service-providers/gone': (_) =>
            failure(404, 'NOT_FOUND'),
      });
      await pumpInApp(
        tester,
        test,
        const TradesmanProfileScreen(kind: 'service-providers', slug: 'gone'),
      );
      await settle(tester);
      expect(find.byKey(const Key('tradesman-not-found')), findsOneWidget);
    });

    test('a profile is the enquiry recipient with its own kind', () {
      final t = Tradesman.fromJson(
        tradesmanJson('agency', kind: 'agencies'),
        apiBase: 'http://api.test',
      );
      final recipient = t.toRecipient();
      expect(recipient.kind, DirectoryKind.agencies);
      expect(recipient.slug, 'agency');
      expect(t.place, 'Harare, Zimbabwe');
      expect(t.servicesByCategory.keys, ['Plumbing Services']);
      expect(TradesmenFilters(category: 'x', q: '  ').query, {'category': 'x'});
    });
  });

  group('List My Services in the Tradesmen Directory', () {
    test('is offered to every role but the seeker\'s', () {
      expect(mayListServices(testUser), isTrue);
      expect(
        mayListServices(
          const User(
            id: 'u',
            name: 'Seeker',
            email: 's@example.test',
            emailVerified: true,
            accountRoles: [
              AccountRole('CONSUMER', 'ACTIVE'),
              AccountRole('TENANT', 'ACTIVE'),
            ],
          ),
        ),
        isFalse,
      );
      expect(
        mayListServices(
          const User(
            id: 'u',
            name: 'Landlord',
            email: 'l@example.test',
            emailVerified: true,
            accountRoles: [AccountRole('LANDLORD', 'ACTIVE')],
          ),
        ),
        isTrue,
      );
      final pages = [
        for (final g in portalGroups(Workspace.fromJson(const {}), testUser))
          for (final p in g.pages) p.id,
      ];
      expect(pages, contains('my-services'));
    });

    testWidgets('a seeker is told it is for people who offer a service', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) =>
            mine(eligible: false, reason: 'SEEKER_ONLY'),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      expect(
        find.text('This is for people who offer a service'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('my-services-save')), findsNothing);
    });

    testWidgets('a role being verified is told to wait', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) =>
            mine(eligible: false, reason: 'ROLE_NOT_VERIFIED'),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      expect(find.text('Your role is still being verified'), findsOneWidget);
    });

    testWidgets('opts in with several services, grouped and searchable', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) => mine(),
        'GET /v1/tradesmen/services': (_) => catalogue,
        'PUT /v1/me/tradesman-listing': (request) => mine(
          listed: true,
          services: [
            for (final code in bodyOf(request)['services'] as List)
              {...plumbing, 'code': code},
          ],
        ),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      expect(find.text(myServicesTitle), findsOneWidget);
      expect(find.text('Not listed'), findsOneWidget);

      // Nothing chosen: refused before asking the API.
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(find.text('Choose at least one service.'), findsOneWidget);
      expect(sent(test, 'PUT', '/v1/me/tradesman-listing'), isEmpty);

      await tester.tap(find.byKey(const Key('my-services-choose')));
      await settle(tester);
      // Grouped under the categories.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Electrical Services'),
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('select-search')), 'geyser');
      await settle(tester);
      expect(find.byKey(const Key('multi-option-plumbing')), findsNothing);
      await tester.tap(find.byKey(const Key('multi-option-geysers')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('select-search')), '');
      await settle(tester);
      await tester.tap(find.byKey(const Key('multi-option-wiring')));
      await settle(tester);
      expect(find.text('2 of 20 chosen'), findsOneWidget);
      await tester.tap(find.byKey(const Key('multi-done')));
      await settle(tester);
      expect(find.byKey(const Key('my-service-geysers')), findsOneWidget);
      expect(find.byKey(const Key('my-service-wiring')), findsOneWidget);

      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PUT', '/v1/me/tradesman-listing').single), {
        'services': ['geysers', 'wiring'],
      });
      expect(
        find.text('Your services are listed in the Tradesmen directory.'),
        findsOneWidget,
      );
      expect(find.text('Listed'), findsOneWidget);
      expect(find.byKey(const Key('my-services-leave')), findsOneWidget);
    });

    testWidgets('shows the API refusal of a service', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) =>
            mine(listed: true, services: [plumbing]),
        'GET /v1/tradesmen/services': (_) => catalogue,
        'PUT /v1/me/tradesman-listing': (_) => failure(
          400,
          'VALIDATION_FAILED',
          fields: {'services': 'contains a service that is not offered'},
        ),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      expect(find.text('Save changes'), findsOneWidget);
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(
        find.text('Contains a service that is not offered.'),
        findsOneWidget,
      );
    });

    testWidgets('a 403 shows why the account cannot list', (tester) async {
      final test = TestServices();
      var calls = 0;
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) => ++calls == 1
            ? mine(services: [plumbing])
            : mine(eligible: false, reason: 'ROLE_NOT_VERIFIED'),
        'GET /v1/tradesmen/services': (_) => catalogue,
        'PUT /v1/me/tradesman-listing': (_) =>
            failure(403, 'TRADESMEN_NOT_ELIGIBLE'),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(find.text('Your role is still being verified'), findsOneWidget);
      expect(find.text('API says TRADESMEN_NOT_ELIGIBLE'), findsOneWidget);
    });

    testWidgets('with no profile, sends the business details', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) =>
            mine(needsBusiness: true, services: [plumbing]),
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/countries': (_) => countries,
        'PUT /v1/me/tradesman-listing': (_) =>
            mine(listed: true, services: [plumbing]),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(
        find.text('Enter the name your business trades under.'),
        findsOneWidget,
      );
      expect(
        find.text('Say what you do, in a sentence or two.'),
        findsOneWidget,
      );
      expect(find.text('Choose the country you work in.'), findsOneWidget);
      expect(sent(test, 'PUT', '/v1/me/tradesman-listing'), isEmpty);

      await tester.enterText(
        find.byKey(const Key('my-services-name')),
        'Tendai Plumbing',
      );
      await tester.enterText(
        find.byKey(const Key('my-services-description')),
        'Pipes and geysers.',
      );
      await tester.tap(find.byKey(const Key('my-services-country')));
      await settle(tester);
      await pickInSheet(tester, 'Zimbabwe');
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(find.text('Enter your city or town.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('my-services-city')),
        'Harare',
      );
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PUT', '/v1/me/tradesman-listing').single), {
        'services': ['plumbing'],
        'business': {
          'name': 'Tendai Plumbing',
          'description': 'Pipes and geysers.',
          'country': 'ZW',
          'city_name': 'Harare',
        },
      });
    });

    testWidgets('opts out, keeping the selection', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) =>
            mine(listed: true, services: [plumbing]),
        'GET /v1/tradesmen/services': (_) => catalogue,
        'DELETE /v1/me/tradesman-listing': (_) => http.Response('', 204),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('my-services-leave')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('my-services-leave-confirm')));
      await settle(tester);
      expect(sent(test, 'DELETE', '/v1/me/tradesman-listing'), hasLength(1));
      expect(
        find.text(
          'You are no longer listed. Your services are kept for next time.',
        ),
        findsOneWidget,
      );
      expect(find.text('Not listed'), findsOneWidget);
      expect(find.byKey(const Key('my-service-plumbing')), findsOneWidget);
    });

    testWidgets('signed out, it asks to sign in', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) => failure(401, 'UNAUTHENTICATED'),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
      expect(find.byKey(const Key('my-services-sign-in')), findsOneWidget);
    });

    test('maps the API field names to the form', () {
      expect(
        businessFieldErrors({
          'business.city_name': 'is required',
          'business.name': 'too long.',
          'other': 'x',
        }),
        {'city': 'Is required.', 'name': 'Too long.'},
      );
    });
  });

  group('Venues', () {
    testWidgets('lists rental=venue listings, with a search', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/listings': (_) => {
          'items': [
            {...apiListing('07'), 'rental_kind': 'venue', 'price_period': null},
          ],
          'page': 1,
          'page_size': 12,
          'total': 1,
          'total_pages': 1,
        },
      });
      await pumpInApp(tester, test, const VenuesScreen());
      await settle(tester);
      final first = sent(test, 'GET', '/v1/listings').first;
      expect(first.url.queryParameters['rental'], 'venue');
      expect(find.text('1 venue'), findsOneWidget);
      expect(find.text('Venue'), findsWidgets);

      await tester.enterText(find.byKey(const Key('venues-q')), 'hall');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      final searched = sent(test, 'GET', '/v1/listings').last;
      expect(searched.url.queryParameters['q'], 'hall');
      expect(searched.url.queryParameters['rental'], 'venue');
    });

    testWidgets('says so when there are none', (tester) async {
      final test = TestServices();
      serve(test, {'GET /v1/listings': (_) => page([])});
      await pumpInApp(tester, test, const VenuesScreen());
      await settle(tester);
      expect(find.byKey(const Key('venues-empty')), findsOneWidget);
    });

    test('has its own route', () {
      expect(Routes.venues, '/venues');
      expect(Routes.tradesmen(category: 'a'), '/tradesmen?category=a');
    });
  });

  group('administration', () {
    test('names the two Tradesmen sets', () {
      expect(
        referenceSetLabel('service_categories'),
        'Tradesmen service categories',
      );
      expect(referenceSetLabel('service_trades'), 'Tradesmen services');
    });
  });
}
