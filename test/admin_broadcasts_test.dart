import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/features/admin/accounts/broadcasts_data.dart';
import 'package:rightproperty365/features/admin/accounts/broadcasts_screen.dart';
import 'package:rightproperty365/features/admin/admin_links.dart';
import 'package:rightproperty365/features/admin/admin_nav.dart';
import 'package:rightproperty365/features/auth/data/auth_models.dart';

import 'admin_pages_support.dart';
import 'admin_test.dart' show adminUser;
import 'api_routes.dart';
import 'work_test.dart' show bodyOf, failure, settle;

// App notifications (API 0.65.0): an administrator's announcement to
// everybody on the app. Nothing here reaches a real server.

const path = '/v1/admin/notifications/broadcasts';

Map<String, dynamic> broadcastJson({
  String id = 'b-1',
  String title = 'Office closed on Friday',
  String body = 'We are back on Monday at 8.',
  String link = '/account/notifications',
  String status = 'SENT',
  int recipients = 12,
}) => {
  'id': id,
  'title': title,
  'body': body,
  'link': link,
  'status': status,
  'created_by_name': 'Nyasha Admin',
  'created_at': '2026-12-02T08:30:00Z',
  'recipients': recipients,
  'sent_at': status == 'SENT' ? '2026-12-02T08:30:05Z' : null,
};

Map<String, dynamic> listJson({
  List<Object>? items,
  bool pushEnabled = true,
  int page = 1,
  int? total,
  Map<String, int> limits = const {'title': 120, 'body': 200, 'link': 300},
}) {
  final rows = items ?? [broadcastJson()];
  return {
    'items': rows,
    'page': page,
    'page_size': 20,
    'total': total ?? rows.length,
    'push_enabled': pushEnabled,
    'limits': limits,
  };
}

Future<void> pick(WidgetTester tester, String option) async {
  await tapShown(tester, find.byKey(const Key('broadcast-link')));
  await tester.tap(
    find
        .descendant(of: find.byType(BottomSheet), matching: find.text(option))
        .last,
  );
  await settle(tester);
}

Future<void> write(
  WidgetTester tester, {
  String title = 'Office closed on Friday',
  String body = 'We are back on Monday at 8.',
}) async {
  await tester.enterText(find.byKey(const Key('broadcast-title')), title);
  await tester.enterText(find.byKey(const Key('broadcast-body')), body);
  await tester.pump();
}

