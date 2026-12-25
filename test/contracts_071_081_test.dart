// The app's side of the API contracts 0.73 to 0.81 (sign-in, 0.71 and
// 0.79, is in sign_in_mfa_test.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/core/terminology.dart';
import 'package:rightproperty365/features/activity/my_request_screen.dart';
import 'package:rightproperty365/features/admin/admin_nav.dart';
import 'package:rightproperty365/features/admin/admin_links.dart';
import 'package:rightproperty365/features/admin/reviews/routing_exceptions_data.dart';
import 'package:rightproperty365/features/appointments/availability.dart';
import 'package:rightproperty365/features/appointments/availability_screen.dart';
import 'package:rightproperty365/features/auth/data/auth_models.dart';
import 'package:rightproperty365/features/auth/data/deletion_request.dart';
import 'package:rightproperty365/features/auth/presentation/auth_screens.dart';
import 'package:rightproperty365/features/auth/presentation/delete_account_screen.dart';
import 'package:rightproperty365/features/inbox/lead_screen.dart';
import 'package:rightproperty365/features/listings/manage/my_listings.dart';
import 'package:rightproperty365/features/listings/manage/my_listings_screens.dart';

import 'availability_test.dart' show settingsJson;
import 'listing_expiry_test.dart' show managedJson, rowJson;
import 'request_replies_test.dart' show mine;
import 'searchable_select_test.dart' show openField;
import 'seeker_and_appointments_test.dart' show leadJson;
import 'support.dart';
import 'tradesmen_test.dart' show sent;
import 'work_test.dart' show bodyOf, failure, serve, settle;

const _viewingPath = '/v1/agent/property-requests/req-9/viewing';

