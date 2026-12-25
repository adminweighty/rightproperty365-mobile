import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/terminology.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/directory/data/my_profiles.dart';
import 'package:rightproperty365/features/directory/presentation/my_profiles_screen.dart';
import 'package:rightproperty365/features/notifications/link_opener.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';
import 'package:rightproperty365/features/tradesmen/my_services_screen.dart';
import 'package:rightproperty365/features/tradesmen/tradesmen_screens.dart';

import 'map_search_test.dart' show apiListing;
import 'support.dart';
import 'tradesmen_test.dart'
    show
        catalogue,
        countries,
        mine,
        page,
        pickInSheet,
        plumbing,
        sent,
        tradesmanJson;
import 'work_test.dart' show bodyOf, failure, serve, settle;

Map<String, Object?> ref(
  String code,
  String label, {
  String market = 'ZW',
  String? parent,
  bool hourly = false,
}) => {
  'code': code,
  'label': label,
  'market_code': market,
  'parent_code': parent,
  'hourly_bookable': hourly,
};

final cities = {
  'set': 'cities',
  'items': [
    ref('harare', 'Harare', parent: 'harare'),
    ref('bulawayo', 'Bulawayo', parent: 'bulawayo'),
    ref('cape-town', 'Cape Town', market: 'ZA', parent: 'western-cape'),
  ],
};

final regions = {
  'set': 'regions',
  'items': [ref('harare', 'Harare'), ref('bulawayo', 'Bulawayo')],
};

final propertyTypes = {
  'set': 'property_types',
  'items': [
    ref('house', 'House'),
    ref('hall', 'Hall', hourly: true),
    ref('studio', 'Studio', hourly: true),
  ],
};

/// The smallest thing that starts like a PNG, and like a JPEG.
final png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0];
final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 0, 0];

Map<String, Object?> managed({bool logo = false}) => {
  'kind': 'agencies',
  'slug': 'sample-estates',
  'name': 'Sample Estates',
  'verified': true,
  'logo': logo
      ? {
          'url': '/v1/directory/agencies/sample-estates/logo?v=2',
          'width': 512,
          'height': 512,
        }
      : null,
};

