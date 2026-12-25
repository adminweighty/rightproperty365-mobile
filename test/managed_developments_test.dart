import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/developments/manage/managed_developments.dart';
import 'package:rightproperty365/features/developments/manage/managed_developments_screens.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';

import 'support.dart';
import 'tradesmen_test.dart' show sent;
import 'work_test.dart' show bodyOf, failure, serve, settle;

const _base = '/v1/agent/organisations/dev-1/developments';

Map<String, Object?> dashboard({
  String kind = 'DEVELOPER',
  String role = 'OWNER',
}) => {
  'organisations': [
    {
      'id': 'dev-1',
      'name': 'Sample Developers',
      'kind': kind,
      'market_code': 'ZW',
      'role': role,
      'role_label': role,
      'can_manage_listings': true,
    },
  ],
  'direct_owner': false,
  'capabilities': <String, Object>{},
  'counters': <Object>[],
};

Map<String, Object?> unit(String id, String name) => {
  'id': id,
  'phase_id': 'ph1',
  'position': 0,
  'name': name,
  'bedrooms': 2,
  'bathrooms': 1,
  'size_m2': {'min': 80, 'max': 95},
  'price': {
    'on_request': false,
    'from': '185000.00',
    'to': null,
    'currency': 'USD',
  },
  'units_total': 12,
  'units_available': 3,
  'available_listing_count': 0,
};

Map<String, Object?> project({
  String moderation = 'DRAFT',
  String name = 'Borrowdale Heights',
  String summary = '',
  List<Object?> phases = const [],
  List<Object?> photos = const [],
  String? reason,
}) => {
  'development': {
    'id': 'd1',
    'organisation_id': 'dev-1',
    'developer': {
      'kind': 'DEVELOPER',
      'slug': 'sample',
      'name': 'Sample Developers',
      'verified': true,
    },
    'market': {'code': 'ZW', 'name': 'Zimbabwe'},
    'slug': 'borrowdale-heights',
    'name': name,
    'summary': summary,
    'description': '',
    'status': {'code': 'PLANNED', 'label': 'Planned'},
    'completion': null,
    'moderation_status': moderation,
    'review_reason': reason,
    'public_url_path': null,
    'location': {
      'country': {'code': 'ZW', 'name': 'Zimbabwe'},
      'region': null,
      'city': null,
      'suburb': null,
      'coordinates': null,
    },
    'city_name': null,
    'amenities': <Object>[],
    'investment_highlights': {
      'stated_by': 'DEVELOPER',
      'disclaimer': '',
      'items': <Object>[],
    },
    'youtube_url': null,
    'video': null,
    'photos': photos,
    'phases': phases,
    'linked_listings': <Object>[],
    'actions': switch (moderation) {
      'DRAFT' || 'REJECTED' => ['edit', 'submit', 'delete'],
      _ => ['withdraw'],
    },
    'submitted_at': null,
    'reviewed_at': null,
    'published_at': null,
    'created_at': '2026-12-25T08:00:00Z',
    'updated_at': '2026-12-25T08:00:00Z',
  },
};

Map<String, Object?> phase({List<Object?> units = const []}) => {
  'id': 'ph1',
  'name': 'Phase 1',
  'status': {'code': 'SELLING', 'label': 'Selling'},
  'completion': {'kind': 'QUARTER', 'value': '2027-Q3', 'label': 'Q3 2027'},
  'position': 0,
  'unit_types': units,
};

