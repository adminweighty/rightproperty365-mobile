import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/app_scope.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/app/theme/app_theme.dart';
import 'package:rightproperty365/core/push/push_messaging.dart';
import 'package:rightproperty365/features/listings/data/listing.dart';
import 'package:rightproperty365/features/notifications/notification_bell.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';
import 'package:rightproperty365/features/notifications/notifications_repository.dart';
import 'package:rightproperty365/features/notifications/notifications_screens.dart';

import 'notifications_test.dart' show FakePush, itemJson, pageJson;
import 'support.dart';
import 'work_test.dart' show serve, settle;

// New-listing notices and administrators' announcements (API 0.65.0).

const announcement = PushMessage(
  title: 'Office closed on Friday',
  body: 'We are back on Monday at 8.',
  type: 'ANNOUNCEMENT',
  link: '/listings?deal=rent',
  notificationId: 'n-9',
);

const newListing = PushMessage(
  title: 'New property listed',
  body: 'Three-bedroom house, Borrowdale',
  type: 'NEW_LISTING',
  link: '/listings/three-bedroom-house-borrowdale',
  notificationId: 'n-7',
);

/// The app with stand-in screens at the routes a push can lead to, and a
/// push handler listening to [push].
Future<({GoRouter router, PushHandler handler})> pumpWithPush(
  WidgetTester tester,
  TestServices test,
  FakePush push,
) async {
  test.push = push;
  Widget page(String name) => Scaffold(body: Center(child: Text(name)));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => page('home')),
      GoRoute(
        path: '/search',
        builder: (_, state) =>
            page('search ${state.uri.queryParameters['deal'] ?? 'all'}'),
      ),
      GoRoute(path: '/directory', builder: (_, _) => page('directory')),
      GoRoute(
        path: '/listings/:slug',
        builder: (_, state) => page('listing ${state.pathParameters['slug']}'),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => page('notifications list'),
      ),
      GoRoute(path: '/sign-in', builder: (_, _) => page('sign in')),
    ],
  );
  final messenger = GlobalKey<ScaffoldMessengerState>();
  await tester.pumpWidget(
    AppScope(
      services: test.services,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        scaffoldMessengerKey: messenger,
        routerConfig: router,
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: app!,
        ),
      ),
    ),
  );
  final handler = PushHandler(
    services: test.services,
    router: router,
    messenger: messenger,
  );
  addTearDown(handler.dispose);
  await handler.start();
  await settle(tester);
  return (router: router, handler: handler);
}

Map<String, Object Function(http.Request)> readRoutes(List<String> ids) => {
  'GET /v1/me/notifications/unread-count': (_) => {'unread_count': 1},
  for (final id in ids)
    'POST /v1/me/notifications/$id/read': (_) => {
      'notification': itemJson(id: id, read: true),
      'unread_count': 0,
    },
};

List<String> readCalls(TestServices test) => [
  for (final r in test.workRequests)
    if (r.method == 'POST' && r.url.path.endsWith('/read')) r.url.path,
];