void main() {
  setUp(forgetAdminCountries);

  test('the AGENT role is an Independent Agent everywhere', () {
    expect(Terms.independentAgent, 'Independent Agent');
    expect(membershipRoleLabel('AGENT', 'AGENCY'), 'Independent Agent');
    expect(directoryTitles['agents']!.singular, 'Independent Agent');
    expect(directoryTitles['agents']!.title, 'Independent Agents');
    final agent = accountRoleGroups
        .expand((g) => g.roles)
        .firstWhere((r) => r.value == 'AGENT');
    expect(agent.label, 'Independent Agent');
    // The agency keeps its name.
    expect(Terms.agency, 'Real Estate Agency');
  });

  group('My Services: the town', () {
    Future<TestServices> open(WidgetTester tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/tradesman-listing': (_) =>
            mine(needsBusiness: true, services: [plumbing]),
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/countries': (_) => countries,
        'GET /v1/reference/cities': (_) => cities,
        'PUT /v1/me/tradesman-listing': (_) =>
            mine(listed: true, services: [plumbing]),
      });
      await pumpInApp(tester, test, const MyServicesScreen());
      await settle(tester);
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
      return test;
    }

    testWidgets('is picked from the places of the country', (tester) async {
      final test = await open(tester);
      // Nothing to type while the town is on the list.
      expect(find.byKey(const Key('my-services-city')), findsNothing);
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(find.text('Choose your city or town.'), findsOneWidget);
      expect(sent(test, 'PUT', '/v1/me/tradesman-listing'), isEmpty);

      await tester.tap(find.byKey(const Key('my-services-town')));
      await settle(tester);
      // Only the chosen country's towns.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Cape Town'),
        ),
        findsNothing,
      );
      await pickInSheet(tester, 'Bulawayo');
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PUT', '/v1/me/tradesman-listing').single), {
        'services': ['plumbing'],
        'business': {
          'name': 'Tendai Plumbing',
          'description': 'Pipes and geysers.',
          'country': 'ZW',
          'city': 'bulawayo',
        },
      });
    });

    testWidgets('is typed only when it is not on the list', (tester) async {
      final test = await open(tester);
      await tester.tap(find.byKey(const Key('my-services-town')));
      await settle(tester);
      await pickInSheet(tester, 'My town is not listed');
      await tester.enterText(
        find.byKey(const Key('my-services-city')),
        'Kariba',
      );
      await tester.enterText(
        find.byKey(const Key('my-services-region')),
        'Mashonaland West',
      );
      await tester.tap(find.byKey(const Key('my-services-save')));
      await settle(tester);
      expect(
        bodyOf(
          sent(test, 'PUT', '/v1/me/tradesman-listing').single,
        )['business'],
        {
          'name': 'Tendai Plumbing',
          'description': 'Pipes and geysers.',
          'country': 'ZW',
          'city_name': 'Kariba',
          'region_name': 'Mashonaland West',
        },
      );
    });
  });

  group('Tradesmen', () {
    testWidgets('a card shows the logo when the profile has one', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/tradesmen/services': (_) => catalogue,
        'GET /v1/countries': (_) => countries,
        'GET /v1/tradesmen': (_) => page([
          {
            ...tradesmanJson('with-logo'),
            'logo': {
              'url': '/v1/directory/service-providers/with-logo/logo?v=1',
              'width': 256,
              'height': 256,
            },
          },
          tradesmanJson('without'),
        ]),
      });
      await pumpInApp(tester, test, const TradesmenScreen());
      await settle(tester);
      final logos = tester.widgetList<Image>(
        find.byKey(const Key('profile-logo')),
      );
      expect(logos, hasLength(1));
      expect(
        (logos.single.image as ResizeImage).imageProvider,
        isA<NetworkImage>().having(
          (i) => i.url,
          'url',
          'http://api.test/v1/directory/service-providers/with-logo/logo?v=1',
        ),
      );
    });
  });

  group('Venues filters', () {
    testWidgets('narrow by kind of space, country, province and town', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/listings': (_) => page([
          {...apiListing('07'), 'rental_kind': 'venue', 'price_period': null},
        ]),
        'GET /v1/reference/property_types': (_) => propertyTypes,
        'GET /v1/reference/regions': (_) => regions,
        'GET /v1/reference/cities': (_) => cities,
        'GET /v1/countries': (_) => countries,
      });
      await pumpInApp(
        tester,
        test,
        const VenuesScreen(),
        size: const Size(390, 3200),
      );
      await settle(tester);
      Map<String, String> asked() =>
          sent(test, 'GET', '/v1/listings').last.url.queryParameters;
      expect(asked().containsKey('property_type'), isFalse);

      await tester.tap(find.byKey(const Key('venues-filters')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('venues-type')));
      await settle(tester);
      // Only the kinds hired by the hour.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('House'),
        ),
        findsNothing,
      );
      await pickInSheet(tester, 'Hall');
      expect(asked()['property_type'], 'hall');
      expect(asked()['rental'], 'venue');

      // No place fields before a country.
      expect(find.byKey(const Key('venues-region')), findsNothing);
      expect(find.byKey(const Key('venues-city')), findsNothing);
      await tester.tap(find.byKey(const Key('venues-country')));
      await settle(tester);
      await pickInSheet(tester, 'Zimbabwe');
      expect(asked()['country'], 'ZW');

      await tester.tap(find.byKey(const Key('venues-region')));
      await settle(tester);
      await pickInSheet(tester, 'Bulawayo');
      expect(asked()['region'], 'bulawayo');

      await tester.tap(find.byKey(const Key('venues-city')));
      await settle(tester);
      // Only that province's towns.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Harare'),
        ),
        findsNothing,
      );
      await pickInSheet(tester, 'Bulawayo');
      expect(asked(), containsPair('city', 'bulawayo'));
      expect(find.textContaining('(4 chosen)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('venues-clear')));
      await settle(tester);
      expect(asked().keys, isNot(contains('property_type')));
      expect(asked().keys, isNot(contains('country')));
      expect(asked().keys, isNot(contains('city')));
    });

    testWidgets('start from the filters of a website link', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/listings': (_) => page([]),
        'GET /v1/reference/property_types': (_) => propertyTypes,
        'GET /v1/reference/regions': (_) => regions,
        'GET /v1/reference/cities': (_) => cities,
        'GET /v1/countries': (_) => countries,
      });
      await pumpInApp(
        tester,
        test,
        const VenuesScreen(propertyType: 'hall', country: 'zw', city: 'harare'),
      );
      await settle(tester);
      final q = sent(test, 'GET', '/v1/listings').first.url.queryParameters;
      expect(q['property_type'], 'hall');
      expect(q['country'], 'ZW');
      expect(q['city'], 'harare');
      // The filters are open, and the empty state says why.
      expect(find.byKey(const Key('venues-type')), findsOneWidget);
      expect(
        find.text('Try another place, kind of space or word.'),
        findsOneWidget,
      );
    });
  });

  group('Directory logo', () {
    test('a logo is a PNG or JPEG of at most 2 MB', () {
      expect(logoContentType(png), 'image/png');
      expect(logoContentType(jpeg), 'image/jpeg');
      expect(logoContentType([0x47, 0x49, 0x46, 0x38]), isNull);
      expect(logoProblem(png), isNull);
      expect(logoProblem([1, 2, 3]), 'A logo must be a PNG or JPEG picture.');
      expect(
        logoProblem([...png, ...List.filled(maxLogoBytes, 0)]),
        contains('larger than 2 MB'),
      );
    });

    testWidgets('uploads the chosen picture, then removes it', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/profiles': (_) => {
          'profiles': [managed()],
        },
        'PUT /v1/me/profiles/agencies/sample-estates/logo': (_) => {
          'profile': managed(logo: true),
        },
        'DELETE /v1/me/profiles/agencies/sample-estates/logo': (_) =>
            http.Response('', 204),
      });
      test.pickedFile = (bytes: png, name: 'logo.png');
      await pumpInApp(tester, test, const MyProfilesScreen());
      await settle(tester);
      expect(find.text('Sample Estates'), findsOneWidget);
      expect(
        find.text('Real Estate Agency · In the directory · No logo'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('logo-remove-sample-estates')), findsNothing);

      await tester.tap(find.byKey(const Key('logo-choose-sample-estates')));
      await settle(tester);
      final put = sent(
        test,
        'PUT',
        '/v1/me/profiles/agencies/sample-estates/logo',
      ).single;
      expect(put.headers['content-type'], startsWith('multipart/form-data'));
      // The picture is binary: read the part's headers as Latin-1.
      final sentBody = latin1.decode(put.bodyBytes);
      expect(sentBody, contains('name="file"'));
      expect(sentBody, contains('filename="logo.png"'));
      expect(sentBody, contains('image/png'));
      expect(test.pickedFrom, ['files']);
      expect(find.text('Logo saved.'), findsOneWidget);
      expect(find.text('Change the logo'), findsOneWidget);
      expect(find.byKey(const Key('profile-logo')), findsOneWidget);

      await tester.tap(find.byKey(const Key('logo-remove-sample-estates')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('logo-remove-confirm')));
      await settle(tester);
      expect(
        sent(test, 'DELETE', '/v1/me/profiles/agencies/sample-estates/logo'),
        hasLength(1),
      );
      expect(find.text('Logo removed.'), findsOneWidget);
      expect(find.byKey(const Key('profile-logo')), findsNothing);
    });

    testWidgets('refuses a wrong file before sending, and explains the '
        "API's refusals", (tester) async {
      final test = TestServices();
      var answer = failure(413, 'FILE_TOO_LARGE');
      serve(test, {
        'GET /v1/me/profiles': (_) => {
          'profiles': [managed()],
        },
        'PUT /v1/me/profiles/agencies/sample-estates/logo': (_) => answer,
      });
      await pumpInApp(tester, test, const MyProfilesScreen());
      await settle(tester);
      Future<void> choose(List<int> bytes) async {
        test.pickedFile = (bytes: bytes, name: 'logo.png');
        await tester.tap(find.byKey(const Key('logo-choose-sample-estates')));
        await settle(tester);
      }

      await choose([1, 2, 3, 4]);
      expect(
        find.text('A logo must be a PNG or JPEG picture.'),
        findsOneWidget,
      );
      expect(
        sent(test, 'PUT', '/v1/me/profiles/agencies/sample-estates/logo'),
        isEmpty,
      );

      await choose(png);
      expect(find.textContaining('larger than 2 MB'), findsOneWidget);
      answer = failure(415, 'UNSUPPORTED_FILE_TYPE');
      await choose(jpeg);
      expect(
        find.text('A logo must be a PNG or JPEG picture.'),
        findsOneWidget,
      );
      answer = failure(
        400,
        'VALIDATION_FAILED',
        fields: {'file': 'is smaller than 128 pixels'},
      );
      await choose(png);
      expect(
        find.textContaining('between 128 and 4096 pixels'),
        findsOneWidget,
      );
      answer = failure(403, 'FORBIDDEN');
      await choose(png);
      expect(find.textContaining('may not change its logo'), findsOneWidget);

      // Cancelling the picker changes nothing.
      test.pickedFile = null;
      await tester.tap(find.byKey(const Key('logo-choose-sample-estates')));
      await settle(tester);
      expect(find.textContaining('may not change its logo'), findsOneWidget);
    });

    testWidgets('says so when there is no profile to manage', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/profiles': (_) => {'profiles': <Object>[]},
      });
      await pumpInApp(tester, test, const MyProfilesScreen());
      await settle(tester);
      expect(find.byKey(const Key('my-profiles-empty')), findsOneWidget);
    });
  });

  group('website links', () {
    test('Tradesmen and Venues open in the app with their filters', () async {
      final test = TestServices();
      Future<String?> to(String link) async =>
          switch (await resolveNotificationLink(link, test.services)) {
            InApp(:final location) => location,
            _ => null,
          };
      expect(await to('/tradesmen'), '/tradesmen');
      expect(
        await to('/tradesmen?category=plumbing-services'),
        '/tradesmen?category=plumbing-services',
      );
      expect(
        await to('/venues?property_type=hall&country=ZW'),
        '/venues?property_type=hall&country=ZW',
      );
      // Opened from a web page they keep their own path.
      expect(webLinkRedirect(Uri.parse('/tradesmen?service=plumbing')), isNull);
      expect(webLinkRedirect(Uri.parse('/venues')), isNull);
      expect(
        webLinkRedirect(Uri.parse('/confirm-email-change?token=x')),
        isNull,
      );
      expect(Routes.venues, '/venues');
      expect(Routes.myProfiles, '/my-profiles');
    });

    test('Android claims the paths, and iOS asks for location only while '
        'in use', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      for (final path in ['/confirm-email-change', '/tradesmen', '/venues']) {
        expect(manifest, contains('android:path="$path"'));
      }
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('NSLocationWhenInUseUsageDescription'));
      expect(plist, isNot(contains('NSLocationAlways')));
    });
  });
}