void main() {
  setUp(forgetAdminCountries);

  test('a completion estimate is a quarter or a real day', () {
    expect(completionWire(''), '');
    expect(completionWire('q3 2027'), '2027-Q3');
    expect(completionWire('2027-q3'), '2027-Q3');
    expect(completionWire('2027-06-30'), '2027-06-30');
    expect(completionWire('2027-02-31'), isNull);
    expect(completionWire('next year'), isNull);
  });

  test('a unit type is checked before it is sent', () {
    final u = UnitTypeDraft(
      name: '',
      sizeMin: 90,
      sizeMax: 80,
      unitsTotal: 2,
      unitsAvailable: 5,
    );
    expect(u.problems().keys, [
      'name',
      'size',
      'price_from',
      'currency',
      'units',
    ]);
    final ok = UnitTypeDraft(
      name: '2-bed',
      priceFrom: '185000',
      currency: 'USD',
    );
    expect(ok.problems(), isEmpty);
    expect(ok.toJson()['price_from'], '185000');
    final ask = UnitTypeDraft(
      name: 'Penthouse',
      onRequest: true,
      priceFrom: '1',
    );
    expect(ask.problems(), isEmpty);
    expect(ask.toJson()['price_from'], isNull);
    expect(ask.toJson()['currency'], isNull);
  });

  testWidgets('says so for someone who is not a developer', (tester) async {
    final test = TestServices();
    serve(test, {'GET /v1/me/dashboard': (_) => dashboard(kind: 'AGENCY')});
    await pumpInApp(tester, test, const MyDevelopmentsScreen());
    await settle(tester);
    expect(find.byKey(const Key('developments-none')), findsOneWidget);
    expect(find.byKey(const Key('development-new')), findsNothing);
  });

  testWidgets('a developer starts a project, fills it in and submits it', (
    tester,
  ) async {
    final test = TestServices();
    var current = project();
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard(),
      'GET $_base': (_) => {'items': <Object>[]},
      'POST $_base': (_) => jsonResponse(201, current),
      'GET $_base/d1': (_) => current,
      'PATCH $_base/d1': (r) =>
          current = project(summary: bodyOf(r)['summary'] as String? ?? ''),
      'POST $_base/d1/phases': (_) => current = project(phases: [phase()]),
      'POST $_base/d1/phases/ph1/unit-types': (_) => current = project(
        phases: [
          phase(units: [unit('u1', '2-bed apartment')]),
        ],
      ),
      'POST $_base/d1/photos': (_) => current = project(
        phases: [
          phase(units: [unit('u1', '2-bed apartment')]),
        ],
        photos: [
          {
            'id': 'p1',
            'url': 'https://example.test/p1.jpg',
            'alt': '',
            'approved': false,
            'position': 0,
          },
        ],
      ),
      'PATCH $_base/d1/photos/p1': (r) => current = project(
        phases: [
          phase(units: [unit('u1', '2-bed apartment')]),
        ],
        photos: [
          {
            'id': 'p1',
            'url': 'https://example.test/p1.jpg',
            'alt': bodyOf(r)['alt'],
            'approved': false,
            'position': 0,
          },
        ],
      ),
      'POST $_base/d1/submit': (_) =>
          sent(test, 'POST', '$_base/d1/submit').length == 1
          ? failure(
              422,
              'DEVELOPMENT_INCOMPLETE',
              fields: {'description': 'is required', 'city': 'is required'},
            )
          : current = project(moderation: 'PENDING_REVIEW'),
    });
    await pumpInApp(
      tester,
      test,
      const MyDevelopmentsScreen(),
      size: const Size(390, 5200),
    );
    await settle(tester);
    expect(find.byKey(const Key('developments-empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('development-new')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('development-create')));
    await settle(tester);
    expect(find.text("Enter the project's name."), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('development-name')),
      'Borrowdale  Heights',
    );
    await tester.tap(find.byKey(const Key('development-create')));
    await settle(tester);
    expect(bodyOf(sent(test, 'POST', _base).single), {
      'name': 'Borrowdale Heights',
      'market': 'ZW',
    });
    expect(
      find.text('A draft: only your organisation sees it.'),
      findsOneWidget,
    );

    // Details: only what changed is sent; a bad estimate is caught here.
    await tester.enterText(
      find.byKey(const Key('development-completion')),
      'soon',
    );
    await tester.tap(find.byKey(const Key('development-save')));
    await settle(tester);
    expect(
      find.textContaining('Enter a quarter such as 2027-Q3'),
      findsOneWidget,
    );
    expect(sent(test, 'PATCH', '$_base/d1'), isEmpty);
    await tester.enterText(
      find.byKey(const Key('development-completion')),
      'Q3 2027',
    );
    await tester.enterText(
      find.byKey(const Key('development-summary')),
      'Forty homes on the ridge.',
    );
    await tester.enterText(
      find.byKey(const Key('development-city-name')),
      'Harare',
    );
    await tester.tap(find.byKey(const Key('development-save')));
    await settle(tester);
    expect(bodyOf(sent(test, 'PATCH', '$_base/d1').single), {
      'completion_estimate': '2027-Q3',
      'summary': 'Forty homes on the ridge.',
      'city_name': 'Harare',
    });
    expect(find.text('Saved.'), findsOneWidget);

    // A phase and a unit type.
    await tester.tap(find.byKey(const Key('phase-add')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('phase-name')), 'Phase 1');
    await tester.tap(find.byKey(const Key('phase-save')));
    await settle(tester);
    expect(bodyOf(sent(test, 'POST', '$_base/d1/phases').single), {
      'name': 'Phase 1',
      'status': 'PLANNED',
      'completion_estimate': null,
    });
    expect(find.text('Selling · Q3 2027'), findsOneWidget);

    await tester.tap(find.byKey(const Key('unit-add-ph1')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('unit-done')));
    await settle(tester);
    expect(find.text('Name the unit type.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('unit-name')),
      '2-bed apartment',
    );
    await tester.enterText(find.byKey(const Key('unit-bedrooms')), '2');
    await tester.enterText(find.byKey(const Key('unit-price-from')), '185000');
    await tester.enterText(find.byKey(const Key('unit-currency')), 'usd');
    await tester.tap(find.byKey(const Key('unit-done')));
    await settle(tester);
    final sentUnit = bodyOf(
      sent(test, 'POST', '$_base/d1/phases/ph1/unit-types').single,
    );
    expect(sentUnit['name'], '2-bed apartment');
    expect(sentUnit['bedrooms'], 2);
    expect(sentUnit['price_from'], '185000');
    expect(sentUnit['currency'], 'USD');
    expect(sentUnit['price_on_request'], false);
    expect(find.textContaining('2-bed apartment: '), findsOneWidget);

    // A photo, then its description.
    test.pickedFile = (bytes: [1, 2, 3], name: 'site.txt');
    await tester.tap(find.byKey(const Key('development-photo-add')));
    await settle(tester);
    expect(sent(test, 'POST', '$_base/d1/photos'), isEmpty);
    test.pickedFile = (bytes: [1, 2, 3], name: 'site.jpg');
    await tester.tap(find.byKey(const Key('development-photo-add')));
    await settle(tester);
    final upload = sent(test, 'POST', '$_base/d1/photos').single;
    expect(latin1.decode(upload.bodyBytes), contains('filename="site.jpg"'));
    expect(find.text('No description yet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('development-photo-describe-p1')));
    await settle(tester);
    await tester.enterText(
      find.byKey(const Key('development-photo-alt')),
      'The site from the road',
    );
    await tester.tap(find.byKey(const Key('development-photo-alt-save')));
    await settle(tester);
    expect(find.text('The site from the road'), findsOneWidget);

    // Submitting says what is still missing, then goes through.
    await tester.tap(find.byKey(const Key('development-submit')));
    await settle(tester);
    expect(
      find.textContaining(
        'It still needs: A description (is required); The city or town (is required).',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('development-submit')));
    await settle(tester);
    expect(find.text('Waiting for review'), findsOneWidget);
    // Locked while it waits: nothing to edit, only withdraw.
    expect(find.byKey(const Key('development-save')), findsNothing);
    expect(find.byKey(const Key('phase-add')), findsNothing);
    expect(find.byKey(const Key('development-withdraw')), findsOneWidget);
    expect(find.byKey(const Key('development-delete')), findsNothing);
  });

  testWidgets('a rejected project shows why; the website link works', (
    tester,
  ) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard(),
      'GET $_base': (_) => {
        'items': [
          project(
            moderation: 'REJECTED',
            reason: 'The photos are renders only.',
          )['development'],
        ],
      },
      'GET $_base/d1': (_) => project(
        moderation: 'REJECTED',
        reason: 'The photos are renders only.',
      ),
    });
    await pumpInApp(
      tester,
      test,
      const MyDevelopmentsScreen(),
      size: const Size(390, 5200),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('development-d1')));
    await settle(tester);
    expect(
      find.textContaining('Not approved: The photos are renders only.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('development-website')));
    await settle(tester);
    expect(test.opened.single.path, '/agent/developments/d1');
    expect(test.opened.single.queryParameters, {'org': 'dev-1'});
  });

  testWidgets('fits at 200% text', (tester) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard(),
      'GET $_base': (_) => {
        'items': [project()['development']],
      },
      'GET $_base/d1': (_) => project(
        phases: [
          phase(units: [unit('u1', '2-bed apartment')]),
        ],
      ),
    });
    await pumpInApp(
      tester,
      test,
      const MyDevelopmentsScreen(),
      textScale: 2,
      size: const Size(360, 9000),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('development-d1')));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  test("the website's project links open the app's page", () async {
    final test = TestServices();
    for (final link in [
      '/agent/developments',
      '/agent/developments/new',
      '/agent/developments/d1',
    ]) {
      final to = await resolveNotificationLink(link, test.services);
      expect((to as InApp).location, Routes.myDevelopments);
    }
  });
}
