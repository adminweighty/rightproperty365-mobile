import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/features/admin/accounts/users_screens.dart';
import 'package:rightproperty365/features/admin/billing/plans_screens.dart';
import 'package:rightproperty365/features/admin/billing/subscriptions_screens.dart';
import 'package:rightproperty365/features/admin/insights/audit_screen.dart';
import 'package:rightproperty365/features/admin/insights/email_deliveries_screen.dart';
import 'package:rightproperty365/features/admin/insights/file_scans_screen.dart';
import 'package:rightproperty365/features/admin/insights/operations_data.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';

import 'admin_pages_support.dart';
import 'work_test.dart' show bodyOf, failure, settle;

const userId = '11111111-2222-3333-4444-555555555555';
const actorId = '99999999-2222-3333-4444-555555555555';
const hashA = 'abcdef0123456789abcdef0123456789';
const hashB = 'fedcba9876543210fedcba9876543210';

Map<String, dynamic> overviewJson({bool webhook = true}) => {
  'webhook_configured': webhook,
  'last_24h': {
    'accepted': 200,
    'delivered': 190,
    'delayed': 1,
    'bounced': 7,
    'complained': 0,
    'suppressed': 2,
    'failed': 3,
    'bounce_rate': '0.035',
    'complaint_rate': '0',
  },
  'last_7d': {
    'accepted': 0,
    'delivered': 0,
    'delayed': 0,
    'bounced': 0,
    'complained': 0,
    'suppressed': 0,
    'failed': 0,
    'bounce_rate': null,
    'complaint_rate': null,
  },
  'alerts': [
    {
      'id': 'al-1',
      'kind': 'BOUNCE_SPIKE',
      'window_start': '2030-01-01T09:00:00Z',
      'window_end': '2030-01-01T10:00:00Z',
      'events': 6,
      'accepted': 80,
      'created_at': '2030-01-01T10:00:00Z',
    },
  ],
  'problems': [
    {
      'kind': 'saved-search-alert',
      'status': 'SENT',
      'delivery_state': 'BOUNCED',
      'bounce_type': 'Permanent',
      'reason': null,
      'recipient': '0a1b2c3d4e5f',
      'created_at': '2030-01-01T08:00:00Z',
      'updated_at': '2030-01-01T08:05:00Z',
    },
  ],
};

Map<String, dynamic> suppression(String hash, String reason) => {
  'hash': hash,
  'reason': reason,
  'created_at': '2030-01-01T08:00:00Z',
  'updated_at': '2030-01-02T08:00:00Z',
};

Map<String, dynamic> scanItem(String id, {String? uploader}) => {
  'id': id,
  'kind': 'APPLICATION_FILE',
  'status': 'PENDING',
  'signature': 'Eicar-Test-Signature',
  'size_bytes': 2048,
  'attempts': 2,
  'last_error': 'clamd timeout',
  'next_attempt_at': '2030-01-01T10:05:00Z',
  'uploaded_at': '2030-01-01T10:00:00Z',
  'scanned_at': '2030-01-01T10:01:00Z',
  'uploaded_by': ?uploader,
};

Map<String, dynamic> auditJson(
  String id, {
  String action = 'USER_SUSPENDED',
  String targetType = 'USER',
  String targetId = userId,
  String? actor = actorId,
  Map<String, dynamic>? before,
  Map<String, dynamic>? after,
}) => {
  'id': id,
  'actor_user_id': actor,
  'actor_name': actor == null ? '' : 'Rudo Admin',
  'action': action,
  'target_type': targetType,
  'target_id': targetId,
  'target_label': targetType == 'USER' ? 'Tariro Moyo' : '',
  'reason': 'Fake listings',
  'before': before,
  'after': after,
  'at': '2030-01-01T08:00:00Z',
};

