import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/widgets/code_boxes.dart';
import 'package:rightproperty365/core/widgets/password_field.dart';
import 'package:rightproperty365/features/auth/data/auth_models.dart';
import 'package:rightproperty365/features/auth/presentation/auth_screens.dart';
import 'package:rightproperty365/features/portal/portal_charts.dart';
import 'package:rightproperty365/features/portal/portal_dashboard_screen.dart';
import 'package:rightproperty365/features/portal/portal_data.dart';
import 'package:rightproperty365/features/portal/portal_nav.dart';
import 'package:rightproperty365/features/workspace/workspace.dart';

import 'analytics_test.dart' show reportJson;
import 'support.dart';
import 'work_test.dart' show failure, serve, settle;

Map<String, dynamic> organisationJson({String role = 'OWNER'}) => {
  'id': 'org-1',
  'name': 'Sample Estates',
  'kind': 'AGENCY',
  'market_code': 'ZW',
  'role': role,
  'role_label': 'Agency Principal',
  'can_see_members': true,
  'can_assign_work': true,
  'can_manage_listings': true,
  'can_manage_team': role == 'OWNER',
  'can_create_leases': true,
};

Map<String, dynamic> dashboardJson({
  bool organisation = true,
  bool directOwner = false,
}) => {
  'kind': directOwner ? 'DIRECT_OWNER' : 'PROFESSIONAL',
  'name': 'Tendai Ncube',
  'roles': [
    {'role': 'AGENT', 'label': 'Independent Agent', 'status': 'ACTIVE'},
    {'role': 'LANDLORD', 'label': 'Landlord', 'status': 'PENDING_VERIFICATION'},
  ],
  'organisations': [if (organisation) organisationJson()],
  'direct_owner': directOwner,
  'capabilities': {
    'receives_requests': true,
    'receives_business_enquiries': false,
    'manages_appointments': true,
    'manages_listings': true,
    'sees_team': true,
    'creates_leases': true,
  },
  'onboarding': [
    {
      'role': 'LANDLORD',
      'role_label': 'Landlord',
      'status': 'SUBMITTED',
      'status_label': 'Submitted',
    },
    {
      'role': 'AGENT',
      'role_label': 'Independent Agent',
      'status': 'APPROVED',
      'status_label': 'Approved',
    },
  ],
  'counters': [
    {
      'key': 'requests.new',
      'label': 'New requests',
      'value': 3,
      'group': 'requests',
      'target': 'requests',
    },
    {
      'key': 'listings.status.PUBLISHED',
      'label': 'Live',
      'value': 7,
      'group': 'listings',
      'target': 'listings',
    },
    {
      'key': 'agreements.waiting_for_you',
      'label': 'Waiting for you',
      'value': 1,
      'group': 'leases',
      'target': 'signing_requests',
    },
  ],
  'needs_attention': 4,
  'next_actions': [
    {
      'code': 'ANSWER_REQUESTS',
      'text': 'new requests to answer',
      'target': 'requests',
      'count': 3,
      'role': null,
    },
    {
      'code': 'FINISH_PROFILE',
      'text': 'Finish your public profile on the website',
      'target': 'profile',
      'count': null,
      'role': null,
    },
  ],
  'recent': {
    'received_requests': [
      {
        'request_id': 'req-9',
        'contact': {'name': 'Chipo Banda'},
        'listing': {'title': 'Garden flat in Avondale'},
        'stage': 'NEW_ENQUIRY',
        'stage_label': 'New enquiry',
        'created_at': '2030-03-01T08:00:00Z',
      },
    ],
    'my_requests': <Object>[],
    'appointments': [
      {
        'id': 'ap-1',
        'reference': 'AP-1',
        'type': 'VIEWING',
        'status': 'CONFIRMED',
        'status_label': 'Confirmed',
        'start_utc': '2030-03-05T08:00:00Z',
        'timezone': 'Africa/Harare',
        'listing': {'title': 'Garden flat in Avondale'},
        'side': 'PROFESSIONAL',
      },
    ],
  },
};

