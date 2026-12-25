import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/listings/manage/listing_editor.dart';
import 'package:rightproperty365/features/listings/manage/listing_editor_screens.dart';
import 'package:rightproperty365/features/listings/manage/listing_extras.dart';
import 'package:rightproperty365/features/listings/manage/listing_extras_screens.dart';
import 'package:rightproperty365/core/location.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';

import 'api_routes.dart';
import 'support.dart';
import 'tradesmen_test.dart' show pickInSheet, sent;
import 'work_test.dart' show bodyOf, failure, serve, settle;

Map<String, Object?> item(
  String code,
  String label, {
  String? market,
  String? parent,
  bool? hourly,
}) => {
  'code': code,
  'label': label,
  'market_code': market,
  'parent_code': parent,
  'hourly_bookable': hourly,
};

final reference = {
  'sets': {
    'deal_types': [item('sale', 'For sale'), item('rent', 'To rent')],
    'property_categories': [
      item('residential', 'Residential'),
      item('commercial', 'Commercial'),
      item('short-stay', 'Short stay'),
    ],
    'property_types': [
      item('house', 'House', parent: 'residential', hourly: false),
      item('apartment', 'Apartment', parent: 'residential', hourly: false),
      item('showroom', 'Showroom', parent: 'commercial', hourly: true),
      item('guest-house', 'Guest house', parent: 'short-stay', hourly: false),
    ],
    'listing_features': [
      item('borehole', 'Borehole'),
      item('solar-backup', 'Solar backup'),
      item('pool', 'Swimming pool'),
    ],
    'cities': [
      item('harare', 'Harare', market: 'ZW', parent: 'harare'),
      item('bulawayo', 'Bulawayo', market: 'ZW', parent: 'bulawayo'),
    ],
    'suburbs': [
      item('borrowdale', 'Borrowdale', market: 'ZW', parent: 'harare'),
      item('avondale', 'Avondale', market: 'ZW', parent: 'harare'),
    ],
  },
};

final countries = {
  'data': [
    {
      'code': 'ZW',
      'name': 'Zimbabwe',
      'currency_code': 'USD',
      'currencies': ['USD', 'ZWG'],
    },
    {
      'code': 'KE',
      'name': 'Kenya',
      'currency_code': 'KES',
      'currencies': ['KES'],
    },
  ],
};

Map<String, Object?> photo(
  String id, {
  String alt = '',
  String status = 'APPROVED',
}) => {
  'id': id,
  'position': 0,
  'alt': alt,
  'width': 1600,
  'height': 1200,
  'status': status,
  'url': '/media/$id.jpg',
  'variants': [
    {
      'size': 'small',
      'width': 400,
      'height': 300,
      'url': '/media/$id-small.jpg',
    },
  ],
};

Map<String, Object?> listing({
  String status = 'DRAFT',
  String title = 'Family home in Borrowdale',
  String category = 'residential',
  String type = 'house',
  String deal = 'sale',
  List<Object?> photos = const [],
  List<Map<String, String>> missing = const [],
  List<String> actions = const ['edit', 'submit', 'delete'],
  String? reason,
  Map<String, Object?> content = const {},
}) => {
  'listing': {
    'id': 'l1',
    'slug': 'family-home',
    'reference': 'RP-1001',
    'status': status,
    'status_label': status == 'DRAFT' ? 'Draft' : 'In review',
    'public': false,
    'review': {'submitted_at': null, 'reviewed_at': null, 'reason': reason},
    'pending_changes': null,
    'content': {
      'title': title,
      'summary': '',
      'description': 'A bright four-bedroom home close to schools and shops.',
      'deal': deal,
      'category': category,
      'property_type': type,
      'price': {'amount': '385000.00', 'currency': 'USD'},
      'price_period': deal == 'rent'
          ? (category == 'short-stay' ? 'night' : 'month')
          : null,
      'country': 'ZW',
      'city': 'harare',
      'suburb': 'borrowdale',
      'city_name': null,
      'region_name': null,
      'bedrooms': 4,
      'bathrooms': 3,
      'floor_area': null,
      'land_area': 2000,
      'features': ['borehole'],
      'max_guests': null,
      'min_nights': null,
      'youtube_url': null,
      'latitude': null,
      'longitude': null,
      'location_precision': 'EXACT',
      ...content,
    },
    'photos': photos,
    'photo_limit': 30,
    'completeness': {'ready': missing.isEmpty, 'missing': missing},
    'can_edit': true,
    'actions': actions,
    'timeline': <Object>[],
  },
};