void main() {
  group('models', () {
    test('email overview, counts and labels', () {
      final empty = EmailDeliveryOverview.fromJson(const {});
      expect(empty.webhookConfigured, isFalse);
      expect(empty.last24h.accepted, 0);
      expect(empty.alerts, isEmpty);
      final o = EmailDeliveryOverview.fromJson(overviewJson());
      expect(o.last24h.bounced, 7);
      expect(o.last24h.bounceRate, '0.035');
      expect(o.last7d.bounceRate, isNull);
      expect(o.alerts.single.label, 'Bounce spike');
      expect(
        EmailAlert.fromJson(const {'kind': 'COMPLAINT_SPIKE'}).label,
        'Spam complaints spike',
      );
      expect(EmailAlert.fromJson(const {'kind': 'NEW_KIND'}).label, 'New kind');
      expect(o.problems.single.whatHappened, 'Bounced (permanent)');

      expect(rateText('0.0123'), '1.2%');
      expect(rateText('0.35'), '35%');
      expect(rateText('0'), '0%');
      expect(rateText(null), '–');
      expect(rateText('x'), '–');

      expect(emailKindLabel('saved-search-alert'), 'Saved search alert');
      expect(emailKindLabel('sign_in_code'), 'Sign in code');
      expect(emailKindLabel(''), 'Email');

      String what(Map<String, dynamic> j) =>
          EmailProblem.fromJson(j).whatHappened;
      expect(what(const {'delivery_state': 'COMPLAINED'}), 'Marked as spam');
      expect(
        what(const {'delivery_state': 'BOUNCED', 'bounce_type': 'hard'}),
        'Bounced (permanent)',
      );
      expect(
        what(const {'delivery_state': 'BOUNCED', 'bounce_type': 'Transient'}),
        'Bounced (temporary)',
      );
      expect(
        what(const {'reason': 'suppressed'}),
        'Not sent: address suppressed',
      );
      expect(what(const {}), 'Refused by the provider');

      final s = EmailSuppression.fromJson(suppression(hashA, 'COMPLAINT'));
      expect(s.fingerprint, 'abcdef012345');
      expect(s.reasonLabel, 'Marked our email as spam');
      expect(
        EmailSuppression.fromJson(const {
          'hash': 'abc',
          'reason': 'HARD_BOUNCE',
        }).reasonLabel,
        'Address bounced permanently',
      );
      expect(
        EmailSuppression.fromJson(const {'hash': 'abc'}).fingerprint,
        'abc',
      );
    });

    test('file scan report, read tolerantly', () {
      final at = DateTime.utc(2030, 1, 1, 12);
      final empty = FileScanReport.fromJson(const {}, at);
      expect(empty.scanning, isFalse);
      expect(empty.anyCount, isFalse);
      expect(empty.oldestWait, isNull);
      expect(empty.count('PENDING'), 0);

      final r = FileScanReport.fromJson({
        'scanner': ' ClamAV ',
        'counts': {'PENDING': 2, 'CLEAN': 10, 'BAD': 'x'},
        'oldest_pending_at': '2030-01-01T11:40:00Z',
        'pending': [
          scanItem('p-1', uploader: 'Tariro'),
          {'kind': 'X'},
          'junk',
        ],
        'infected': [
          {
            'id': 'i-1',
            'uploader': {'name': '', 'email': 'a@example.test'},
          },
          {
            'id': 'i-2',
            'uploaded_by': {'name': 'Rudo'},
          },
        ],
        'process_counts': {
          'zeta': 1,
          'async.ERROR': 2,
          'sync.CLEAN': 5,
          'alpha.CLEAN': 1,
        },
      }, at);
      expect(r.scanning, isTrue);
      expect(r.scannerName, 'ClamAV');
      expect(r.count('PENDING'), 2);
      expect(r.counts.containsKey('BAD'), isFalse);
      expect(r.pending.single.uploader, 'Tariro');
      expect(r.pending.single.kindLabel, 'Application file');
      expect(r.infected.first.uploader, 'a@example.test');
      expect(r.infected.last.uploader, 'Rudo');
      expect(r.infected.first.sizeBytes, isNull);
      expect(r.showsUploader, isTrue);
      expect(r.oldestWait, const Duration(minutes: 20));
      expect(
        [for (final (k, _) in r.processCounts) k],
        ['sync.CLEAN', 'async.ERROR', 'alpha.CLEAN', 'zeta'],
      );
      expect(
        FileScanReport.fromJson(const {'scanner': 'none'}, at).scanning,
        isFalse,
      );
      expect(
        FileScanReport.fromJson(const {'scanner': 'other'}, at).scannerName,
        'other',
      );
      expect(
        FileScanReport.fromJson(const {
          'oldest_pending_at': '2030-01-01T13:00:00Z',
        }, at).oldestWait,
        Duration.zero,
      );

      expect(scanKindLabel(''), 'File');
      expect(scanKindLabel('ONBOARDING_DOCUMENT'), 'Verification document');
      expect(scanKindLabel('NEW_THING'), 'New thing');
      expect(processLabel('sync.CLEAN'), 'Images checked on upload: clean');
      expect(
        processLabel('sync.INFECTED'),
        'Images checked on upload: unsafe, refused',
      );
      expect(
        processLabel('async.ERROR'),
        'Documents checked by this process: could not be checked',
      );
      expect(processLabel('other.SOME_THING'), 'Other: some thing');
      expect(processLabel('plain_key'), 'Plain key');

      expect(sizeText(null), 'Unknown size');
      expect(sizeText(1), '1 byte');
      expect(sizeText(500), '500 bytes');
      expect(sizeText(3 * 1024), '3 KB');
      expect(sizeText(1536 * 1024), '1.5 MB');
      expect(sizeText(24 * 1024 * 1024), '24 MB');

      expect(waitText(const Duration(seconds: 30)), 'under a minute');
      expect(waitText(const Duration(minutes: 1)), '1 minute');
      expect(waitText(const Duration(minutes: 5)), '5 minutes');
      expect(waitText(const Duration(minutes: 123)), '2 hours 3 minutes');
      expect(waitText(const Duration(hours: 28)), '1 day 4 hours');
    });

    test('audit records and filters', () {
      final e = AuditRecord.fromJson(const {});
      expect(e.id, '');
      expect(e.actorUserId, isNull);
      expect(e.actorText, 'the system');
      expect(e.hasChanges, isFalse);
      expect(e.actionLabel, '');
      final r = AuditRecord.fromJson(
        auditJson('a-1', action: 'SOME_CODE', before: {'status': 'A'}),
      );
      expect(r.actionLabel, 'Some code');
      expect(r.targetBadge, 'Account');
      expect(r.targetText, 'Tariro Moyo');
      expect(r.actorText, 'Rudo Admin');
      expect(r.hasChanges, isTrue);
      expect(
        AuditRecord.fromJson(const {
          'target_type': 'ODD_TYPE',
          'target_id': 'x',
        }).targetBadge,
        'Odd type',
      );

      final clean = cleanAuditFilters((
        targetType: 'NOPE',
        targetId: 'x' * 201,
        action: 'NOPE',
        actorUserId: 'not-a-uuid',
      ));
      expect(clean, noAuditFilters);
      final kept = cleanAuditFilters((
        targetType: 'USER',
        targetId: ' $userId ',
        action: 'USER_SUSPENDED',
        actorUserId: actorId,
      ));
      expect(kept.targetId, userId);
      expect(kept.actorUserId, actorId);
      expect(kept.action, 'USER_SUSPENDED');
    });
  });

  group('email delivery', () {
    testWidgets('overview, spikes, problems and check again', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/email-deliveries': (_) {
          calls++;
          return overviewJson(webhook: false);
        },
      });
      await pumpAdmin(tester, test, const AdminEmailDeliveriesScreen());
      expect(find.text('Delivery reports are off'), findsOneWidget);
      expect(find.text('Bounced (3.5%)'), findsOneWidget);
      expect(find.text('Marked as spam (0%)'), findsOneWidget);
      expect(find.text('Bounced (–)'), findsOneWidget);
      expect(
        find.textContaining('Bounce spike: 6 in the hour to'),
        findsOneWidget,
      );
      expect(find.textContaining('Out of 80 emails accepted'), findsOneWidget);
      expect(find.text('Saved search alert'), findsOneWidget);
      expect(find.text('Bounced (permanent)'), findsOneWidget);
      expect(find.text('Recipient: 0a1b2c3d4e5f'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('email-check-again')));
      expect(calls, 2);
    });

    testWidgets('empty overview', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/email-deliveries': (_) => {'webhook_configured': true},
        },
        roles: ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminEmailDeliveriesScreen());
      expect(find.text('Delivery reports are off'), findsNothing);
      expect(find.text('No spike in the last 7 days.'), findsOneWidget);
      expect(
        find.text('No email has bounced, been marked as spam or been refused.'),
        findsOneWidget,
      );
    });

    testWidgets('error and retry; suppressions still shown', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/email-deliveries': (_) =>
            fail ? failure(500, 'BOOM') : overviewJson(),
      });
      await pumpAdmin(tester, test, const AdminEmailDeliveriesScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      expect(find.text('Suppressed addresses'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Figures'), findsOneWidget);
    });

    testWidgets('list, look up and field error', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/email-deliveries': (_) => overviewJson(),
        'GET /v1/admin/email-deliveries/suppressions': (req) {
          final email = req.url.queryParameters['email'];
          if (email == 'bad') {
            return failure(
              422,
              'VALIDATION',
              fields: {'email': 'Enter an email address.'},
            );
          }
          if (email != null) return {'items': <Object>[]};
          return {
            'items': [
              suppression(hashA, 'COMPLAINT'),
              suppression(hashB, 'HARD_BOUNCE'),
            ],
          };
        },
      });
      await pumpAdmin(tester, test, const AdminEmailDeliveriesScreen());
      expect(
        test.workRequests.where((r) => r.url.path.endsWith('suppressions')),
        isEmpty,
      );
      expect(find.text('List the latest'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('suppression-go')));
      final q = sent(test, 'GET', '/v1/admin/email-deliveries/suppressions');
      expect(q.single.url.queryParameters.containsKey('email'), isFalse);
      expect(find.text('2 suppressed addresses.'), findsOneWidget);
      expect(find.text('abcdef012345'), findsOneWidget);
      expect(find.text('Why: Marked our email as spam'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('suppression-email')),
        'a@example.test',
      );
      await tester.pump();
      expect(find.text('Look up'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('suppression-go')));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/email-deliveries/suppressions',
        ).last.url.queryParameters['email'],
        'a@example.test',
      );
      expect(find.text('This address is not suppressed.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('suppression-email')), 'bad');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(find.text('Enter an email address.'), findsOneWidget);
    });

    testWidgets('no suppressed address', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/email-deliveries': (_) => overviewJson(),
        'GET /v1/admin/email-deliveries/suppressions': (_) => {
          'items': <Object>[],
        },
      });
      await pumpAdmin(tester, test, const AdminEmailDeliveriesScreen());
      await tapShown(tester, find.byKey(const Key('suppression-go')));
      expect(find.text('No address is suppressed.'), findsOneWidget);
    });

    testWidgets('clear a suppression', (tester) async {
      var answer = 'ok';
      final test = await adminSignedIn({
        'GET /v1/admin/email-deliveries': (_) => overviewJson(),
        'GET /v1/admin/email-deliveries/suppressions': (_) => {
          'items': [
            suppression(hashA, 'COMPLAINT'),
            suppression(hashB, 'HARD_BOUNCE'),
          ],
        },
        'DELETE /v1/admin/email-deliveries/suppressions/$hashA': (_) =>
            switch (answer) {
              'field' => failure(
                422,
                'VALIDATION',
                fields: {'reason': 'Too vague.'},
              ),
              'other' => failure(500, 'BOOM'),
              _ => http.Response('', 204),
            },
        'DELETE /v1/admin/email-deliveries/suppressions/$hashB': (_) =>
            failure(404, 'NOT_FOUND'),
      });
      await pumpAdmin(tester, test, const AdminEmailDeliveriesScreen());
      await tapShown(tester, find.byKey(const Key('suppression-go')));

      await tapShown(tester, find.byKey(const Key('clear-$hashA')));
      expect(find.text('Email this address again?'), findsOneWidget);
      expect(
        find.textContaining('This person marked our email as spam.'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'abc');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Say why, in at least 5 characters.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'x' * 501);
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Keep it to 500 characters.'), findsOneWidget);

      answer = 'field';
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        '  They asked again  ',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Too vague.'), findsOneWidget);
      answer = 'other';
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('API says BOOM'), findsOneWidget);
      answer = 'ok';
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      final del = sent(
        test,
        'DELETE',
        '/v1/admin/email-deliveries/suppressions/$hashA',
      );
      expect(bodyOf(del.last), {'reason': 'They asked again'});
      expect(find.text('The address can be emailed again.'), findsOneWidget);
      expect(find.byKey(const Key('suppression-$hashA')), findsNothing);
      expect(find.text('1 suppressed address.'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('clear-$hashB')));
      expect(
        find.textContaining('This address bounced permanently.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Mailbox fixed',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('It was already cleared.'), findsOneWidget);
      expect(find.byKey(const Key('suppression-$hashB')), findsNothing);
    });

    testWidgets('large text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/email-deliveries': (_) => overviewJson(webhook: false),
      });
      await pumpAdmin(
        tester,
        test,
        const AdminEmailDeliveriesScreen(),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('upload scanning', () {
    testWidgets('scanning on, with waiting and unsafe files', (tester) async {
      var calls = 0;
      final oldest = DateTime.now().toUtc().subtract(
        const Duration(minutes: 20),
      );
      final test = await adminSignedIn(
        {
          'GET /v1/admin/file-scans': (_) {
            calls++;
            return {
              'scanner': 'clamav',
              'counts': {
                'PENDING': 1,
                'CLEAN': 9,
                'INFECTED': 1,
                'LEGACY_UNSCANNED': 4,
              },
              'oldest_pending_at': oldest.toIso8601String(),
              'pending': [scanItem('p-1', uploader: 'Tariro Moyo')],
              'infected': [scanItem('i-1')],
              'process_counts': {'sync.CLEAN': 5, 'sync.INFECTED': 1},
            };
          },
        },
        roles: ['PLATFORM_ADMIN'],
      );
      await pumpAdmin(tester, test, const AdminFileScansScreen());
      expect(find.text('Scanning is on'), findsOneWidget);
      expect(find.text('Scanner: ClamAV'), findsOneWidget);
      expect(find.textContaining('Figures as of'), findsOneWidget);
      expect(
        find.text('The oldest file has waited 20 minutes.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('pending-p-1')), findsOneWidget);
      expect(find.text('Uploaded by: Tariro Moyo'), findsOneWidget);
      expect(find.text('Uploaded by: –'), findsOneWidget);
      expect(find.text('Last problem: clamd timeout'), findsOneWidget);
      expect(find.text('Signature: Eicar-Test-Signature'), findsOneWidget);
      expect(find.text('2 KB'), findsNWidgets(2));
      expect(
        find.text('Images checked on upload: unsafe, refused'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.gpp_bad_outlined), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('scans-check-again')));
      expect(calls, 2);
    });

    testWidgets('scanning off, nothing waiting, empty lists', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/file-scans': (_) => {
          'scanner': 'none',
          'counts': {'LEGACY_UNSCANNED': 3},
          'pending': [
            {
              'id': 'p-2',
              'kind': '',
              'size_bytes': null,
              'last_error': null,
              'next_attempt_at': null,
            },
          ],
        },
      });
      await pumpAdmin(tester, test, const AdminFileScansScreen());
      expect(find.text('Scanning is off'), findsOneWidget);
      expect(find.textContaining('from when it was on'), findsOneWidget);
      expect(find.text('Nothing is waiting to be checked.'), findsOneWidget);
      expect(find.text('File'), findsOneWidget);
      expect(find.text('Unknown size'), findsOneWidget);
      expect(find.text('Last problem: None'), findsOneWidget);
      expect(find.text('Next try: –'), findsOneWidget);
      expect(find.text('No file has failed the check.'), findsOneWidget);
      expect(
        find.text('No images have been checked since this server started.'),
        findsOneWidget,
      );
    });

    testWidgets('a short wait, error and retry', (tester) async {
      var fail = true;
      final oldest = DateTime.now().toUtc().subtract(
        const Duration(minutes: 3),
      );
      final test = await adminSignedIn({
        'GET /v1/admin/file-scans': (_) => fail
            ? failure(500, 'BOOM')
            : {'scanner': '', 'oldest_pending_at': oldest.toIso8601String()},
      });
      await pumpAdmin(tester, test, const AdminFileScansScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('3 minutes'), findsOneWidget);
      expect(find.textContaining('Waiting since'), findsOneWidget);
      expect(find.text('No file is being checked right now.'), findsOneWidget);
      expect(find.textContaining('from when it was on'), findsNothing);
    });

    testWidgets('large text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/file-scans': (_) => {
          'scanner': 'clamav',
          'pending': [scanItem('p-1')],
          'infected': [scanItem('i-1')],
          'process_counts': {'sync.CLEAN': 5},
        },
      });
      await pumpAdmin(tester, test, const AdminFileScansScreen(), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('audit log', () {
    testWidgets('list, filters, chips, paging and links', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/audit': (req) {
          final q = req.url.queryParameters;
          final page = int.parse(q['page'] ?? '1');
          return {
            'items': [
              auditJson(
                'a-$page',
                before: {'status': 'ACTIVE', 'extra': null},
                after: {
                  'status': 'SUSPENDED',
                  'meta': {'k': 1},
                  'tags': [1],
                },
              ),
              auditJson(
                'b-$page',
                action: 'REFERENCE_ITEM_CREATED',
                targetType: 'REFERENCE_ITEM',
                targetId: 'account_roles/AGENT',
                actor: null,
              ),
            ],
            'page': page,
            'page_size': 25,
            'total': 30,
          };
        },
      });
      await pumpAdmin(
        tester,
        test,
        const AdminAuditScreen(targetType: 'USER', targetId: userId),
      );
      var q = sent(test, 'GET', '/v1/admin/audit').last.url.queryParameters;
      expect(q, {
        'target_type': 'USER',
        'target_id': userId,
        'page': '1',
        'page_size': '25',
      });
      expect(find.text('30 records · page 1 of 2'), findsOneWidget);
      expect(find.text('Account suspended'), findsWidgets);
      expect(find.text('Account'), findsWidgets);
      expect(find.text('Reference row added'), findsOneWidget);
      expect(find.text('account_roles/AGENT'), findsOneWidget);
      expect(find.textContaining('by the system'), findsOneWidget);
      expect(find.text('Reason: Fake listings'), findsNWidgets(2));
      expect(find.text('Only one account'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('audit-changes-a-1')));
      expect(find.text('Before'), findsOneWidget);
      expect(find.text('Status: SUSPENDED'), findsOneWidget);
      expect(find.text('Extra: –'), findsOneWidget);
      expect(find.text('Meta: {"k":1}'), findsOneWidget);
      expect(find.text('Tags: [1]'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('page-next')));
      q = sent(test, 'GET', '/v1/admin/audit').last.url.queryParameters;
      expect(q['page'], '2');

      // Choose an action and filter: back to page 1, target kept.
      await tapShown(tester, find.byKey(const Key('audit-action')));
      await tester.tap(find.text('Plan retired').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('audit-filter')));
      q = sent(test, 'GET', '/v1/admin/audit').last.url.queryParameters;
      expect(q['action'], 'PLAN_RETIRED');
      expect(q['target_id'], userId);
      expect(q['page'], '1');

      // Remove the one-record chip.
      await tapShown(
        tester,
        find.descendant(
          of: find.byKey(const Key('audit-chip-target')),
          matching: find.byIcon(Icons.close),
        ),
      );
      q = sent(test, 'GET', '/v1/admin/audit').last.url.queryParameters;
      expect(q.containsKey('target_id'), isFalse);
      expect(q['target_type'], 'USER');

      // More by one administrator clears the rest.
      await tapShown(tester, find.byKey(const Key('audit-actor-a-1')));
      q = sent(test, 'GET', '/v1/admin/audit').last.url.queryParameters;
      expect(q, {'actor_user_id': actorId, 'page': '1', 'page_size': '25'});
      expect(find.text('Only one administrator'), findsOneWidget);
      expect(find.byKey(const Key('audit-actor-a-1')), findsNothing);
      await tapShown(
        tester,
        find.descendant(
          of: find.byKey(const Key('audit-chip-actor')),
          matching: find.byIcon(Icons.close),
        ),
      );
      q = sent(test, 'GET', '/v1/admin/audit').last.url.queryParameters;
      expect(q.containsKey('actor_user_id'), isFalse);

      // The target opens the account.
      await tapShown(tester, find.byKey(const Key('audit-target-a-1')));
      expect(find.byType(AdminUserScreen), findsOneWidget);
    });

    testWidgets('subscription and plan targets open their pages', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/admin/audit': (_) => {
          'items': [
            auditJson(
              's-1',
              action: 'SUBSCRIPTION_APPROVED',
              targetType: 'SUBSCRIPTION',
              targetId: actorId,
            ),
            auditJson(
              'p-1',
              action: 'PLAN_RETIRED',
              targetType: 'SUBSCRIPTION_PLAN',
              targetId: userId,
            ),
          ],
          'page': 1,
          'page_size': 25,
          'total': 1,
        },
      });
      await pumpAdmin(tester, test, const AdminAuditScreen());
      await tapShown(tester, find.byKey(const Key('audit-target-s-1')));
      expect(find.byType(AdminSubscriptionScreen), findsOneWidget);
      await goBack(tester);
      await tapShown(tester, find.byKey(const Key('audit-target-p-1')));
      expect(find.byType(AdminPlanScreen), findsOneWidget);
      await goBack(tester);
      expect(sent(test, 'GET', '/v1/admin/audit'), hasLength(1));
    });

    testWidgets('empty, filtered empty, error and retry', (tester) async {
      var fail = false;
      final test = await adminSignedIn({
        'GET /v1/admin/audit': (_) => fail
            ? failure(500, 'BOOM')
            : {'items': <Object>[], 'page': 1, 'page_size': 25, 'total': 0},
      });
      await pumpAdmin(tester, test, const AdminAuditScreen());
      expect(find.text('Nothing has been recorded yet'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('audit-target')));
      await tester.tap(find.text('Plans').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('audit-filter')));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/audit',
        ).last.url.queryParameters['target_type'],
        'SUBSCRIPTION_PLAN',
      );
      expect(find.text('No records match those filters'), findsOneWidget);
      await tapShown(tester, find.text('Clear filters'));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/audit',
        ).last.url.queryParameters.containsKey('target_type'),
        isFalse,
      );
      expect(find.text('Nothing has been recorded yet'), findsOneWidget);

      fail = true;
      await tester.pumpWidget(const SizedBox());
      await pumpAdmin(
        tester,
        test,
        AdminAuditScreen(key: UniqueKey(), targetType: 'BAD'),
      );
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/audit',
        ).last.url.queryParameters.containsKey('target_type'),
        isFalse,
      );
      expect(find.text('API says BOOM'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Nothing has been recorded yet'), findsOneWidget);
    });

    testWidgets('large text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/audit': (_) => {
          'items': [
            auditJson('a-1', before: {'status': 'ACTIVE'}),
          ],
          'page': 1,
          'page_size': 25,
          'total': 1,
        },
      });
      await pumpAdmin(
        tester,
        test,
        const AdminAuditScreen(targetType: 'USER', targetId: userId),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('1 record'), findsOneWidget);
    });
  });

  group('roles', () {
    for (final (name, screen) in [
      ('email delivery', const AdminEmailDeliveriesScreen() as Widget),
      ('upload scanning', const AdminFileScansScreen()),
      ('the audit log', const AdminAuditScreen()),
    ]) {
      testWidgets('without the role: $name', (tester) async {
        final test = await adminSignedIn(const {}, roles: ['FINANCE_ADMIN']);
        await pumpAdmin(tester, test, screen);
        expect(find.byType(RoleNoAccess), findsOneWidget);
        expect(find.text('You do not have access to $name'), findsOneWidget);
        expect(
          test.workRequests.where(
            (r) => r.url.path.startsWith('/v1/admin/') && r.method == 'GET',
          ),
          isEmpty,
        );
      });
    }
    testWidgets('support may not see upload scanning', (tester) async {
      final test = await adminSignedIn(const {}, roles: ['SUPPORT']);
      await pumpAdmin(tester, test, const AdminFileScansScreen());
      expect(find.byType(RoleNoAccess), findsOneWidget);
    });
  });
}