Map<String, dynamic> funnelJson() => {
  'received': 20,
  'steps': [
    {
      'step': 'RECEIVED',
      'label': 'Received',
      'reached': 20,
      'conversion_from_received': '1.0000',
    },
    {
      'step': 'CONTACTED',
      'label': 'Contacted',
      'reached': 15,
      'conversion_from_received': '0.7500',
    },
    {
      'step': 'CONVERTED',
      'label': 'Converted',
      'reached': 5,
      'conversion_from_received': '0.2500',
    },
  ],
  'response_time': {
    'responded': 18,
    'never_responded': 2,
    'median_minutes': 95.0,
    'within_1h': 8,
    'within_1h_rate': '0.4000',
    'within_24h': 16,
    'within_24h_rate': '0.8000',
  },
  'by_agent': [
    {
      'user_id': 'u-1',
      'name': 'Rudo Moyo',
      'received': 12,
      'converted': 4,
      'conversion_rate': '0.3333',
      'median_first_response_minutes': 40,
    },
    {
      'user_id': 'u-2',
      'name': 'Tatenda Dube',
      'received': 8,
      'converted': 1,
      'conversion_rate': '0.1250',
      'median_first_response_minutes': 300,
    },
  ],
  'by_request_type': [
    {
      'request_type': 'VIEWING',
      'label': 'Viewing',
      'received': 14,
      'converted': 4,
    },
  ],
  'by_listing': [
    {
      'listing_id': 'l-1',
      'listing': {'title': 'Garden flat in Avondale'},
      'received': 9,
      'converted': 3,
    },
  ],
  'by_campaign': [
    {
      'campaign': {
        'source': 'facebook',
        'medium': 'social',
        'campaign': 'spring',
      },
      'received': 4,
      'converted': 1,
    },
    {'campaign': null, 'received': 16, 'converted': 4},
  ],
};

final today = DateTime.utc(2030, 3, 2);