Map<String, Object Function(http.Request)> base([
  Map<String, Object?>? shown,
]) => {
  'GET /v1/reference': (_) => reference,
  'GET /v1/countries': (_) => countries,
  'GET /v1/me/listings/l1': (_) => shown ?? listing(),
};

const jpeg = [0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4];

void main() {
  group('the listing content', () {
    test('a PATCH carries only what changed', () {
      final before = ListingContent.fromJson(
        (listing()['listing'] as Map)['content'] as Map<String, dynamic>,
      );
      expect(before.changesFrom(before), isEmpty);
      final after = ListingContent.fromJson({
        ...(listing()['listing'] as Map)['content'] as Map<String, dynamic>,
        'title': 'Family home with a pool',
        'bedrooms': null,
        'features': ['borehole', 'pool'],
        'latitude': -17.75,
        'longitude': 31.1,
      });
      expect(after.changesFrom(before), {
        'title': 'Family home with a pool',
        'bedrooms': null,
        'features': ['borehole', 'pool'],
        'latitude': -17.75,
        'longitude': 31.1,
      });
      // Removing the pin sends both halves as null.
      expect(before.changesFrom(after)['latitude'], isNull);
      expect(before.changesFrom(after).containsKey('longitude'), isTrue);
    });

    test('mistakes are said before anything is sent', () {
      expect(
        contentProblems(const ListingContent(priceAmount: 'about 300')),
        contains('price'),
      );
      expect(
        contentProblems(const ListingContent(latitude: -17.7)),
        contains('latitude'),
      );
      expect(
        contentProblems(const ListingContent(priceAmount: '950.50')),
        isEmpty,
      );
    });
  });

  group('a photo upload', () {
    test(
      'goes through an upload intent: hashed, PUT, completed, attached',
      () async {
        final (:api, :requests) = routedApi({
          'POST /v1/media/upload-intents': (_) => {
            'intent': {'id': 'i1', 'status': 'PENDING'},
            'upload': {
              'method': 'PUT',
              'url': '/v1/media/upload-intents/i1/content',
              'headers': {'Content-Type': 'image/jpeg'},
              'direct': false,
            },
          },
          'PUT /v1/media/upload-intents/i1/content': (_) => <String, Object>{},
          'POST /v1/media/upload-intents/i1/complete': (_) => {
            'intent': {'id': 'i1', 'status': 'READY'},
          },
          'POST /v1/me/listings/l1/photos': (_) =>
              listing(photos: [photo('p1')]),
        });
        api.bearerToken = 'session-token';
        final repo = ListingEditorRepository(api, apiBase: 'http://api.test');
        final saved = await repo.addPhoto('l1', (
          bytes: jpeg,
          name: 'front.JPG',
        ));
        expect(saved.photos.single.url, 'http://api.test/media/p1-small.jpg');

        expect(requests.map((r) => '${r.method} ${r.url.path}'), [
          'POST /v1/media/upload-intents',
          'PUT /v1/media/upload-intents/i1/content',
          'POST /v1/media/upload-intents/i1/complete',
          'POST /v1/me/listings/l1/photos',
        ]);
        expect(bodyOf(requests[0]), {
          'purpose': 'LISTING_PHOTO',
          'content_type': 'image/jpeg',
          'size_bytes': jpeg.length,
          'sha256': sha256.convert(jpeg).toString(),
        });
        expect(requests[1].bodyBytes, jpeg);
        expect(requests[1].headers['Content-Type'], 'image/jpeg');
        expect(bodyOf(requests[3]), {'upload_intent_id': 'i1'});
      },
    );

    test('a storage address gets the bytes but never the session', () async {
      final (:api, :requests) = routedApi({
        'POST /v1/media/upload-intents': (_) => {
          'intent': {'id': 'i1'},
          'upload': {
            'url': 'https://bucket.example/intents/i1?signature=abc',
            'headers': {'Content-Type': 'image/png'},
            'direct': true,
          },
        },
        'PUT /intents/i1': (_) => http.Response('', 200),
        'POST /v1/media/upload-intents/i1/complete': (_) => <String, Object>{},
        'POST /v1/me/listings/l1/photos': (_) => listing(photos: [photo('p1')]),
      });
      api.bearerToken = 'session-token';
      await ListingEditorRepository(
        api,
        apiBase: 'http://api.test',
      ).addPhoto('l1', (bytes: jpeg, name: 'front.png'));
      final put = requests.firstWhere((r) => r.method == 'PUT');
      expect(put.url.host, 'bucket.example');
      expect(put.headers.containsKey('Authorization'), isFalse);
      expect(requests.first.headers['Authorization'], 'Bearer session-token');
    });

    test(
      'falls back to the classic upload where there are no intents',
      () async {
        final (:api, :requests) = routedApi({
          'POST /v1/me/listings/l1/photos': (_) =>
              listing(photos: [photo('p1')]),
        });
        await ListingEditorRepository(
          api,
          apiBase: 'http://api.test',
        ).addPhoto('l1', (bytes: jpeg, name: 'front.webp'));
        expect(
          requests.last.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        expect(latin1.decode(requests.last.bodyBytes), contains('name="file"'));
      },
    );

    test('a photo the API refused is not sent again another way', () async {
      final (:api, :requests) = routedApi({
        'POST /v1/media/upload-intents': (_) => {
          'intent': {'id': 'i1'},
          'upload': {
            'url': '/v1/media/upload-intents/i1/content',
            'headers': <String, String>{},
          },
        },
        'PUT /v1/media/upload-intents/i1/content': (_) => <String, Object>{},
        'POST /v1/media/upload-intents/i1/complete': (_) =>
            apiError(422, 'UPLOAD_REJECTED'),
      });
      final repo = ListingEditorRepository(api, apiBase: 'http://api.test');
      await expectLater(
        repo.addPhoto('l1', (bytes: jpeg, name: 'front.jpg')),
        throwsA(
          isA<ApiFailure>().having(
            (f) => f.message,
            'message',
            contains('not accepted'),
          ),
        ),
      );
      expect(requests.where((r) => r.url.path.endsWith('/photos')), isEmpty);
      // A file of the wrong kind is refused on the phone.
      await expectLater(
        repo.addPhoto('l1', (bytes: jpeg, name: 'plan.pdf')),
        throwsA(
          isA<ApiFailure>().having(
            (f) => f.message,
            'message',
            contains('JPEG, PNG or WebP'),
          ),
        ),
      );
      expect(requests, hasLength(3));
    });
  });

  group('adding a listing', () {
    GoRouter router() => GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const NewListingScreen()),
        GoRoute(
          path: '/my-listings/:id/edit',
          builder: (_, state) => Text('editor ${state.pathParameters['id']}'),
        ),
      ],
    );

    Map<String, Object?> dashboard({bool owner = false, int orgs = 1}) => {
      'organisations': [
        for (var i = 1; i <= orgs; i++)
          {
            'id': 'org-$i',
            'name': 'Sample Estates $i',
            'kind': 'AGENCY',
            'market_code': 'ZW',
            'role': 'OWNER',
            'role_label': 'Agency Principal',
            'can_manage_listings': true,
          },
      ],
      'direct_owner': owner,
      'capabilities': <String, Object>{},
      'counters': <Object>[],
    };

    testWidgets(
      'one account: the country is known, the draft opens in the editor',
      (tester) async {
        final test = TestServices();
        serve(test, {
          ...base(),
          'GET /v1/me/dashboard': (_) => dashboard(),
          'POST /v1/me/listings': (_) =>
              jsonResponse(201, listing(title: 'Garden flat')),
        });
        tester.view.physicalSize = const Size(390, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(appWith(test, router()));
        await settle(tester);
        expect(find.byKey(const Key('new-listing-owner')), findsNothing);
        await tester.enterText(
          find.byKey(const Key('new-listing-title')),
          'Garden flat',
        );
        await tester.tap(find.byKey(const Key('new-listing-create')));
        await settle(tester);
        expect(bodyOf(sent(test, 'POST', '/v1/me/listings').single), {
          'country': 'ZW',
          'title': 'Garden flat',
        });
        expect(find.text('editor l1'), findsOneWidget);
      },
    );

    testWidgets('a direct owner among several is sent as as_direct_owner', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        ...base(),
        'GET /v1/me/dashboard': (_) => dashboard(owner: true),
        'POST /v1/me/listings': (_) => jsonResponse(201, listing()),
      });
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(appWith(test, router()));
      await settle(tester);
      await tester.tap(find.byKey(const Key('new-listing-create')));
      await settle(tester);
      expect(find.text('Choose who the listing is for.'), findsOneWidget);
      expect(
        find.text('Choose the country the property is in.'),
        findsOneWidget,
      );
      expect(sent(test, 'POST', '/v1/me/listings'), isEmpty);

      await tester.tap(find.byKey(const Key('new-listing-owner')));
      await settle(tester);
      await pickInSheet(tester, 'Yourself, as the owner of the property');
      await tester.tap(find.text('Country'));
      await settle(tester);
      await pickInSheet(tester, 'Kenya');
      await tester.tap(find.byKey(const Key('new-listing-create')));
      await settle(tester);
      expect(bodyOf(sent(test, 'POST', '/v1/me/listings').single), {
        'country': 'KE',
        'as_direct_owner': true,
      });
    });

    testWidgets('says so when the account cannot list', (tester) async {
      final test = TestServices();
      serve(test, {
        ...base(),
        'GET /v1/me/dashboard': (_) => dashboard(orgs: 0),
      });
      await tester.pumpWidget(appWith(test, router()));
      await settle(tester);
      expect(find.byKey(const Key('new-listing-not-allowed')), findsOneWidget);
    });
  });

  group('the listing editor', () {
    testWidgets('saves only what changed and shows what the API says', (
      tester,
    ) async {
      final test = TestServices();
      var refuse = true;
      serve(test, {
        ...base(
          listing(
            missing: [
              {'field': 'photos', 'message': 'Add at least 1 photo.'},
            ],
          ),
        ),
        'PATCH /v1/me/listings/l1': (r) => refuse
            ? failure(
                400,
                'VALIDATION_FAILED',
                fields: {'title': 'must be at least 5 characters'},
              )
            : listing(
                title: bodyOf(r)['title'] as String? ?? 'x',
                content: {'bedrooms': 5},
              ),
      });
      await pumpInApp(
        tester,
        test,
        const ListingEditorScreen(id: 'l1'),
        size: const Size(390, 5200),
      );
      await settle(tester);
      expect(find.text('Draft'), findsOneWidget);
      expect(find.text('Ref RP-1001'), findsOneWidget);
      expect(find.text('Family home in Borrowdale'), findsOneWidget);
      expect(find.text('Borrowdale'), findsOneWidget);
      expect(find.text('Borehole'), findsOneWidget);
      expect(find.byKey(const Key('listing-missing-photos')), findsOneWidget);
      // A sale of a house: no stay fields, no bookings.
      expect(find.byKey(const Key('listing-max_guests')), findsNothing);
      expect(find.byKey(const Key('listing-calendar')), findsNothing);
      expect(find.byKey(const Key('listing-hourly')), findsNothing);

      // Nothing changed: nothing sent.
      await tester.tap(find.byKey(const Key('listing-save')));
      await settle(tester);
      expect(sent(test, 'PATCH', '/v1/me/listings/l1'), isEmpty);
      expect(
        find.text('Nothing has changed since the last save.'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const Key('listing-title')), 'Home');
      await tester.enterText(find.byKey(const Key('listing-bedrooms')), '5');
      await tester.tap(find.byKey(const Key('listing-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PATCH', '/v1/me/listings/l1').single), {
        'title': 'Home',
        'bedrooms': 5,
      });
      expect(find.text('must be at least 5 characters'), findsOneWidget);

      refuse = false;
      await tester.enterText(
        find.byKey(const Key('listing-title')),
        'Home with a view',
      );
      await tester.tap(find.byKey(const Key('listing-save')));
      await settle(tester);
      expect(find.text('Saved.'), findsOneWidget);
      // A wrong price is caught on the phone.
      await tester.enterText(find.byKey(const Key('listing-price')), 'lots');
      await tester.tap(find.byKey(const Key('listing-save')));
      await settle(tester);
      expect(find.textContaining('Type the price as a number'), findsOneWidget);
      expect(sent(test, 'PATCH', '/v1/me/listings/l1'), hasLength(2));
    });

    testWidgets('a short stay is a rental with guests, and has a calendar', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        ...base(),
        'PATCH /v1/me/listings/l1': (r) =>
            listing(category: 'short-stay', type: 'guest-house', deal: 'rent'),
      });
      await pumpInApp(
        tester,
        test,
        const ListingEditorScreen(id: 'l1'),
        size: const Size(390, 5200),
      );
      await settle(tester);
      await tester.tap(find.text('Category'));
      await settle(tester);
      await pickInSheet(tester, 'Short stay');
      expect(find.byKey(const Key('listing-max_guests')), findsOneWidget);
      expect(find.text('Price per night'), findsOneWidget);
      await tester.tap(find.text('Property type'));
      await settle(tester);
      // Only the types of the category are offered.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('House'),
        ),
        findsNothing,
      );
      await pickInSheet(tester, 'Guest house');
      await tester.enterText(find.byKey(const Key('listing-max_guests')), '6');
      await tester.tap(find.byKey(const Key('listing-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PATCH', '/v1/me/listings/l1').single), {
        'deal': 'rent',
        'category': 'short-stay',
        'property_type': 'guest-house',
        'price_period': 'night',
        'max_guests': 6,
      });
      expect(find.byKey(const Key('listing-calendar')), findsOneWidget);
    });

    testWidgets(
      'features are ticked in a sheet; the pin can come from the phone',
      (tester) async {
        final test = TestServices()
          ..located = const Located.at(-17.7512345678, 31.1);
        serve(test, {...base(), 'PATCH /v1/me/listings/l1': (_) => listing()});
        await pumpInApp(
          tester,
          test,
          const ListingEditorScreen(id: 'l1'),
          size: const Size(390, 5200),
        );
        await settle(tester);
        await tester.tap(find.byKey(const Key('listing-features')));
        await settle(tester);
        await tester.tap(find.byKey(const Key('feature-pool')));
        await tester.tap(find.byKey(const Key('feature-borehole')));
        await settle(tester);
        await tester.tap(find.byKey(const Key('features-done')));
        await settle(tester);
        await tester.tap(find.byKey(const Key('listing-pin-here')));
        await settle(tester);
        await tester.tap(find.byKey(const Key('listing-approximate')));
        await tester.tap(find.byKey(const Key('listing-save')));
        await settle(tester);
        expect(bodyOf(sent(test, 'PATCH', '/v1/me/listings/l1').single), {
          'features': ['pool'],
          'latitude': -17.751235,
          'longitude': 31.1,
          'location_precision': 'APPROXIMATE',
        });
      },
    );

    testWidgets('photos: add, describe, make cover, remove', (tester) async {
      final test = TestServices();
      var photos = <Object?>[photo('p1', alt: 'Front of the house')];
      serve(test, {
        'GET /v1/reference': (_) => reference,
        'GET /v1/countries': (_) => countries,
        'GET /v1/me/listings/l1': (_) => listing(photos: photos),
        'POST /v1/media/upload-intents': (_) => failure(404, 'NOT_FOUND'),
        'POST /v1/me/listings/l1/photos': (_) {
          photos = [...photos, photo('p2', status: 'PENDING_REVIEW')];
          return jsonResponse(201, listing(photos: photos));
        },
        'PATCH /v1/me/listings/l1/photos/p2': (r) {
          photos = [photos.first, photo('p2', alt: bodyOf(r)['alt'] as String)];
          return listing(photos: photos);
        },
        'PUT /v1/me/listings/l1/photos/order': (r) {
          photos = photos.reversed.toList();
          return listing(photos: photos);
        },
        'DELETE /v1/me/listings/l1/photos/p1': (_) {
          photos = [photos.first];
          return listing(photos: photos);
        },
      });
      await pumpInApp(
        tester,
        test,
        const ListingEditorScreen(id: 'l1'),
        size: const Size(390, 5600),
      );
      await settle(tester);
      expect(find.text('Photos (1 of 30)'), findsOneWidget);
      expect(find.text('Front of the house'), findsOneWidget);
      expect(find.text('Cover'), findsOneWidget);

      // What was typed stays while photos change.
      await tester.enterText(
        find.byKey(const Key('listing-title')),
        'Typed, not saved',
      );
      test.pickedFile = (bytes: jpeg, name: 'kitchen.jpg');
      await tester.tap(find.byKey(const Key('photo-add')));
      await settle(tester);
      expect(test.pickedFrom, ['files']);
      expect(find.text('Photos (2 of 30)'), findsOneWidget);
      expect(find.text('Waiting for review'), findsOneWidget);
      expect(find.text('Typed, not saved'), findsOneWidget);

      await tester.tap(find.byKey(const Key('photo-describe-p2')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('photo-alt-field')),
        'Kitchen',
      );
      await tester.tap(find.byKey(const Key('photo-alt-save')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'PATCH', '/v1/me/listings/l1/photos/p2').single),
        {'alt': 'Kitchen'},
      );
      expect(find.text('Kitchen'), findsOneWidget);

      await tester.tap(find.byKey(const Key('photo-cover-p2')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'PUT', '/v1/me/listings/l1/photos/order').single),
        {
          'photo_ids': ['p2', 'p1'],
        },
      );

      await tester.tap(find.byKey(const Key('photo-remove-p1')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('photo-remove-confirm')));
      await settle(tester);
      expect(find.text('Photos (1 of 30)'), findsOneWidget);
      expect(find.byKey(const Key('photo-p1')), findsNothing);

      // A wrong file is refused before anything is sent.
      test.pickedFile = (bytes: jpeg, name: 'plan.pdf');
      await tester.tap(find.byKey(const Key('photo-camera')));
      await settle(tester);
      expect(find.text('Choose a JPEG, PNG or WebP photo.'), findsOneWidget);
      expect(sent(test, 'POST', '/v1/me/listings/l1/photos'), hasLength(1));
    });

    testWidgets('sends for review after saving, and says what is missing', (
      tester,
    ) async {
      final test = TestServices();
      var incomplete = true;
      serve(test, {
        ...base(),
        'PATCH /v1/me/listings/l1': (r) =>
            listing(title: 'Family home, renovated'),
        'POST /v1/me/listings/l1/submit': (_) => incomplete
            ? failure(
                422,
                'LISTING_INCOMPLETE',
                fields: {'photos': 'Add at least 1 photo.'},
              )
            : listing(status: 'PENDING_REVIEW', actions: const []),
      });
      await pumpInApp(
        tester,
        test,
        const ListingEditorScreen(id: 'l1'),
        size: const Size(390, 5200),
      );
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('listing-title')),
        'Family home, renovated',
      );
      await tester.tap(find.byKey(const Key('listing-submit')));
      await settle(tester);
      expect(sent(test, 'PATCH', '/v1/me/listings/l1'), hasLength(1));
      expect(find.text('Still missing: Add at least 1 photo.'), findsOneWidget);

      incomplete = false;
      await tester.tap(find.byKey(const Key('listing-submit')));
      await settle(tester);
      expect(find.textContaining('Sent for review'), findsOneWidget);
      expect(find.text('In review'), findsOneWidget);
      // In review: read-only.
      expect(find.byKey(const Key('listing-read-only')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('listing-save')))
            .onPressed,
        isNull,
      );
    });

    testWidgets("shows the reviewer's reason and fits at 200% text", (
      tester,
    ) async {
      final test = TestServices();
      serve(test, base(listing(reason: 'Please add a photo of the kitchen.')));
      await pumpInApp(
        tester,
        test,
        const ListingEditorScreen(id: 'l1'),
        textScale: 2,
        size: const Size(360, 9000),
      );
      await settle(tester);
      expect(
        find.textContaining('Please add a photo of the kitchen.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the calendar of a short stay', () {
    Map<String, Object?> calendar({
      List<Object?> ranges = const [],
      int min = 2,
    }) => {
      'listing': {'id': 'l1'},
      'timezone': 'Africa/Harare',
      'window': {'from': '2027-01-04', 'to': '2028-01-04'},
      'min_nights': min,
      'max_guests': 6,
      'days': <Object>[],
      'ranges': ranges,
    };
    const range = {
      'id': 'r1',
      'first_night': '2027-02-10',
      'last_night': '2027-02-14',
      'reason': 'BOOKED',
      'note': 'The Moyo family',
    };

    testWidgets('shows the closed nights and opens them again', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/listings/l1/availability': (_) => calendar(ranges: [range]),
        'PUT /v1/me/listings/l1/availability': (_) => calendar(),
      });
      await pumpInApp(tester, test, const StayCalendarScreen(id: 'l1'));
      await settle(tester);
      expect(find.text('10 Feb 2027 to 14 Feb 2027'), findsOneWidget);
      expect(find.text('Booked'), findsOneWidget);
      expect(find.text('The Moyo family'), findsOneWidget);
      await tester.tap(find.byKey(const Key('stay-free-0')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'PUT', '/v1/me/listings/l1/availability').single),
        {
          'changes': [
            {'from': '2027-02-10', 'to': '2027-02-14', 'status': 'AVAILABLE'},
          ],
        },
      );
      expect(find.byKey(const Key('stay-all-available')), findsOneWidget);
    });

    testWidgets('closes nights with a private note', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/listings/l1/availability': (_) => calendar(),
        'PUT /v1/me/listings/l1/availability': (_) => calendar(
          ranges: [
            {
              ...range,
              'first_night': '2027-01-04',
              'last_night': '2027-01-04',
              'reason': 'BLOCKED',
            },
          ],
        ),
      });
      await pumpInApp(tester, test, const StayCalendarScreen(id: 'l1'));
      await settle(tester);
      // Nothing chosen yet.
      await tester.tap(find.byKey(const Key('stay-block')));
      await settle(tester);
      expect(find.text('Choose the first night.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('stay-first')));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text('First night: 4 Jan 2027'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('stay-note')), 'Painting');
      await tester.tap(find.byKey(const Key('stay-block')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'PUT', '/v1/me/listings/l1/availability').single),
        {
          'changes': [
            {
              'from': '2027-01-04',
              'to': '2027-01-04',
              'status': 'BLOCKED',
              'note': 'Painting',
            },
          ],
        },
      );
      expect(find.text('Blocked'), findsOneWidget);
    });

    testWidgets('saves the stay rules', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/listings/l1/availability': (_) => calendar(),
        'PATCH /v1/me/listings/l1/stay-rules': (_) => {
          'listing': <String, Object>{},
        },
      });
      await pumpInApp(tester, test, const StayCalendarScreen(id: 'l1'));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('stay-min-nights')), '0');
      await tester.tap(find.byKey(const Key('stay-rules-save')));
      await settle(tester);
      expect(find.textContaining('1 to 365'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('stay-min-nights')), '3');
      await tester.tap(find.byKey(const Key('stay-rules-save')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'PATCH', '/v1/me/listings/l1/stay-rules').single),
        {'min_nights': 3, 'max_guests': 6},
      );
      expect(find.text('Stay rules saved.'), findsOneWidget);
    });
  });

  group('hire by the hour', () {
    Map<String, Object?> settings({
      bool eligible = true,
      bool enabled = true,
    }) => {
      'listing_id': 'l1',
      'property_type': 'showroom',
      'eligible': eligible,
      'configured': eligible,
      'time_zone': 'Africa/Harare',
      'currencies': ['USD'],
      'mode': 'ENQUIRY',
      'enabled': enabled,
      'currency': 'USD',
      'rate_per_hour': eligible ? '50.00' : null,
      'increment_minutes': 30,
      'min_minutes': 120,
      'max_minutes': 480,
      'cleaning_buffer_minutes': 30,
      'capacity': 1,
      'deposit': '100.00',
      'opening_hours': [
        {'weekday': 1, 'opens': '08:00', 'closes': '18:00'},
      ],
      'exceptions': [
        {
          'date': '2027-12-25',
          'closed': true,
          'opens': null,
          'closes': null,
          'note': 'Christmas Day',
        },
      ],
      'fees': [
        {
          'code': 'TAX',
          'label': 'VAT 15%',
          'kind': 'PERCENT',
          'amount': '15',
          'effective_from': '2026-01-01',
          'effective_to': null,
        },
      ],
      'cancellation_policy': 'Full refund up to two days before.',
      'free_cancellation_hours': 48,
      'lead_time_hours': 24,
      'horizon_days': 90,
    };

    test('checks the settings as the API does', () {
      final s = HourlySettings.fromJson(settings());
      expect(s.problems(), isEmpty);
      expect(
        s.copyWith(ratePerHour: 'fifty').problems(),
        contains('rate_per_hour'),
      );
      expect(s.copyWith(minMinutes: 45).problems(), contains('min_minutes'));
      expect(s.copyWith(maxMinutes: 60).problems(), contains('max_minutes'));
      expect(
        s
            .copyWith(
              openingHours: [(weekday: 2, opens: '18:00', closes: '08:00')],
            )
            .problems()['opening_hours'],
        startsWith('Tuesday'),
      );
      expect(
        s.copyWith(openingHours: const []).problems(),
        contains('opening_hours'),
      );
    });

    testWidgets(
      'saves a full replacement and keeps the fees set on the website',
      (tester) async {
        final test = TestServices();
        serve(test, {
          'GET /v1/me/listings/l1/hourly': (_) => settings(),
          'PUT /v1/me/listings/l1/hourly': (r) => {...settings(), ...bodyOf(r)},
        });
        await pumpInApp(
          tester,
          test,
          const HourlyHireScreen(id: 'l1'),
          size: const Size(390, 4200),
        );
        await settle(tester);
        expect(find.text('Monday'), findsOneWidget);
        expect(
          find.text('25 Dec 2027 · closed · Christmas Day'),
          findsOneWidget,
        );
        expect(find.text('VAT 15%'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('hourly-rate_per_hour')),
          'fifty',
        );
        await tester.tap(find.byKey(const Key('hourly-save')));
        await settle(tester);
        expect(
          find.textContaining('Type the rate per hour as a number'),
          findsOneWidget,
        );
        expect(sent(test, 'PUT', '/v1/me/listings/l1/hourly'), isEmpty);

        await tester.enterText(
          find.byKey(const Key('hourly-rate_per_hour')),
          '65',
        );
        await tester.tap(find.byKey(const Key('hourly-hours-add')));
        await settle(tester);
        await pickInSheet(tester, 'Saturday');
        await tester.enterText(
          find.byKey(const Key('hourly-closes-1')),
          '13:00',
        );
        await tester.tap(find.byKey(const Key('hourly-save')));
        await settle(tester);
        final body = bodyOf(
          sent(test, 'PUT', '/v1/me/listings/l1/hourly').single,
        );
        expect(body['rate_per_hour'], '65');
        expect(body['enabled'], isTrue);
        expect(body['opening_hours'], [
          {'weekday': 1, 'opens': '08:00', 'closes': '18:00'},
          {'weekday': 6, 'opens': '08:00', 'closes': '13:00'},
        ]);
        expect(body['exceptions'], [
          {'date': '2027-12-25', 'closed': true, 'note': 'Christmas Day'},
        ]);
        expect(body['fees'], [
          {
            'code': 'TAX',
            'label': 'VAT 15%',
            'kind': 'PERCENT',
            'amount': '15',
            'effective_from': '2026-01-01',
          },
        ]);
        expect(body['deposit'], '100.00');
        expect(
          find.textContaining('People can now ask to hire it'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('hourly-fees-website')));
        await settle(tester);
        expect(
          test.opened.single.toString(),
          'https://rightproperty365.com/agent/listings/l1',
        );
      },
    );

    testWidgets('says so for a type that cannot be let by the hour', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/listings/l1/hourly': (_) => settings(eligible: false),
      });
      await pumpInApp(tester, test, const HourlyHireScreen(id: 'l1'));
      await settle(tester);
      expect(find.byKey(const Key('hourly-not-eligible')), findsOneWidget);
    });
  });

  test("the website's listing links open the app's pages", () async {
    final test = TestServices();
    Future<String?> to(String link) async =>
        switch (await resolveNotificationLink(link, test.services)) {
          InApp(:final location) => location,
          _ => null,
        };
    expect(await to('/agent/listings/new'), Routes.newListing);
    expect(await to('/agent/listings/l1'), Routes.myListing('l1'));
    expect(
      await to('/agent/listings/l1/availability'),
      Routes.listingCalendar('l1'),
    );
  });
}