void main() {
  group('a request that was sent on (API 0.78.0)', () {
    testWidgets('SENT and RECEIVED say what they now mean', (tester) async {
      final test = TestServices();
      var status = 'SENT';
      serve(test, {
        'GET /v1/me/property-requests/req-1': (_) => {
          'request': {
            ...mine(),
            'status': status,
            'status_label': status == 'SENT'
                ? 'Sent to agent or seller'
                : 'Received',
          },
        },
      });
      await pumpInApp(tester, test, const MyRequestScreen(id: 'req-1'));
      await settle(tester);
      expect(find.text('Sent to agent or seller'), findsOneWidget);
      expect(
        find.text('Your request has been sent on. They have not answered yet.'),
        findsOneWidget,
      );

      status = 'RECEIVED';
      await pumpInApp(
        tester,
        test,
        const MyRequestScreen(key: Key('again'), id: 'req-1'),
      );
      await settle(tester);
      expect(
        find.textContaining('finding the right person to pass it to'),
        findsOneWidget,
      );
    });

    test('labels: a guest receipt, and the routing queue', () {
      expect(enquiryStatusLabel('SENT'), 'Sent to agent or seller');
      final row = RoutingException.fromJson({
        'request_id': 'r-1',
        'reference': 'RP-1',
        'listing_id': 'l-1',
        'request_type': 'ENQUIRY',
        'message': 'Hello',
        'contact': {'name': 'A', 'email': 'a@example.test'},
        'created_at': '2026-12-25T08:00:00Z',
        'state': 'OPEN',
        'status_label': 'Unable to route',
      });
      expect(row.statusLabel, 'Unable to route');
    });
  });

  group('proposing a viewing time (API 0.77.0)', () {
    testWidgets('a request without a time: propose one', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/agent/property-requests/req-9': (_) => {'request': leadJson()},
        'GET $_viewingPath': (_) => {
          'appointment': null,
          'can_propose': true,
          'timezone': 'Africa/Harare',
        },
        'POST $_viewingPath': (_) => {
          'appointment': {
            'id': 'ap-1',
            'status': 'RESCHEDULE_REQUESTED',
            'status_label': 'Time proposed',
            'start_utc': '2031-01-10T08:00:00Z',
            'proposed_start_utc': '2031-01-10T08:00:00Z',
            'proposed_by': 'PROFESSIONAL',
          },
          'can_propose': false,
          'reason': 'REQUEST_HAS_APPOINTMENT',
          'timezone': 'Africa/Harare',
        },
      });
      await pumpInApp(tester, test, const LeadScreen(requestId: 'req-9'));
      await settle(tester);
      final propose = find.byKey(const Key('lead-viewing-propose'));
      await tester.ensureVisible(propose);
      expect(tester.getSize(propose).height, greaterThanOrEqualTo(48));
      await tester.tap(propose);
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);

      final body = bodyOf(sent(test, 'POST', _viewingPath).single);
      expect(body.keys, ['start_utc']);
      expect(
        DateTime.parse(body['start_utc'] as String).isAfter(DateTime.now()),
        isTrue,
      );
      expect(find.text('Time proposed'), findsOneWidget);
      expect(find.byKey(const Key('lead-viewing-open')), findsOneWidget);
      expect(find.byKey(const Key('lead-viewing-propose')), findsNothing);
      // The request moved to Contacted: it is read again.
      expect(sent(test, 'GET', '/v1/agent/property-requests/req-9').length, 2);
    });

    testWidgets('a guest cannot be proposed to; an old server shows nothing', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/agent/property-requests/req-9': (_) => {'request': leadJson()},
        'GET $_viewingPath': (_) => {
          'appointment': null,
          'can_propose': false,
          'reason': 'CUSTOMER_HAS_NO_ACCOUNT',
          'timezone': 'Africa/Harare',
        },
      });
      await pumpInApp(tester, test, const LeadScreen(requestId: 'req-9'));
      await settle(tester);
      expect(find.textContaining('has no account'), findsOneWidget);
      expect(find.byKey(const Key('lead-viewing-propose')), findsNothing);

      serve(test, {
        'GET /v1/agent/property-requests/req-9': (_) => {'request': leadJson()},
      });
      await pumpInApp(
        tester,
        test,
        const LeadScreen(key: Key('again'), requestId: 'req-9'),
      );
      await settle(tester);
      expect(find.byKey(const Key('lead-viewing')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('people per slot (API 0.81.0)', () {
    test('is read, and always sent back', () {
      final read = AvailabilitySettings.fromJson({
        ...settingsJson,
        'slot_capacity': 7,
      });
      expect(read.slotCapacity, 7);
      expect(read.copyWith(maxPerDay: 3).toJson()['slot_capacity'], 7);
      // An older server: one at a time.
      expect(AvailabilitySettings.fromJson(settingsJson).slotCapacity, 1);
    });

    testWidgets('can be changed, and a value set elsewhere is kept', (
      tester,
    ) async {
      final test = TestServices();
      Map<String, dynamic>? saved;
      serve(test, {
        'GET /v1/me/appointment-settings': (_) => {
          ...settingsJson,
          'slot_capacity': 7,
        },
        'GET /v1/me/consultation-services': (_) => {'items': const []},
        'PUT /v1/me/appointment-settings': (r) {
          saved = bodyOf(r);
          return saved!;
        },
      });
      await pumpInApp(tester, test, const AvailabilityScreen());
      await settle(tester);
      await tester.ensureVisible(find.byKey(const Key('availability-save')));
      await tester.tap(find.byKey(const Key('availability-save')));
      await settle(tester);
      expect(saved!['slot_capacity'], 7);

      await openField(tester, const Key('availability-capacity'));
      await tester.tap(find.text('10 at the same time').last);
      await settle(tester);
      await tester.ensureVisible(find.byKey(const Key('availability-save')));
      await tester.tap(find.byKey(const Key('availability-save')));
      await settle(tester);
      expect(saved!['slot_capacity'], 10);
    });
  });

  group('hidden over the package limit (API 0.74.0)', () {
    testWidgets('the list and the listing say so, and why', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/listings': (_) => {
          'items': [
            {...rowJson('l-1', 'Garden cottage'), 'quota_hidden': true},
            rowJson('l-2', 'Town flat'),
          ],
          'total': 2,
        },
        'GET /v1/me/listings/l-1': (_) => {
          'listing': {
            ...managedJson('l-1')['listing'] as Map<String, dynamic>,
            'quota_hidden': true,
          },
        },
      });
      await pumpInApp(tester, test, const MyListingsScreen());
      await settle(tester);
      expect(find.byKey(const Key('my-listing-hidden-l-1')), findsOneWidget);
      expect(find.byKey(const Key('my-listing-hidden-l-2')), findsNothing);
      expect(find.text(quotaHiddenLabel), findsOneWidget);

      await pumpInApp(tester, test, const MyListingScreen(id: 'l-1'));
      await settle(tester);
      expect(
        find.textContaining('more active listings than its package allows'),
        findsOneWidget,
      );
      // A larger package is chosen on the website: nothing is paid here.
      final link = find.byKey(const Key('my-listing-quota-web'));
      await tester.ensureVisible(link);
      await tester.tap(link);
      await settle(tester);
      expect(test.opened.single.path, '/account/subscription');
    });
  });

  group('tracked account deletion (API 0.73.0)', () {
    test('the deletion answers with its reference', () {
      final done = AccountDeletion.fromJson({
        'organisations_left': 1,
        'deletion_request': {
          'reference': 'DEL-AAAA-BBBB-CCCC-DDDD',
          'status': 'COMPLETED',
        },
      });
      expect(done.reference, 'DEL-AAAA-BBBB-CCCC-DDDD');
      expect(const AccountDeletion().reference, isNull);
      expect(
        deletionStatusPath('DEL-AAAA-BBBB-CCCC-DDDD'),
        '/account-deletion/DEL-AAAA-BBBB-CCCC-DDDD',
      );
    });

    testWidgets('after deleting: the reference, and where it is followed', (
      tester,
    ) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      test.authRepository.deletionReference = 'DEL-AAAA-BBBB-CCCC-DDDD';
      serve(test, {
        'GET /v1/me/deletion-request': (_) => {
          'request': null,
          'retained': [
            'Signed agreements stay with the other people who signed them.',
            'The audit trail is kept, as the law requires.',
          ],
        },
      });
      await pumpInApp(tester, test, const DeleteAccountScreen());
      await settle(tester);
      expect(find.byKey(const Key('delete-retained')), findsOneWidget);
      expect(
        find.text('The audit trail is kept, as the law requires.'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('delete-password')), 'right');
      await tester.tap(find.byKey(const Key('delete-understood')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('delete-account')));
      await tester.tap(find.byKey(const Key('delete-account')));
      await settle(tester);
      expect(find.text('DEL-AAAA-BBBB-CCCC-DDDD'), findsOneWidget);
      await tester.tap(find.byKey(const Key('deleted-status-web')));
      await settle(tester);
      expect(
        test.opened.single.path,
        '/account-deletion/DEL-AAAA-BBBB-CCCC-DDDD',
      );
      expect(test.opened.single.query, isEmpty);
    });

    testWidgets('a sole owner asks the team, and can withdraw', (tester) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      test.authRepository.deleteFailure = const ApiFailure(
        status: 409,
        code: 'SOLE_OWNER',
        message: 'You are the only owner.',
      );
      Map<String, dynamic>? request;
      serve(test, {
        'GET /v1/me/deletion-request': (_) => {
          'request': request,
          'retained': const [],
        },
        'POST /v1/me/deletion-request': (r) {
          request = {
            'reference': 'DEL-1111-2222-3333-4444',
            'status': 'REQUESTED',
            'note': bodyOf(r)['note'],
          };
          return jsonResponse(201, {'request': request});
        },
        'DELETE /v1/me/deletion-request': (_) {
          request = {...request!, 'status': 'WITHDRAWN'};
          return {'request': request};
        },
      });
      await pumpInApp(tester, test, const DeleteAccountScreen());
      await settle(tester);
      expect(find.byKey(const Key('deletion-ask')), findsNothing);
      await tester.enterText(find.byKey(const Key('delete-password')), 'pw');
      await tester.tap(find.byKey(const Key('delete-understood')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('delete-account')));
      await tester.tap(find.byKey(const Key('delete-account')));
      await settle(tester);

      final ask = find.byKey(const Key('deletion-ask'));
      await tester.ensureVisible(ask);
      await tester.enterText(
        find.byKey(const Key('deletion-ask-note')),
        ' I own the agency alone ',
      );
      await tester.ensureVisible(ask);
      await tester.tap(ask);
      await settle(tester);
      expect(bodyOf(sent(test, 'POST', '/v1/me/deletion-request').single), {
        'note': 'I own the agency alone',
      });
      expect(find.textContaining('Requested'), findsOneWidget);
      expect(find.text('DEL-1111-2222-3333-4444'), findsOneWidget);
      expect(find.byKey(const Key('deletion-ask')), findsNothing);
      expect(test.auth.signedIn, isTrue);

      final withdraw = find.byKey(const Key('deletion-request-withdraw'));
      await tester.ensureVisible(withdraw);
      await tester.tap(withdraw);
      await settle(tester);
      expect(find.textContaining('Withdrawn'), findsOneWidget);
      expect(find.byKey(const Key('deletion-request-withdraw')), findsNothing);
      expect(find.byKey(const Key('deletion-ask-open')), findsOneWidget);
    });

    testWidgets('one already open is shown, not asked again', (tester) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      var reads = 0;
      serve(test, {
        'GET /v1/me/deletion-request': (_) => {
          'request': reads++ == 0
              ? null
              : {'reference': 'DEL-9999-8888-7777-6666', 'status': 'VERIFYING'},
          'retained': const [],
        },
        'POST /v1/me/deletion-request': (_) =>
            failure(409, 'DELETION_REQUEST_OPEN'),
      });
      await pumpInApp(
        tester,
        test,
        const DeleteAccountScreen(),
        textScale: 2,
        size: const Size(320, 4000),
      );
      await settle(tester);
      final list = find.byType(Scrollable).first;
      final open = find.byKey(const Key('deletion-ask-open'));
      await tester.scrollUntilVisible(open, 600, scrollable: list);
      await tester.ensureVisible(open);
      await settle(tester);
      expect(tester.getSize(open).height, greaterThanOrEqualTo(48));
      await tester.tap(open);
      await settle(tester);
      final ask = find.byKey(const Key('deletion-ask'));
      await tester.scrollUntilVisible(ask, 600, scrollable: list);
      await tester.ensureVisible(ask);
      await settle(tester);
      await tester.tap(ask);
      await settle(tester);
      expect(find.textContaining('Checking it is you'), findsOneWidget);
      expect(find.byKey(const Key('deletion-request-problem')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('the analytics choice (API 0.80.0)', () {
    Widget page() => const Scaffold(body: CountVisitsSwitch());

    test('the account carries it', () {
      Map<String, dynamic> user(Object? analytics) => {
        'id': 'u-1',
        'name': 'A',
        'email': 'a@example.test',
        'analytics': ?analytics,
      };
      expect(
        User.fromJson(user({'choice': 'REFUSED'})).analyticsChoice,
        'REFUSED',
      );
      expect(User.fromJson(user({'choice': null})).analyticsChoice, isNull);
      expect(User.fromJson(user(null)).analyticsChoice, isNull);
    });

    testWidgets('the switch saves to the account', (tester) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      serve(test, {
        'PUT /v1/me/analytics-choice': (r) => {
          'analytics': {'choice': bodyOf(r)['choice']},
        },
      });
      await pumpInApp(tester, test, page());
      await settle(tester);
      // No choice anywhere yet: nothing is sent unasked.
      expect(sent(test, 'PUT', '/v1/me/analytics-choice'), isEmpty);
      await tester.tap(find.byKey(const Key('count-visits')));
      await settle(tester);
      expect(test.analytics.optedOut, isTrue);
      expect(bodyOf(sent(test, 'PUT', '/v1/me/analytics-choice').single), {
        'choice': 'REFUSED',
      });
    });

    testWidgets('the account\'s choice wins over the phone\'s', (tester) async {
      final test = TestServices();
      test.authRepository.signInUser = User.fromJson({
        'id': 'user-1',
        'name': 'Tendai Ncube',
        'email': 'tendai@example.test',
        'analytics': {'choice': 'REFUSED'},
      });
      await test.auth.signIn('tendai@example.test', 'pw');
      expect(test.analytics.optedOut, isFalse);
      await pumpInApp(tester, test, page());
      await settle(tester);
      expect(test.analytics.optedOut, isTrue);
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('count-visits')))
            .value,
        isFalse,
      );
      expect(sent(test, 'PUT', '/v1/me/analytics-choice'), isEmpty);
    });

    testWidgets('signed out, it stays on the phone', (tester) async {
      final test = TestServices();
      await pumpInApp(tester, test, page());
      await tester.tap(find.byKey(const Key('count-visits')));
      await settle(tester);
      expect(test.analytics.optedOut, isTrue);
      expect(test.workRequests, isEmpty);
    });
  });

  test('three administrator pages are on the website, and say so', () {
    final pages = {
      for (final g in adminGroups)
        for (final p in g.pages) p.id: p,
    };
    for (final (id, path) in [
      ('organisations', '/admin/organisations'),
      ('deletion-requests', '/admin/deletion-requests'),
      ('unanswered-requests', '/admin/unanswered-requests'),
    ]) {
      expect(pages[id]?.webPath, path);
      expect(nativeAdminPages.containsKey(id), isFalse);
    }
  });
}