void main() {
  group('the data', () {
    test('reads the dashboard', () {
      final d = PortalDashboard.fromJson(dashboardJson());
      expect(d.needsAttention, 4);
      expect(d.liveListings, 7);
      expect(d.roles.map((r) => r.label), ['Independent Agent', 'Landlord']);
      // An approved application is not "open".
      expect(d.onboarding.single.roleLabel, 'Landlord');
      expect(d.receivedRequests.single.contactName, 'Chipo Banda');
      expect(d.appointments.single.received, isTrue);
      expect(d.work.organisations.single.id, 'org-1');
    });

    test('reads the lead funnel and its four-place rates', () {
      final f = LeadFunnelReport.fromJson(funnelJson());
      expect(f.converted, 5);
      expect(f.conversion, 0.25);
      expect(f.within24hRate, 0.8);
      // The row without a campaign is not a campaign.
      expect(f.byCampaign.single.label, 'spring (facebook)');
    });

    test('numbers in words', () {
      expect(formatDuration(95), '1 h 35 min');
      expect(formatDuration(0.4), 'Under 1 min');
      expect(formatDuration(2880), '2 days');
      expect(formatDuration(null), isNull);
      expect(formatShare(0.25), '25%');
      expect(formatShare(0.025), '2.5%');
      expect(niceMax(37), 50);
      expect(niceMax(0), 1);
      expect(niceMax(200), 200);
    });

    test('missing days are filled with nought', () {
      final days = fillDays(
        [(date: DateTime.utc(2030, 3, 2), value: 4)],
        DateTime.utc(2030, 2, 28),
        DateTime.utc(2030, 3, 2),
      );
      expect(days.map((d) => d.value), [0, 0, 4]);
    });
  });

  group('who has a portal', () {
    test('members and owners; not a customer', () {
      expect(usesPortal(testUser), isTrue);
      expect(
        usesPortal(
          const User(
            id: 'u',
            name: 'Seeker',
            email: 's@example.test',
            emailVerified: true,
            accountRoles: [AccountRole('CONSUMER', 'ACTIVE')],
          ),
        ),
        isFalse,
      );
      expect(usesPortal(null), isFalse);
    });

    test('only the pages the person may use, grouped', () {
      final owner = Workspace.fromJson(dashboardJson());
      final groups = portalGroups(owner, testUser);
      expect(groups.map((g) => g.label), [
        'Leads',
        'Listings',
        'Lettings',
        'Documents',
        'Business',
        'On the website',
      ]);
      final agent = Workspace.fromJson({
        'organisations': [organisationJson(role: 'AGENT')],
        'capabilities': {'manages_listings': true},
      });
      final pages = [
        for (final g in portalGroups(agent, testUser))
          for (final p in g.pages) p.id,
      ];
      expect(pages, isNot(contains('team-org-1')));
      expect(pages, isNot(contains('leases')));
      expect(pages, isNot(contains('invoices')));
    });

    testWidgets('the Account tab opens it', (tester) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpInApp(tester, test, const AccountScreen());
      await settle(tester);
      expect(find.byKey(const Key('open-portal')), findsOneWidget);
      expect(Routes.portal, '/portal');
    });
  });

  group('the dashboard', () {
    late List<http.Request> asked;

    TestServices served({
      bool analytics = true,
      Map<String, dynamic>? dashboard,
    }) {
      final test = TestServices();
      asked = [];
      serve(test, {
        'GET /v1/me/dashboard': (r) => dashboard ?? dashboardJson(),
        'GET /v1/analytics/organisations/org-1': (r) {
          asked.add(r);
          return analytics ? reportJson() : failure(403, 'FORBIDDEN');
        },
        'GET /v1/agent/organisations/org-1/reports/lead-funnel': (r) {
          asked.add(r);
          return funnelJson();
        },
        'GET /v1/me/reports/lead-funnel': (r) {
          asked.add(r);
          return funnelJson();
        },
      });
      return test;
    }

    testWidgets('welcome band, figures and the two charts', (tester) async {
      final test = served();
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpInApp(tester, test, PortalDashboardScreen(today: today));
      await settle(tester);

      expect(find.text('Professional portal'), findsOneWidget);
      expect(find.text('Hello, Tendai'), findsOneWidget);
      expect(find.text('Landlord (being checked)'), findsOneWidget);
      expect(find.text('need your attention'), findsOneWidget);
      expect(find.text('listings live'), findsOneWidget);

      // Each report read once, for the last 30 days.
      final funnel = asked.singleWhere((r) => r.url.path.contains('funnel'));
      expect(funnel.url.queryParameters, {
        'from': '2030-02-01',
        'to': '2030-03-02',
      });
      expect(
        asked
            .singleWhere((r) => r.url.path.contains('analytics'))
            .url
            .queryParameters['period'],
        '30d',
      );

      expect(find.byKey(const Key('action-ANSWER_REQUESTS')), findsOneWidget);
      for (final key in [
        'kpi-views',
        'kpi-enquiries',
        'kpi-received',
        'kpi-converted',
        'kpi-first-response',
        'kpi-within-day',
        'kpi-saves',
        'kpi-viewings',
      ]) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      expect(find.text('1 h 35 min'), findsOneWidget);
      // On a figure card and on its gauge.
      expect(find.text('80%'), findsNWidgets(2));
      expect(find.byKey(const Key('chart-gauges')), findsOneWidget);
      expect(find.text('Sample Estates, last 30 days'), findsOneWidget);
      expect(find.byKey(const Key('chart-views')), findsOneWidget);
      expect(find.byKey(const Key('chart-funnel')), findsOneWidget);
      // Every bar's number is text too.
      expect(find.byKey(const Key('bar-CONVERTED')), findsOneWidget);
    });

    testWidgets('a touched column is read out; the figures as a table', (
      tester,
    ) async {
      final test = served();
      await pumpInApp(tester, test, PortalDashboardScreen(today: today));
      await settle(tester);
      final chart = find.byKey(const Key('chart-views'));
      final columns = find.descendant(
        of: chart,
        matching: find.byKey(const Key('chart-columns')),
      );
      // The last day (2 March) is at the right edge.
      await tester.tapAt(tester.getTopRight(columns) + const Offset(-2, 60));
      await tester.pump();
      expect(
        find.descendant(
          of: chart,
          matching: find.text('Sat 2 March: 25 listing views'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: chart,
          matching: find.text('Show the figures as a table'),
        ),
      );
      await settle(tester);
      expect(find.text('Fri 1 March'), findsOneWidget);
    });

    testWidgets('the other tabs: performance, activity and workspace', (
      tester,
    ) async {
      final test = served();
      await pumpInApp(tester, test, PortalDashboardScreen(today: today));
      await settle(tester);
      final calls = asked.length;

      await tester.ensureVisible(
        find.byKey(const Key('portal-tab-performance')),
      );
      await tester.tap(find.byKey(const Key('portal-tab-performance')));
      await settle(tester);
      for (final key in [
        'chart-enquiries',
        'chart-response',
        'chart-top-listings',
        'chart-listings',
        'chart-team',
        'chart-types',
        'chart-campaigns',
        'chart-sources',
        'chart-devices',
      ]) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      expect(find.text('Within an hour'), findsOneWidget);
      // Only the open tab is drawn.
      expect(find.byKey(const Key('kpi-views')), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('portal-tab-activity')));
      await tester.tap(find.byKey(const Key('portal-tab-activity')));
      await settle(tester);
      expect(find.byKey(const Key('counter-requests.new')), findsOneWidget);
      expect(find.byKey(const Key('recent-request-req-9')), findsOneWidget);
      expect(find.textContaining('Harare time'), findsWidgets);

      await tester.ensureVisible(find.byKey(const Key('portal-tab-workspace')));
      await tester.tap(find.byKey(const Key('portal-tab-workspace')));
      await settle(tester);
      expect(find.byKey(const Key('onboarding-Landlord')), findsOneWidget);
      expect(find.byKey(const Key('workspace-inbox')), findsOneWidget);
      expect(find.text('Lettings'), findsOneWidget);

      // Changing tab never asks again.
      expect(asked.length, calls);
    });

    testWidgets('a report it may not read leaves its part out', (tester) async {
      final test = served(analytics: false);
      await pumpInApp(tester, test, PortalDashboardScreen(today: today));
      await settle(tester);
      expect(find.byKey(const Key('kpi-views')), findsNothing);
      expect(find.byKey(const Key('chart-views')), findsNothing);
      expect(find.byKey(const Key('kpi-received')), findsOneWidget);
    });

    testWidgets('an owner without an organisation reads their own funnel', (
      tester,
    ) async {
      final test = served(
        dashboard: dashboardJson(organisation: false, directOwner: true),
      );
      await pumpInApp(tester, test, PortalDashboardScreen(today: today));
      await settle(tester);
      expect(asked.single.url.path, '/v1/me/reports/lead-funnel');
      expect(find.text('Last 30 days'), findsOneWidget);
    });

    testWidgets('nothing to chart says so in words', (tester) async {
      final test = served(
        dashboard: {
          ...dashboardJson(organisation: false),
          'capabilities': {'receives_requests': false},
        },
      );
      await pumpInApp(tester, test, PortalDashboardScreen(today: today));
      await settle(tester);
      expect(find.text('No figures yet'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('portal-tab-performance')),
      );
      await tester.tap(find.byKey(const Key('portal-tab-performance')));
      await settle(tester);
      expect(find.text('Nothing to chart yet'), findsOneWidget);
    });

    testWidgets('the menu lists the pages under their headings', (
      tester,
    ) async {
      final test = served();
      await test.auth.signIn('tendai@example.test', 'pw');
      await pumpInApp(tester, test, PortalDashboardScreen(today: today));
      await settle(tester);
      await tester.tap(find.byKey(const Key('portal-menu')));
      await settle(tester);
      final drawer = find.byKey(const Key('portal-drawer'));
      for (final heading in ['LEADS', 'LISTINGS', 'DOCUMENTS', 'BUSINESS']) {
        expect(
          find.descendant(of: drawer, matching: find.text(heading)),
          findsOneWidget,
        );
      }
      expect(find.byKey(const Key('portal-nav-dashboard')), findsOneWidget);
      expect(find.byKey(const Key('portal-nav-inbox')), findsOneWidget);
      expect(find.byKey(const Key('portal-nav-team-org-1')), findsOneWidget);
      expect(find.byKey(const Key('portal-nav-public')), findsOneWidget);
    });

    testWidgets('holds on a small phone at 200% text', (tester) async {
      final test = served();
      await pumpInApp(
        tester,
        test,
        PortalDashboardScreen(today: today),
        textScale: 2,
        size: const Size(320, 6000),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      for (final tab in PortalTab.values) {
        final finder = find.byKey(Key('portal-tab-${tab.name}'));
        await tester.ensureVisible(finder);
        expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
        await tester.tap(finder);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: tab.name);
      }
    });
  });

  group('codes and passwords', () {
    testWidgets('a code is typed into boxes; only digits are kept', (
      tester,
    ) async {
      final code = TextEditingController();
      await pumpInApp(
        tester,
        TestServices(),
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CodeBoxes(key: const Key('code'), controller: code),
          ),
        ),
      );
      await tester.enterText(find.byKey(const Key('code')), '12-34 5678');
      await tester.pump();
      expect(code.text, '123456');
      expect(
        find.descendant(
          of: find.byKey(const Key('code-box-5')),
          matching: find.text('6'),
        ),
        findsOneWidget,
      );
      // A 4-digit demo code leaves two boxes empty.
      await tester.enterText(find.byKey(const Key('code')), '1234');
      await tester.pump();
      expect(code.text, '1234');
      expect(
        find.descendant(
          of: find.byKey(const Key('code-box-4')),
          matching: find.text(''),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the boxes hold at 200% text on a small phone', (tester) async {
      await pumpInApp(
        tester,
        TestServices(),
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CodeBoxes(controller: TextEditingController(text: '123456')),
          ),
        ),
        textScale: 2,
        size: const Size(320, 800),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const Key('code-box-0'))).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('every password field has a show and hide eye', (tester) async {
      await pumpInApp(
        tester,
        TestServices(),
        const Scaffold(
          body: PasswordFormField(
            key: Key('pw'),
            decoration: InputDecoration(labelText: 'Password'),
          ),
        ),
      );
      bool hidden() =>
          tester.widget<EditableText>(find.byType(EditableText)).obscureText;
      expect(hidden(), isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(hidden(), isFalse);
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();
      expect(hidden(), isTrue);
    });
  });
}
