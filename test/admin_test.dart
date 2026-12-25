import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/admin/accounts/users_screens.dart';
import 'package:rightproperty365/features/admin/insights/audit_screen.dart';
import 'package:rightproperty365/features/admin/admin_auth.dart';
import 'package:rightproperty365/features/admin/admin_data.dart';
import 'package:rightproperty365/features/admin/admin_nav.dart';
import 'package:rightproperty365/features/admin/admin_portal_screen.dart';
import 'package:rightproperty365/features/admin/admin_security_screen.dart';
import 'package:rightproperty365/features/admin/admin_sign_in_screen.dart';
import 'package:rightproperty365/features/auth/auth_controller.dart';
import 'package:rightproperty365/features/auth/data/auth_models.dart';
import 'package:rightproperty365/features/auth/data/token_store.dart';
import 'package:rightproperty365/features/auth/presentation/auth_screens.dart';

import 'analytics_test.dart' show reportJson;
import 'support.dart';
import 'work_test.dart' show bodyOf, failure, serve, settle;

Map<String, dynamic> adminUser({List<String> roles = const ['SUPER_ADMIN']}) =>
    {
      'id': 'admin-1',
      'name': 'Nyasha Admin',
      'email': 'nyasha@example.test',
      'email_verified': true,
      'roles': <Object>[],
      'platform_roles': [
        for (final r in roles) {'role': r, 'market_code': null},
      ],
      'memberships': <Object>[],
    };

Map<String, dynamic> challengeJson() => {
  'status': 'CODE_REQUIRED',
  'challenge_id': 'ch-1',
  'sent_to': 'n•••@example.test',
  'expires_at': '2030-03-01T08:10:00Z',
  'code_length': 6,
};

Map<String, dynamic> sessionJson({bool enrolment = false, bool token = true}) =>
    {
      'user': adminUser(),
      'session': {
        'scope': 'admin',
        'expires_at': '2030-03-01T20:00:00Z',
        'mfa_enrolment_required': ?(enrolment ? true : null),
      },
      'access_token': ?(token ? 'admin-token' : null),
    };

Map<String, dynamic> overviewJson() => {
  'roles': [
    {'role': 'SUPER_ADMIN', 'market_code': null},
  ],
  'sections': ['accounts', 'verifications', 'listings', 'requests'],
  'accounts': {
    'total': 1200,
    'administrators': 4,
    'unverified': 30,
    'last_7_days': 25,
    'last_30_days': 90,
    'by_status': <Object>[],
    'by_role': [
      {
        'role': 'AGENT',
        'label': 'Independent Agent',
        'status': 'ACTIVE',
        'count': 300,
      },
      {
        'role': 'CONSUMER',
        'label': 'Property Seeker',
        'status': 'ACTIVE',
        'count': 800,
      },
      {
        'role': 'AGENT',
        'label': 'Independent Agent',
        'status': 'PENDING_VERIFICATION',
        'count': 12,
      },
    ],
    'recent': <Object>[],
  },
  'verifications': {
    'waiting': 6,
    'by_status': [
      {'status': 'SUBMITTED', 'label': 'Submitted', 'count': 6},
      {'status': 'APPROVED', 'label': 'Approved', 'count': 40},
    ],
  },
  'listings': {
    'market_codes': null,
    'total': 500,
    'by_status': [
      {'status': 'PUBLISHED', 'label': 'Live', 'count': 420},
      {'status': 'PENDING_REVIEW', 'label': 'To review', 'count': 9},
      {'status': 'DRAFT', 'label': 'Draft', 'count': 71},
    ],
  },
  'requests': {
    'market_codes': null,
    'total': 900,
    'last_7_days': 40,
    'last_30_days': 160,
    'by_stage': [
      {'stage': 'NEW_ENQUIRY', 'label': 'New', 'count': 30},
      {'stage': 'CONTACTED', 'label': 'Contacted', 'count': 20},
    ],
    'routing_exceptions': {'open': 2, 'resolved': 10},
  },
};

