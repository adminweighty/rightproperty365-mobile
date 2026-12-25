import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/features/admin/billing/plans_screens.dart';
import 'package:rightproperty365/features/admin/insights/notification_health_screen.dart';
import 'package:rightproperty365/features/admin/insights/reports_screen.dart';
import 'package:rightproperty365/features/analytics/statistics_screen.dart';
import 'package:rightproperty365/features/help/faq.dart';
import 'package:rightproperty365/features/help/faq_screen.dart';
import 'package:rightproperty365/features/listings/presentation/stay_availability_section.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';
import 'package:rightproperty365/features/signing/verify_document_screen.dart';

import 'admin_insights_a_test.dart' show countries, reference, reportJson;
import 'admin_pages_support.dart' show adminSignedIn, pumpAdmin, tapShown;
import 'admin_plans_tax_test.dart' show plansJson;
import 'analytics_test.dart' as analytics;
import 'support.dart';
import 'tradesmen_test.dart' show sent;
import 'work_test.dart' show bodyOf, failure, serve, settle;

void main() {
  group('questions and answers', () {
    final source = File('assets/faq/faq.json').readAsStringSync();

    test('the bundled questions are whole', () {
      final categories = parseFaq(source);
      final questions = [for (final c in categories) ...c.questions];
      expect(categories.length, greaterThanOrEqualTo(8));
      expect(questions.length, greaterThanOrEqualTo(40));
      expect({for (final q in questions) q.id}.length, questions.length);
      for (final q in questions) {
        expect(q.question, isNotEmpty, reason: q.id);
        expect(q.answer, isNotEmpty, reason: q.id);
        for (final b in q.answer) {
          expect(b.text.trim(), isNotEmpty, reason: q.id);
        }
      }
      // A link inside the answers to another question names a real one.
      final ids = {for (final q in questions) q.id};
      for (final q in questions) {
        for (final link in q.answer.expand((b) => b.links)) {
          final href = link.href!;
          if (href.startsWith('#') || href.startsWith('/faq#')) {
            expect(ids, contains(href.split('#').last), reason: q.id);
          }
        }
      }
    });

    testWidgets('search narrows them; a link opens its question', (
      tester,
    ) async {
      final test = TestServices();
      await pumpInApp(
        tester,
        test,
        const FaqScreen(),
        size: const Size(390, 9000),
      );
      await settle(tester);
      expect(find.text('What is RightProperty365?'), findsOneWidget);
      expect(find.text('How do I contact support?'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('faq-search')),
        'contact support',
      );
      await settle(tester);
      expect(find.text('What is RightProperty365?'), findsNothing);
      await tester.tap(find.text('How do I contact support?'));
      await settle(tester);
      await tester.tap(find.text('support@rightproperty365.com').first);
      await settle(tester);
      expect(test.opened.single.scheme, 'mailto');

      await tester.enterText(find.byKey(const Key('faq-search')), 'zzzz');
      await settle(tester);
      expect(find.byKey(const Key('faq-none')), findsOneWidget);
    });

    testWidgets('opens on the question a link names, at 200% text', (
      tester,
    ) async {
      final test = TestServices();
      await pumpInApp(
        tester,
        test,
        const FaqScreen(open: 'contact-support'),
        textScale: 2,
        size: const Size(320, 30000),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Tell us the email address'), findsOneWidget);
    });

    test('website links to them open in the app', () async {
      final test = TestServices();
      final faq = await resolveNotificationLink(
        '/faq#contact-support',
        test.services,
      );
      expect((faq as InApp).location, '/faq#contact-support');
      final verify = await resolveNotificationLink(
        '/verify?reference=RPA-2026-000123',
        test.services,
      );
      expect(
        (verify as InApp).location,
        Routes.verifyDocument('RPA-2026-000123'),
      );
    });
  });

  group('checking a signed document', () {
    const found = {
      'reference': 'RPA-2026-000123',
      'status': 'COMPLETED',
      'completed_at': '2026-12-01T10:00:00Z',
      'original_sha256': 'aa11',
      'final_sha256': 'bb22',
      'signatures': 2,
      'statement': 'This says only that the document was completed here.',
    };

    testWidgets('a reference: badly written, unknown, then found', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/verify/RPA-2026-000999': (_) => failure(404, 'NOT_FOUND'),
        'GET /v1/verify/RPA-2026-000123': (_) => found,
      });
      await pumpInApp(
        tester,
        test,
        const VerifyDocumentScreen(),
        size: const Size(390, 2400),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('verify-check')));
      await settle(tester);
      expect(
        find.text('Enter the reference, like RPA-2026-000123.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('verify-reference')),
        'hello',
      );
      await tester.tap(find.byKey(const Key('verify-check')));
      await settle(tester);
      expect(
        find.text('A reference looks like RPA-2026-000123.'),
        findsOneWidget,
      );
      expect(test.workRequests, isEmpty);

      await tester.enterText(
        find.byKey(const Key('verify-reference')),
        ' rpa-2026-000999 ',
      );
      await tester.tap(find.byKey(const Key('verify-check')));
      await settle(tester);
      expect(
        find.text('No completed document has the reference RPA-2026-000999'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('verify-reference')),
        'RPA-2026-000123',
      );
      await tester.tap(find.byKey(const Key('verify-check')));
      await settle(tester);
      expect(
        find.text('This reference is a completed document'),
        findsOneWidget,
      );
      expect(find.text('bb22'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('a PDF: no match shows its fingerprint; a match says so', (
      tester,
    ) async {
      final test = TestServices();
      var match = false;
      serve(test, {
        'POST /v1/verify': (_) => match
            ? {...found, 'match': true, 'document': 'FINAL'}
            : failure(404, 'NOT_FOUND'),
      });
      await pumpInApp(
        tester,
        test,
        const VerifyDocumentScreen(reference: 'nonsense'),
        size: const Size(390, 2400),
      );
      await settle(tester);
      // A reference that is not one is not checked by itself.
      expect(test.workRequests, isEmpty);

      test.pickedFile = (bytes: utf8.encode('%PDF-1.7 x'), name: 'lease.pdf');
      await tester.tap(find.byKey(const Key('verify-file')));
      await settle(tester);
      expect(
        find.text('This file does not match any completed document'),
        findsOneWidget,
      );
      // SHA-256 of the bytes chosen, worked out on the phone.
      expect(find.textContaining(RegExp(r'^[0-9a-f]{64}$')), findsOneWidget);
      expect(
        latin1.decode(sent(test, 'POST', '/v1/verify').single.bodyBytes),
        contains('filename="lease.pdf"'),
      );

      match = true;
      await tester.tap(find.byKey(const Key('verify-file')));
      await settle(tester);
      expect(
        find.text('This file is a completed document, unchanged'),
        findsOneWidget,
      );
    });

    testWidgets('opened with a reference, it checks at once', (tester) async {
      final test = TestServices();
      serve(test, {'GET /v1/verify/RPA-2026-000123': (_) => found});
      await pumpInApp(
        tester,
        test,
        const VerifyDocumentScreen(reference: 'RPA-2026-000123'),
        textScale: 2,
        size: const Size(320, 6000),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('verify-result')), findsOneWidget);
    });
  });

  group('a short stay', () {
    Map<String, Object?> calendar(List<bool> free) => {
      'listing': {'slug': 'stay-1'},
      'timezone': 'Africa/Harare',
      'min_nights': 2,
      'max_guests': 4,
      'from': '2027-01-30',
      'to': '2027-02-03',
      'days': [
        for (final (i, f) in free.indexed)
          {
            'date': DateTime.utc(
              2027,
              1,
              30 + i,
            ).toIso8601String().substring(0, 10),
            'available': f,
          },
      ],
      'availability_updated_at': null,
    };

    testWidgets('shows which nights are free, in words too', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/listings/stay-1/availability': (_) =>
            calendar([false, false, true, true, false]),
      });
      await pumpInApp(
        tester,
        test,
        const Scaffold(
          body: SingleChildScrollView(
            child: StayAvailabilitySection(slug: 'stay-1'),
          ),
        ),
        size: const Size(390, 2400),
      );
      await settle(tester);
      expect(
        find.text(
          'Next free night: Monday 1 February. 2 of the next 5 nights are free.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Minimum stay: 2 nights · up to 4 guests'),
        findsOneWidget,
      );
      expect(find.text('January 2027'), findsOneWidget);
      expect(
        find.bySemanticsLabel('February 2027: free 1 to 2'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('January 2027: no free nights'),
        findsOneWidget,
      );
    });

    testWidgets('holds at 200% text; says nothing when it cannot be read', (
      tester,
    ) async {
      final test = TestServices();
      var broken = false;
      serve(test, {
        'GET /v1/listings/stay-1/availability': (_) =>
            broken ? failure(404, 'NOT_FOUND') : calendar([false, false]),
      });
      await pumpInApp(
        tester,
        test,
        const Scaffold(
          body: SingleChildScrollView(
            child: StayAvailabilitySection(slug: 'stay-1'),
          ),
        ),
        textScale: 2,
        size: const Size(320, 4000),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('No free nights in the next 2 days.'), findsOneWidget);

      broken = true;
      await pumpInApp(
        tester,
        test,
        const Scaffold(
          body: StayAvailabilitySection(key: Key('again'), slug: 'stay-1'),
        ),
      );
      await settle(tester);
      expect(find.text('Availability'), findsNothing);
    });
  });

  testWidgets('statistics of one listing', (tester) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/analytics/listings/l-1': (r) => analytics.reportJson(
        period: r.url.queryParameters['period'] ?? '30d',
      ),
    });
    await pumpInApp(
      tester,
      test,
      const ListingStatisticsScreen(listingId: 'l-1', title: 'Thatched lodge'),
      size: const Size(390, 6000),
    );
    await settle(tester);
    expect(find.text('Thatched lodge'), findsOneWidget);
    expect(find.byKey(const Key('stat-views')), findsOneWidget);
    await tester.tap(find.text('7 days'));
    await settle(tester);
    expect(
      sent(
        test,
        'GET',
        '/v1/analytics/listings/l-1',
      ).last.url.queryParameters['period'],
      '7d',
    );
    await tester.tap(find.text('Detailed reports on the website'));
    await settle(tester);
    expect(test.opened.single.path, '/agent/analytics/listings/l-1');
  });

  group('administrators', () {
    test('the verdict on notification health', () {
      expect(const NotificationHealth().verdict.tone.name, 'success');
      expect(
        const NotificationHealth(deadLetterBacklog: 1).verdict.title,
        '1 notification was given up on.',
      );
      expect(
        const NotificationHealth(
          deadLetterBacklog: 3,
          oldestUnattemptedAgeSeconds: 16 * 60,
        ).verdict.title,
        'A notification has waited 16 minutes without being tried.',
      );
      expect(ageText(45), '45 seconds');
      expect(ageText(3600), '1 hour');
      expect(ageText(2 * 86400), '2 days');
    });

    testWidgets('notification health, and who may read it', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/notifications/health': (_) => {
            'push': {'enabled': false, 'provider': 'disabled'},
            'deliveries': {
              'PUSH': {'PENDING': 2, 'DEAD': 1},
              'EMAIL': {'PROVIDER_ACCEPTED': 40},
            },
            'dead_letter_backlog': 1,
            'oldest_unattempted_at': '2026-12-25T08:00:00Z',
            'oldest_unattempted_age_seconds': 120,
            'notifications_last_24h': 57,
            'unread_total': 300,
            'generated_at': '2026-12-25T08:02:00Z',
          },
        },
        roles: ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminNotificationHealthScreen());
      expect(find.text('1 notification was given up on.'), findsOneWidget);
      expect(find.text('Phone notifications are off'), findsOneWidget);
      expect(find.byKey(const Key('health-PUSH-DEAD')), findsOneWidget);
      expect(
        find.textContaining('Email: Handed to the provider'),
        findsOneWidget,
      );
      expect(find.textContaining('has waited 2 minutes'), findsOneWidget);

      final finance = await adminSignedIn({}, roles: ['FINANCE_ADMIN']);
      await pumpAdmin(
        tester,
        finance,
        const AdminNotificationHealthScreen(key: Key('f')),
      );
      expect(
        finance.workRequests.where((r) => r.url.path.endsWith('/health')),
        isEmpty,
      );
    });

    testWidgets('loads the fees schedule after a confirmation', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) => plansJson(),
        'GET /v1/reference': (_) => reference,
        'POST /v1/admin/subscription-plans/schedule': (_) => {
          'schedule': {
            'version': '2026-12-01',
            'created': 12,
            'updated': 3,
            'retired': 0,
            'skipped': ['OLD-1'],
          },
        },
      });
      await pumpAdmin(
        tester,
        test,
        const AdminPlansScreen(),
        size: const Size(390, 9000),
      );
      await tapShown(tester, find.byKey(const Key('load-schedule')));
      expect(find.text('Load the fees schedule?'), findsOneWidget);
      await tester.tap(find.text('Also retire every package made by hand'));
      await settle(tester);
      await tester.tap(find.text('Load the schedule'));
      await settle(tester);
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/subscription-plans/schedule').single,
        ),
        {'retire_others': true},
      );
      expect(find.byKey(const Key('schedule-loaded')), findsOneWidget);
      expect(
        find.textContaining(
          '12 created, 3 updated, 0 retired. Left as they are',
        ),
        findsOneWidget,
      );
      // The list is read again.
      expect(sent(test, 'GET', '/v1/admin/subscription-plans').length, 2);
    });

    testWidgets('downloads a report spreadsheet for the dates on screen', (
      tester,
    ) async {
      var allowed = true;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/reference': (_) => reference,
        'GET /v1/admin/reports/summary': (_) => reportJson(),
        'GET /v1/admin/reports/users.csv': (_) => allowed
            ? http.Response('id,email\n', 200)
            : failure(403, 'FORBIDDEN'),
      });
      await pumpAdmin(
        tester,
        test,
        const AdminReportsScreen(),
        size: const Size(390, 14000),
      );
      await tapShown(
        tester,
        find.byKey(const Key('report-download-users-save')),
      );
      expect(test.savedFiles.single.name, 'users-2026-11-03-to-2026-12-02.csv');
      expect(test.savedFiles.single.mimeType, 'text/csv');
      expect(find.byKey(const Key('report-download-note')), findsOneWidget);

      allowed = false;
      await tapShown(
        tester,
        find.byKey(const Key('report-download-users-save')),
      );
      expect(test.savedFiles, hasLength(1));
      expect(
        find.text('Your administrator role cannot download this file.'),
        findsOneWidget,
      );
    });
  });
}