void main() {
  group('announcement data', () {
    test('reads a page with its limits and whether push is set up', () {
      final page = BroadcastPage.fromJson(
        listJson(
          items: [
            broadcastJson(),
            broadcastJson(id: 'b-2', status: 'QUEUED', recipients: 0),
          ],
          pushEnabled: false,
          total: 41,
          limits: const {'title': 80, 'body': 150, 'link': 100},
        ),
      );
      expect(page.page.items, hasLength(2));
      expect(page.page.totalPages, 3);
      expect(page.pushEnabled, isFalse);
      expect(page.limits.title, 80);
      expect(page.limits.body, 150);
      expect(page.limits.link, 100);
      final first = page.page.items.first;
      expect(first.sent, isTrue);
      expect(first.recipients, 12);
      expect(first.createdByName, 'Nyasha Admin');
      expect(page.page.items.last.sent, isFalse);
      expect(page.page.items.last.sentAt, isNull);
    });

    test('a page without limits falls back to the documented ones', () {
      final page = BroadcastPage.fromJson(const {'items': <Object>[]});
      expect(page.limits.title, 120);
      expect(page.limits.body, 200);
      expect(page.limits.link, 300);
      expect(page.pushEnabled, isTrue);
    });

    test('checks the words before anything is sent', () {
      const limits = BroadcastLimits(title: 10, body: 20, link: 12);
      Map<String, String> check(String title, String body, String link) =>
          broadcastProblems(
            title: title,
            body: body,
            link: link,
            limits: limits,
          );
      expect(check('Hello', 'A short note', '/listings'), isEmpty);
      expect(check('  ', '', '/'), {
        'title': 'Write a title.',
        'body': 'Write a message.',
      });
      expect(check('Much too long', 'ok', '/'), {
        'title': 'Keep the title to 10 characters.',
      });
      expect(check('Hello', 'x' * 21, '/'), {
        'body': 'Keep the message to 20 characters.',
      });
      expect(check('Hello', 'two\nlines', '/'), {
        'body': 'The message is one paragraph: remove the line breaks.',
      });
      // Spaces around the words are not counted or sent.
      expect(check('  Hello  ', '  ok  ', '/'), isEmpty);
      expect(
        check('Hello', 'ok', 'listings')['link'],
        'Start with a single /, for example /listings.',
      );
      expect(
        check('Hello', 'ok', '//evil.example')['link'],
        'Start with a single /, for example /listings.',
      );
      expect(
        check('Hello', 'ok', '/a b')['link'],
        'A link cannot contain spaces.',
      );
      expect(
        check('Hello', 'ok', '/listings/long')['link'],
        'Keep the link to 12 characters.',
      );
    });

    test('lists and sends with the documented requests', () async {
      final mock = routedApi({
        'GET $path': (_) => listJson(),
        'POST $path': (_) => http.Response(
          '{"id":"b-2","title":"Hello","body":"A note","link":"/listings",'
          '"status":"QUEUED","created_by_name":"Nyasha Admin",'
          '"created_at":"2026-12-02T09:00:00Z","recipients":0,"sent_at":null}',
          201,
          headers: {'content-type': 'application/json'},
        ),
      });
      final repo = BroadcastsAdmin(mock.api);
      expect((await repo.list(page: 2)).page.items.single.id, 'b-1');
      expect(mock.requests.single.url.query, 'page=2');
      final sent = await repo.send(
        title: ' Hello ',
        body: ' A note ',
        link: '/listings',
      );
      expect(sent.status, 'QUEUED');
      expect(sent.sent, isFalse);
      expect(jsonBody(mock.requests.last), {
        'title': 'Hello',
        'body': 'A note',
        'link': '/listings',
      });
    });
  });

  group('the menu', () {
    User admin(List<String> roles) => User.fromJson(adminUser(roles: roles));
    List<String> ids(List<String> roles) => [
      for (final g in adminGroupsFor(admin(roles)))
        for (final p in g.pages) p.id,
    ];

    test('App notifications is for super and platform administrators', () {
      expect(ids(['SUPER_ADMIN']), contains('notifications'));
      expect(ids(['PLATFORM_ADMIN']), contains('notifications'));
      expect(ids(['SUPPORT']), isNot(contains('notifications')));
      expect(ids(['FINANCE_ADMIN']), isNot(contains('notifications')));
      final page = adminGroups
          .firstWhere((g) => g.label == 'Accounts')
          .pages
          .firstWhere((p) => p.id == 'notifications');
      expect(page.label, 'App notifications');
      expect(page.webPath, '/admin/notifications');
      expect(
        nativeAdminPages['notifications']!(),
        isA<AdminBroadcastsScreen>(),
      );
    });
  });

  group('the App notifications page', () {
    testWidgets('shows the form and what was sent', (tester) async {
      final test = await adminSignedIn({
        'GET $path': (_) => listJson(
          items: [
            broadcastJson(),
            broadcastJson(
              id: 'b-2',
              title: 'New prices',
              body: 'See what changed.',
              link: '/pricing',
              status: 'QUEUED',
              recipients: 0,
            ),
            broadcastJson(id: 'b-3', title: 'Just one', recipients: 1),
          ],
        ),
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());

      expect(find.text('Write a notification'), findsOneWidget);
      expect(find.byKey(const Key('broadcast-push-off')), findsNothing);
      expect(
        find.text(
          '3 in all. "People" is how many received it, not how many opened '
          'it.',
        ),
        findsOneWidget,
      );
      Finder inRow(String id, String text) => find.descendant(
        of: find.byKey(Key('broadcast-$id')),
        matching: find.textContaining(text),
      );
      expect(inRow('b-1', 'Office closed on Friday'), findsOneWidget);
      expect(inRow('b-1', 'Sent'), findsOneWidget);
      expect(inRow('b-1', 'by Nyasha Admin · 12 people'), findsOneWidget);
      expect(inRow('b-1', 'opens /account/notifications'), findsOneWidget);
      // Not sent yet: "Sending", and no count of people.
      expect(inRow('b-2', 'Sending'), findsOneWidget);
      expect(inRow('b-2', 'people'), findsNothing);
      expect(inRow('b-2', 'opens /pricing'), findsOneWidget);
      expect(inRow('b-3', '1 person'), findsOneWidget);
      // The preview shows the words as they are typed.
      await write(tester, title: 'Hello there', body: 'A short note');
      final preview = find.byKey(const Key('broadcast-preview'));
      expect(
        find.descendant(of: preview, matching: find.text('Hello there')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: preview, matching: find.text('A short note')),
        findsOneWidget,
      );
    });

    testWidgets('says so when the server has no push', (tester) async {
      final test = await adminSignedIn({
        'GET $path': (_) => listJson(items: [], pushEnabled: false),
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      expect(find.byKey(const Key('broadcast-push-off')), findsOneWidget);
      expect(find.text('Push is not set up on this server.'), findsOneWidget);
      expect(find.text('Nothing has been sent yet.'), findsOneWidget);
    });

    testWidgets('takes the limits from the API', (tester) async {
      final test = await adminSignedIn({
        'GET $path': (_) =>
            listJson(limits: const {'title': 10, 'body': 20, 'link': 30}),
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      TextField field(String key) =>
          tester.widget<TextField>(find.byKey(Key(key)));
      expect(field('broadcast-title').maxLength, 10);
      expect(field('broadcast-body').maxLength, 20);
      await pick(tester, 'Another page…');
      expect(field('broadcast-custom-link').maxLength, 30);
    });

    testWidgets('nothing is sent until the words are right', (tester) async {
      final test = await adminSignedIn({'GET $path': (_) => listJson()});
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());

      await tapShown(tester, find.byKey(const Key('broadcast-review')));
      expect(find.text('Write a title.'), findsOneWidget);
      expect(find.text('Write a message.'), findsOneWidget);
      expect(find.byKey(const Key('broadcast-confirm')), findsNothing);

      await write(tester);
      await pick(tester, 'Another page…');
      await tester.enterText(
        find.byKey(const Key('broadcast-custom-link')),
        'listings',
      );
      await tapShown(tester, find.byKey(const Key('broadcast-review')));
      expect(
        find.text('Start with a single /, for example /listings.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('broadcast-confirm')), findsNothing);
      expect(sent(test, 'POST', path), isEmpty);
    });

    testWidgets('asks once more, saying it cannot be recalled; Keep editing '
        'sends nothing', (tester) async {
      final test = await adminSignedIn({'GET $path': (_) => listJson()});
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      await write(tester);
      await tapShown(tester, find.byKey(const Key('broadcast-review')));

      final confirm = find.byKey(const Key('broadcast-confirm'));
      expect(confirm, findsOneWidget);
      expect(find.text('Send this to everybody on the app?'), findsOneWidget);
      expect(find.text('It cannot be changed or recalled.'), findsOneWidget);
      expect(
        find.descendant(
          of: confirm,
          matching: find.text('A tap opens /account/notifications'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('broadcast-keep-editing')));
      await settle(tester);
      expect(confirm, findsNothing);
      expect(sent(test, 'POST', path), isEmpty);
      // The words are still there to change.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('broadcast-title')))
            .controller!
            .text,
        'Office closed on Friday',
      );
    });

    testWidgets('sends after the confirmation, then lists it', (tester) async {
      var posted = false;
      var lists = 0;
      final test = await adminSignedIn({
        'GET $path': (_) {
          lists++;
          return listJson(
            items: [
              if (posted)
                broadcastJson(
                  id: 'b-2',
                  title: 'Homes to rent this week',
                  body: 'Twenty new places in Harare.',
                  link: '/listings?deal=rent',
                  // Still queued on the first look, sent on the next.
                  status: lists > 2 ? 'SENT' : 'QUEUED',
                  recipients: lists > 2 ? 7 : 0,
                ),
              broadcastJson(),
            ],
          );
        },
        'POST $path': (r) {
          posted = true;
          return http.Response(
            '{"id":"b-2","title":"Homes to rent this week",'
            '"body":"Twenty new places in Harare.",'
            '"link":"/listings?deal=rent","status":"QUEUED",'
            '"created_by_name":"Nyasha Admin",'
            '"created_at":"2026-12-02T09:00:00Z","recipients":0,'
            '"sent_at":null}',
            201,
            headers: {'content-type': 'application/json'},
          );
        },
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      await write(
        tester,
        title: '  Homes to rent this week ',
        body: 'Twenty new places in Harare.',
      );
      await pick(tester, 'Property to rent');
      await tapShown(tester, find.byKey(const Key('broadcast-review')));
      await tester.tap(find.byKey(const Key('broadcast-send')));
      await settle(tester);

      expect(bodyOf(sent(test, 'POST', path).single), {
        'title': 'Homes to rent this week',
        'body': 'Twenty new places in Harare.',
        'link': '/listings?deal=rent',
      });
      expect(
        find.text('Sent. It reaches phones within a few seconds.'),
        findsOneWidget,
      );
      // The form is empty for the next one, and the list has the new one.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('broadcast-title')))
            .controller!
            .text,
        isEmpty,
      );
      Finder inRow(String text) => find.descendant(
        of: find.byKey(const Key('broadcast-b-2')),
        matching: find.textContaining(text),
      );
      expect(inRow('Sending'), findsOneWidget);
      // A little later the page looks again: it has been sent.
      await tester.pump(const Duration(seconds: 9));
      await settle(tester);
      expect(inRow('Sending'), findsNothing);
      expect(inRow('7 people'), findsOneWidget);
    });

    testWidgets('shows what the API refuses, beside the field', (tester) async {
      final test = await adminSignedIn({
        'GET $path': (_) => listJson(),
        'POST $path': (_) => failure(
          400,
          'VALIDATION_FAILED',
          fields: {'body': 'must be one line of at most 200 characters'},
        ),
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      await write(tester);
      await tapShown(tester, find.byKey(const Key('broadcast-review')));
      await tester.tap(find.byKey(const Key('broadcast-send')));
      await settle(tester);
      expect(
        find.text('must be one line of at most 200 characters'),
        findsOneWidget,
      );
      // Nothing was lost, and nothing claims it was sent.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('broadcast-body')))
            .controller!
            .text,
        'We are back on Monday at 8.',
      );
      expect(
        find.text('Sent. It reaches phones within a few seconds.'),
        findsNothing,
      );
    });

    testWidgets('a failure that is not about a field is shown as a notice', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET $path': (_) => listJson(),
        'POST $path': (_) => failure(500, 'INTERNAL'),
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      await write(tester);
      await tapShown(tester, find.byKey(const Key('broadcast-review')));
      await tester.tap(find.byKey(const Key('broadcast-send')));
      await settle(tester);
      expect(find.byKey(const Key('broadcast-notice')), findsOneWidget);
      expect(find.text('Reference: trace-1'), findsOneWidget);
    });

    testWidgets('older pages can be read', (tester) async {
      final test = await adminSignedIn({
        'GET $path': (r) => r.url.queryParameters['page'] == '2'
            ? listJson(
                items: [broadcastJson(id: 'b-old', title: 'An older one')],
                page: 2,
                total: 21,
              )
            : listJson(total: 21),
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      expect(find.text('Page 1 of 2'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(find.byKey(const Key('broadcast-b-old')), findsOneWidget);
      expect(find.text('Page 2 of 2'), findsOneWidget);
    });

    testWidgets('an administrator without the role is told so and nothing '
        'is loaded', (tester) async {
      final test = await adminSignedIn(
        {'GET $path': (_) => listJson()},
        roles: const ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      expect(
        find.text('You do not have access to app notifications'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('broadcast-review')), findsNothing);
      expect(sent(test, 'GET', path), isEmpty);
    });

    testWidgets('a list that cannot be loaded offers a retry', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET $path': (_) => fail ? failure(500, 'INTERNAL') : listJson(),
      });
      await pumpAdmin(tester, test, const AdminBroadcastsScreen());
      expect(find.byKey(const Key('admin-retry')), findsOneWidget);
      expect(find.byKey(const Key('broadcast-review')), findsNothing);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Write a notification'), findsOneWidget);
    });
  });
}