Map<String, dynamic> analyticsJson() => {
  ...reportJson(),
  'markets': [
    {
      'market_code': 'ZW',
      'totals': {'views': 250, 'enquiries': 10},
    },
    {
      'market_code': 'BW',
      'totals': {'views': 50, 'enquiries': 2},
    },
  ],
};

Map<String, dynamic> summaryJson() => {
  'from': '2030-02-01',
  'to': '2030-03-02',
  'market_codes': null,
  'new_users': {
    'total': 30,
    'rows': [
      {'group': 'CONSUMER', 'market_code': 'ZW', 'count': 20},
      {'group': 'AGENT', 'market_code': 'ZW', 'count': 6},
      {'group': 'CONSUMER', 'market_code': 'BW', 'count': 4},
    ],
  },
  'subscriptions': {
    'total': 3,
    'rows': [
      {'group': 'ACTIVE', 'market_code': 'ZW', 'count': 3},
    ],
  },
  'revenue': [
    {
      'currency_code': 'USD',
      'market_code': 'ZW',
      'total': '450.00',
      'payments': 9,
    },
    {
      'currency_code': 'BWP',
      'market_code': 'BW',
      'total': '1200.00',
      'payments': 1,
    },
  ],
};

/// An auth controller on the work client, so a bearer token and a 401
/// travel through one client as in the app.
AuthController adminAuth(TestServices test, {MemoryTokenStore? tokens}) =>
    AuthController(
      repository: FakeAuthRepository(),
      tokens: tokens ?? MemoryTokenStore(),
      api: test.workApi,
      admin: ApiAdminAuthRepository(test.workApi),
    );