void main() {
  group('where a link leads', () {
    late TestServices app;
    setUp(() async {
      app = TestServices();
      serve(app, {});
      await app.auth.signIn('tendai@example.test', 'pw');
    });

    Future<String> where(String link) async =>
        switch (await resolveNotificationLink(link, app.services)) {
          InApp(:final location, replace: true) => 'go $location',
          InApp(:final location) => 'push $location',
          OnWebsite(:final url) => 'web $url',
        };

    test('a new listing opens the listing', () async {
      expect(
        await where('/listings/three-bedroom-house-borrowdale'),
        'push /listings/three-bedroom-house-borrowdale?from=notification',
      );
    });

    test('the pages an announcement can lead to', () async {
      expect(await where('/'), 'go ${Routes.home}');
      expect(await where('/listings'), 'go ${Routes.search()}');
      expect(
        await where('/listings?deal=sale'),
        'go ${Routes.search(deal: DealType.sale)}',
      );
      expect(
        await where('/listings?deal=rent'),
        'go ${Routes.search(deal: DealType.rent)}',
      );
      // A deal the app does not know is every listing, not an error.
      expect(await where('/listings?deal=swap'), 'go ${Routes.search()}');
      expect(await where('/directory'), 'go ${Routes.directory}');
      expect(await where('/directory/agencies'), 'push /profiles/agencies');
      expect(
        await where('/account/notifications'),
        'push ${Routes.notifications}',
      );
    });

    test('a path with no screen in the app opens the notifications', () async {
      for (final link in [
        '/pricing',
        '/about/team',
        '/listings/a/b/c',
        '/admin/notifications',
        'https://example.com/listings',
        '//example.com/listings',
        'listings',
        '',
      ]) {
        expect(await where(link), 'push ${Routes.notifications}', reason: link);
      }
    });

    test(
      'account and work pages the app has not got stay on the website',
      () async {
        expect(
          await where('/agent/forms/f-1'),
          'web https://rightproperty365.com/agent/forms/f-1',
        );
      },
    );
  });

  group('a push that arrives on screen', () {
    testWidgets('an announcement pops up as a dialog; Open follows its link '
        'and marks it read', (tester) async {
      final test = TestServices();
      final push = FakePush();
      serve(test, readRoutes(['n-9']));
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpWithPush(tester, test, push);

      push.arriving.add(announcement);
      await settle(tester);
      final dialog = find.byKey(const Key('announcement-dialog'));
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(
          of: dialog,
          matching: find.text('Office closed on Friday'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dialog,
          matching: find.text('We are back on Monday at 8.'),
        ),
        findsOneWidget,
      );
      // Nothing is read or opened until the person chooses.
      expect(readCalls(test), isEmpty);

      await tester.tap(find.byKey(const Key('announcement-open')));
      await settle(tester);
      expect(dialog, findsNothing);
      expect(find.text('search rent'), findsOneWidget);
      expect(readCalls(test), ['/v1/me/notifications/n-9/read']);
      expect(test.notificationCentre.unreadCount, 0);
    });

    testWidgets('an announcement can be put aside and stays unread', (
      tester,
    ) async {
      final test = TestServices();
      final push = FakePush();
      serve(test, readRoutes(['n-9']));
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpWithPush(tester, test, push);

      push.arriving.add(announcement);
      await settle(tester);
      // The count is refreshed as it arrives.
      expect(test.notificationCentre.unreadCount, 1);
      await tester.tap(find.byKey(const Key('announcement-dismiss')));
      await settle(tester);
      expect(find.byKey(const Key('announcement-dialog')), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(readCalls(test), isEmpty);
    });

    testWidgets('a new listing shows a banner; Open goes to the listing and '
        'marks it read', (tester) async {
      final test = TestServices();
      final push = FakePush();
      serve(test, readRoutes(['n-7']));
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpWithPush(tester, test, push);

      push.arriving.add(newListing);
      // Until the banner has slid in.
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('announcement-dialog')), findsNothing);
      expect(find.byKey(const Key('push-banner')), findsOneWidget);
      expect(
        find.text('New property listed\nThree-bedroom house, Borrowdale'),
        findsOneWidget,
      );
      await tester.tap(find.text('Open'));
      await settle(tester);
      expect(
        find.text('listing three-bedroom-house-borrowdale'),
        findsOneWidget,
      );
      expect(readCalls(test), ['/v1/me/notifications/n-7/read']);
    });

    testWidgets('an announcement to a page the app has not got opens the '
        'notifications', (tester) async {
      final test = TestServices();
      final push = FakePush();
      serve(test, readRoutes(['n-9']));
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpWithPush(tester, test, push);

      push.arriving.add(
        const PushMessage(
          title: 'New prices',
          body: 'See what changed.',
          type: 'ANNOUNCEMENT',
          link: '/pricing',
          notificationId: 'n-9',
        ),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('announcement-open')));
      await settle(tester);
      expect(find.text('notifications list'), findsOneWidget);
    });
  });

  group('a push tapped outside the app', () {
    testWidgets('from the background it opens its link', (tester) async {
      final test = TestServices();
      final push = FakePush();
      serve(test, readRoutes(['n-7']));
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpWithPush(tester, test, push);

      push.tapped.add(newListing);
      await settle(tester);
      expect(
        find.text('listing three-bedroom-house-borrowdale'),
        findsOneWidget,
      );
      // The system already showed it: no pop-up in the app as well.
      expect(find.byKey(const Key('push-banner')), findsNothing);
      expect(readCalls(test), ['/v1/me/notifications/n-7/read']);
    });

    testWidgets('one that launched the app opens its link', (tester) async {
      final test = TestServices();
      final push = FakePush()..launch = announcement;
      serve(test, readRoutes(['n-9']));
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpWithPush(tester, test, push);

      expect(find.text('search rent'), findsOneWidget);
      expect(find.byKey(const Key('announcement-dialog')), findsNothing);
      expect(readCalls(test), ['/v1/me/notifications/n-9/read']);
    });

    testWidgets('a summary of several opens the notifications list', (
      tester,
    ) async {
      final test = TestServices();
      final push = FakePush();
      serve(test, readRoutes([]));
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpWithPush(tester, test, push);

      push.tapped.add(
        PushMessage.fromRemoteData(
          title: 'RightProperty365',
          body: 'You have 6 new notifications',
          data: const {
            'type': 'SUMMARY',
            'link': '/account/notifications',
            'notification_id': '',
          },
        ),
      );
      await settle(tester);
      expect(find.text('notifications list'), findsOneWidget);
      // A summary is no single item: nothing to mark read.
      expect(readCalls(test), isEmpty);
    });
  });

  group('the notifications list', () {
    test('every type has a picture; one the app has not heard of gets the '
        'bell', () {
      expect(notificationIcon('NEW_LISTING'), Icons.home_work_outlined);
      expect(notificationIcon('ANNOUNCEMENT'), Icons.campaign_outlined);
      expect(notificationIcon('APPOINTMENT_CONFIRMED'), Icons.event_outlined);
      expect(
        notificationIcon('SOMETHING_FROM_NEXT_YEAR'),
        Icons.notifications_outlined,
      );
      expect(notificationIcon(''), Icons.notifications_outlined);
    });

    testWidgets('shows new listings, announcements and unknown types', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/notifications': (_) => pageJson(
          [
            itemJson(
              id: 'n-7',
              type: 'NEW_LISTING',
              title: 'New property listed',
              body: 'Three-bedroom house, Borrowdale',
              link: '/listings/three-bedroom-house-borrowdale',
            ),
            itemJson(
              id: 'n-9',
              type: 'ANNOUNCEMENT',
              title: 'Office closed on Friday',
              body: 'We are back on Monday at 8.',
              link: '/pricing',
              read: true,
            ),
            itemJson(
              id: 'n-10',
              type: 'SOMETHING_FROM_NEXT_YEAR',
              title: 'Something new',
              body: 'From a later API',
              link: '/somewhere/new',
            ),
          ],
          unread: 2,
          total: 3,
        ),
      });
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpInApp(tester, test, const NotificationsScreen());
      await settle(tester);

      IconData iconOf(String id) =>
          tester.widget<Icon>(find.byKey(Key('notification-icon-$id'))).icon!;
      expect(iconOf('n-7'), Icons.home_work_outlined);
      expect(iconOf('n-9'), Icons.campaign_outlined);
      expect(iconOf('n-10'), Icons.notifications_outlined);
      expect(find.text('New property listed'), findsOneWidget);
      expect(find.text('Three-bedroom house, Borrowdale'), findsOneWidget);
      expect(find.text('Office closed on Friday'), findsOneWidget);
      expect(find.text('Something new'), findsOneWidget);
      // Unread ones carry the dot.
      expect(
        find.descendant(
          of: find.byKey(const Key('notification-n-7')),
          matching: find.byIcon(Icons.circle),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('notification-n-9')),
          matching: find.byIcon(Icons.circle),
        ),
        findsNothing,
      );
    });
  });

  group('notification settings', () {
    test('a type sent without a label is still named', () {
      expect(
        NotificationPreference.fromJson(const {'type': 'NEW_LISTING'}).label,
        'New listing',
      );
      expect(
        NotificationPreference.fromJson(const {
          'type': 'ANNOUNCEMENT',
          'label': 'Announcements',
        }).label,
        'Announcements',
      );
    });

    testWidgets('lists whatever types the API sends, with its labels', (
      tester,
    ) async {
      Map<String, dynamic> pref(
        String type,
        String label, {
        bool push = true,
      }) => {
        'type': type,
        'label': label,
        'essential': false,
        'essential_reason': null,
        'email': true,
        'push': push,
        'in_app': true,
        'changed_at': null,
        'source': null,
      };
      final test = TestServices();
      serve(test, {
        'GET /v1/me/notification-preferences': (_) => {
          'items': [
            pref('NEW_LEAD', 'New property enquiries'),
            pref('NEW_LISTING', 'New properties listed'),
            pref('ANNOUNCEMENT', 'Announcements'),
            pref('SOMETHING_FROM_NEXT_YEAR', 'Something new'),
          ],
        },
        'PUT /v1/me/notification-preferences': (_) => {
          'items': [
            pref('NEW_LEAD', 'New property enquiries'),
            pref('NEW_LISTING', 'New properties listed', push: false),
            pref('ANNOUNCEMENT', 'Announcements'),
            pref('SOMETHING_FROM_NEXT_YEAR', 'Something new'),
          ],
        },
      });
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpInApp(tester, test, const NotificationPreferencesScreen());
      await settle(tester);

      expect(find.text('New properties listed'), findsOneWidget);
      expect(find.text('Announcements'), findsOneWidget);
      expect(find.text('Something new'), findsOneWidget);
      IconData iconOf(String type) =>
          tester.widget<Icon>(find.byKey(Key('preference-icon-$type'))).icon!;
      expect(iconOf('NEW_LISTING'), Icons.home_work_outlined);
      expect(iconOf('ANNOUNCEMENT'), Icons.campaign_outlined);
      expect(iconOf('SOMETHING_FROM_NEXT_YEAR'), Icons.notifications_outlined);

      // Neither is essential: push can be switched off per type.
      final pushSwitch = find.descendant(
        of: find.byKey(const Key('preference-NEW_LISTING-push')),
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(pushSwitch);
      await tester.tap(pushSwitch);
      await settle(tester);
      final put = test.workRequests.lastWhere((r) => r.method == 'PUT');
      expect(put.body, contains('"type":"NEW_LISTING"'));
      expect(put.body, contains('"push":false'));
      expect(tester.widget<Switch>(pushSwitch).value, isFalse);
    });
  });
}