void main() {
  group('signing in as an administrator', () {
    test(
      'asks for a bearer session, then the code, then the authenticator',
      () async {
        final test = TestServices();
        final sent = <String, Map<String, dynamic>>{};
        serve(test, {
          'POST /v1/admin/auth/login': (r) {
            sent['login'] = bodyOf(r);
            return challengeJson();
          },
          'POST /v1/admin/auth/login/verify': (r) => {
            'status': 'MFA_REQUIRED',
            'challenge_id': 'ch-1',
            'methods': ['totp', 'recovery_code'],
            'expires_at': '2030-03-01T08:10:00Z',
            'code_length': 6,
          },
          'POST /v1/admin/auth/login/mfa': (r) {
            sent['mfa'] = bodyOf(r);
            return sessionJson();
          },
        });
        final tokens = MemoryTokenStore();
        final auth = adminAuth(test, tokens: tokens);
        final challenge = await auth.adminSignIn('nyasha@example.test', 'pw');
        expect(sent['login']!['token_delivery'], 'bearer');
        final mfa = await auth.adminVerifyCode(challenge.id, '123456');
        expect(mfa!.methods, contains('recovery_code'));
        await auth.adminVerifyMfa(mfa.id, code: '654321');
        expect(sent['mfa'], {'challenge_id': 'ch-1', 'code': '654321'});
        expect(auth.isAdmin, isTrue);
        expect(auth.user!.platformRoles, ['SUPER_ADMIN']);
        expect(tokens.token, 'admin-token');
        expect(tokens.scope, 'admin');
      },
    );

    test('a server without app administrator sessions says so', () async {
      final test = TestServices();
      serve(test, {
        'POST /v1/admin/auth/login/verify': (_) => sessionJson(token: false),
      });
      final auth = adminAuth(test);
      await expectLater(
        auth.adminVerifyCode('ch-1', '123456'),
        throwsA(
          isA<ApiFailure>().having(
            (f) => f.message,
            'message',
            contains('Use the website'),
          ),
        ),
      );
      expect(auth.signedIn, isFalse);
    });

    test(
      'a saved administrator session is restored from /v1/admin/me',
      () async {
        final test = TestServices();
        serve(test, {
          'GET /v1/admin/me': (_) => {'user': adminUser()},
        });
        final auth = adminAuth(
          test,
          tokens: MemoryTokenStore('admin-token')..scope = 'admin',
        );
        await auth.restore();
        expect(auth.isAdmin, isTrue);
        expect(
          test.workRequests.single.headers['Authorization'],
          'Bearer admin-token',
        );
      },
    );

    test('a session the server ended signs out and says why', () async {
      final test = TestServices();
      serve(test, {
        'POST /v1/admin/auth/login/verify': (_) => sessionJson(),
        'GET /v1/admin/overview': (_) => failure(401, 'UNAUTHENTICATED'),
      });
      final tokens = MemoryTokenStore();
      final auth = adminAuth(test, tokens: tokens);
      await auth.adminVerifyCode('ch-1', '123456');
      await expectLater(
        AdminRepository(test.workApi).overview(),
        throwsA(isA<ApiFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(auth.signedIn, isFalse);
      expect(tokens.token, isNull);
      expect(auth.takeEndedReason(), contains('has ended'));
      expect(auth.takeEndedReason(), isNull);
    });

    testWidgets('the screen walks through the three steps', (tester) async {
      final test = TestServices();
      serve(test, {
        'POST /v1/admin/auth/login': (_) => challengeJson(),
        'POST /v1/admin/auth/login/verify': (_) => {
          'status': 'MFA_REQUIRED',
          'challenge_id': 'ch-1',
          'methods': ['totp', 'recovery_code'],
          'expires_at': '2030-03-01T08:10:00Z',
          'code_length': 6,
        },
        'POST /v1/admin/auth/login/mfa': (r) =>
            bodyOf(r)['recovery_code'] == 'ABCD-EFGH'
            ? sessionJson()
            : failure(400, 'VALIDATION_FAILED', fields: {'code': 'wrong'}),
      });
      await pumpInApp(tester, test, const AdminSignInScreen());
      await tester.enterText(
        find.byKey(const Key('admin-email')),
        'nyasha@example.test',
      );
      await tester.enterText(find.byKey(const Key('admin-password')), 'pw');
      await tester.tap(find.byKey(const Key('admin-submit')));
      await settle(tester);
      expect(find.text('Check your email'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('admin-code')), '123456');
      await settle(tester);
      expect(find.text('Confirm it is you'), findsOneWidget);
      expect(find.byKey(const Key('admin-totp')), findsOneWidget);
      await tester.tap(find.byKey(const Key('admin-use-recovery')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('admin-recovery')),
        'ABCD-EFGH',
      );
      await tester.tap(find.byKey(const Key('admin-submit')));
      await settle(tester);
      expect(test.auth.isAdmin, isTrue);
      await tester.pump(const Duration(seconds: 31));
    });

    testWidgets('a wrong password shows the administrator wording', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'POST /v1/admin/auth/login': (_) => failure(401, 'INVALID_CREDENTIALS'),
      });
      await pumpInApp(tester, test, const AdminSignInScreen());
      await tester.enterText(
        find.byKey(const Key('admin-email')),
        'nyasha@example.test',
      );
      await tester.enterText(find.byKey(const Key('admin-password')), 'x');
      await tester.tap(find.byKey(const Key('admin-submit')));
      await settle(tester);
      expect(
        find.textContaining('do not match an administrator account'),
        findsOneWidget,
      );
    });
  });

  group('setting up the authenticator', () {
    testWidgets('secret to type, link to open, recovery codes once', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'POST /v1/admin/auth/login/verify': (_) => sessionJson(enrolment: true),
        'GET /v1/admin/auth/mfa': (_) => {
          'enrolled': false,
          'method': null,
          'created_at': null,
          'recovery_codes_remaining': 0,
          'required': true,
          'pending_setup': false,
          'webauthn_available': false,
        },
        'POST /v1/admin/auth/mfa/totp/setup': (_) => {
          'secret_base32': 'JBSWY3DPEHPK3PXP',
          'otpauth_uri':
              'otpauth://totp/RightProperty365:nyasha?secret=JBSWY3DPEHPK3PXP',
          'issuer': 'RightProperty365',
          'account_name': 'nyasha@example.test',
          'algorithm': 'SHA1',
          'digits': 6,
          'period': 30,
          'expires_at': '2030-03-01T08:20:00Z',
        },
        'POST /v1/admin/auth/mfa/totp/confirm': (r) => {
          'recovery_codes': ['AAAA-1111', 'BBBB-2222'],
          'mfa': {'enrolled': true, 'required': true},
        },
      });
      await test.auth.adminVerifyCode('ch-1', '123456');
      expect(test.auth.enrolmentRequired, isTrue);
      await pumpInApp(tester, test, const AdminSecurityScreen());
      await settle(tester);
      expect(find.byKey(const Key('enrolment-required')), findsOneWidget);
      await tester.tap(find.byKey(const Key('totp-start')));
      await settle(tester);
      expect(find.text('JBSW Y3DP EHPK 3PXP'), findsOneWidget);
      await tester.tap(find.byKey(const Key('open-authenticator')));
      await tester.pump();
      expect(test.opened.single.scheme, 'otpauth');
      await tester.enterText(
        find.byKey(const Key('totp-confirm-code')),
        '123456',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('totp-confirm')));
      await settle(tester);
      expect(find.textContaining('AAAA-1111'), findsOneWidget);
    });
  });

  group('the administrator portal', () {
    test('reads the overview, analytics and report summary', () {
      final o = AdminOverview.fromJson(overviewJson());
      expect(o.waiting, 6 + 9 + 2);
      expect(o.listingsIn('PUBLISHED'), 420);
      // Only active roles are counted.
      expect(o.accounts!.byRole.map((r) => r.count), [300, 800]);
      final s = ReportSummary.fromJson(summaryJson());
      expect(ReportSummary.byGroup(s.newUsers).first, (
        group: 'CONSUMER',
        count: 24,
      ));
      expect(AdminAnalytics.fromJson(analyticsJson()).markets, hasLength(2));
      expect(countryName('BW'), 'Botswana');
      expect(titleFromCode('FINANCE_ADMIN'), 'Finance admin');
      expect(titleFromCode('NONE'), 'No role yet');
    });

    test('pages follow the roles', () {
      User admin(List<String> roles) => User.fromJson(adminUser(roles: roles));
      final finance = adminGroupsFor(admin(['FINANCE_ADMIN']));
      final ids = [
        for (final g in finance)
          for (final p in g.pages) p.id,
      ];
      expect(ids, containsAll(['payments', 'tax-rules', 'reports']));
      expect(ids, isNot(contains('audit')));
      expect(ids, isNot(contains('reviews')));
      final all = adminGroupsFor(admin(['SUPER_ADMIN']));
      expect(all.map((g) => g.label), [
        'Reviews',
        'Accounts',
        'Billing',
        'Setup',
        'Insights',
      ]);
      expect(adminGroupsFor(null), isEmpty);
    });

    TestServices served({List<String> roles = const ['SUPER_ADMIN']}) {
      final test = TestServices();
      serve(test, {
        'POST /v1/admin/auth/login/verify': (_) => {
          ...sessionJson(),
          'user': adminUser(roles: roles),
        },
        'GET /v1/admin/overview': (_) => overviewJson(),
        'GET /v1/admin/analytics/summary': (_) => analyticsJson(),
        'GET /v1/admin/reports/summary': (_) => summaryJson(),
      });
      return test;
    }

    testWidgets('welcome band, figures, charts and every tab', (tester) async {
      final test = served();
      await test.auth.adminVerifyCode('ch-1', '123456');
      await pumpInApp(
        tester,
        test,
        AdminPortalScreen(today: DateTime.utc(2030, 3, 2)),
      );
      await settle(tester);
      expect(find.text('Welcome, Nyasha'), findsOneWidget);
      expect(find.text('items waiting'), findsOneWidget);
      for (final key in [
        'admin-kpi-accounts',
        'admin-kpi-applications',
        'admin-kpi-live',
        'admin-kpi-review',
        'admin-kpi-requests',
        'admin-kpi-routing',
        'admin-kpi-views',
        'admin-kpi-enquiries',
        'admin-chart-views',
        'admin-chart-stages',
      ]) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      final summary = test.workRequests.singleWhere(
        (r) => r.url.path == '/v1/admin/reports/summary',
      );
      expect(summary.url.queryParameters, {
        'from': '2030-02-01',
        'to': '2030-03-02',
      });

      Future<void> open(String tab) async {
        await tester.ensureVisible(find.byKey(Key('admin-tab-$tab')));
        await tester.tap(find.byKey(Key('admin-tab-$tab')));
        await settle(tester);
      }

      await open('insights');
      for (final key in [
        'admin-chart-enquiries',
        'admin-chart-countries',
        'admin-chart-revenue',
        'admin-chart-new-accounts',
        'admin-chart-subscriptions',
        'admin-chart-listing-status',
        'admin-chart-application-status',
        'admin-chart-sources',
        'admin-chart-devices',
        'admin-chart-accounts-by-role',
      ]) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      // Country names, not codes; currencies never added together.
      expect(find.text('Botswana'), findsOneWidget);
      expect(find.text('USD 450.00'), findsOneWidget);
      expect(find.text('BWP 1200.00'), findsOneWidget);

      await open('queues');
      expect(find.byKey(const Key('admin-queue-applications')), findsOneWidget);
      expect(find.byKey(const Key('admin-queue-requests')), findsOneWidget);

      await open('tools');
      expect(find.byKey(const Key('admin-tool-audit')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('admin-tool-audit')));
      await tester.tap(find.byKey(const Key('admin-tool-audit')));
      await settle(tester);
      expect(find.byType(AdminAuditScreen), findsOneWidget);
      expect(test.opened, isEmpty);
    });

    testWidgets('reports a role may not read are not asked for', (
      tester,
    ) async {
      final test = served(roles: const ['MODERATOR']);
      await test.auth.adminVerifyCode('ch-1', '123456');
      await pumpInApp(tester, test, const AdminPortalScreen());
      await settle(tester);
      final paths = test.workRequests.map((r) => r.url.path);
      expect(paths, isNot(contains('/v1/admin/analytics/summary')));
      expect(paths, isNot(contains('/v1/admin/reports/summary')));
      expect(find.byKey(const Key('admin-kpi-views')), findsNothing);
    });

    testWidgets('the menu lists the pages by heading', (tester) async {
      final test = served();
      await test.auth.adminVerifyCode('ch-1', '123456');
      await pumpInApp(tester, test, const AdminPortalScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('admin-menu')));
      await settle(tester);
      for (final heading in ['REVIEWS', 'ACCOUNTS', 'BILLING', 'SETUP']) {
        expect(find.text(heading), findsOneWidget);
      }
      // Every page opens in the app but the three the app does not have
      // (organisations, deletion requests, unanswered requests): those
      // carry the website mark.
      expect(find.byIcon(Icons.open_in_new), findsNWidgets(3));
      final users = find.byKey(const Key('admin-nav-users'));
      await tester.ensureVisible(users);
      await tester.tap(users);
      await settle(tester);
      expect(find.byType(AdminUsersScreen), findsOneWidget);
      expect(test.opened, isEmpty);
    });

    testWidgets('holds on a small phone at 200% text', (tester) async {
      final test = served();
      await test.auth.adminVerifyCode('ch-1', '123456');
      await pumpInApp(
        tester,
        test,
        AdminPortalScreen(today: DateTime.utc(2030, 3, 2)),
        textScale: 2,
        size: const Size(320, 8000),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      for (final tab in AdminTab.values) {
        final finder = find.byKey(Key('admin-tab-${tab.name}'));
        await tester.ensureVisible(finder);
        expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
        await tester.tap(finder);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: tab.name);
      }
    });

    testWidgets('the Account tab and the sign-in screen lead to it', (
      tester,
    ) async {
      final test = served();
      await test.auth.adminVerifyCode('ch-1', '123456');
      await pumpInApp(tester, test, const AccountScreen());
      await settle(tester);
      expect(find.byKey(const Key('open-admin-portal')), findsOneWidget);
      expect(find.byKey(const Key('open-portal')), findsNothing);
      expect(Routes.admin, '/admin');
      expect(Routes.adminSecurity, '/admin/security');
    });
  });
}
