import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/features/admin/accounts/signing_oversight_screens.dart';
import 'package:rightproperty365/features/admin/accounts/users_data.dart';
import 'package:rightproperty365/features/admin/accounts/users_screens.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_format.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';

import 'admin_pages_support.dart';
import 'work_test.dart' show bodyOf, failure, settle;

const userId = '11111111-2222-3333-4444-555555555555';
const otherAdminId = '99999999-2222-3333-4444-555555555555';
const subId = 'aaaaaaaa-2222-3333-4444-555555555555';

Map<String, dynamic> summaryJson({
  String id = userId,
  String status = 'ACTIVE',
  bool verified = false,
}) => {
  'id': id,
  'name': 'Tariro Moyo',
  'email': 'tariro@example.test',
  'status': status,
  'email_verified': verified,
  'created_at': '2030-01-05T10:00:00Z',
  'last_sign_in_at': null,
  'account_roles': ['LANDLORD'],
  'platform_roles': ['SUPPORT'],
  'market_codes': ['ZW'],
};

Map<String, dynamic> detailJson({
  String id = userId,
  String status = 'ACTIVE',
  List<Map<String, dynamic>> platformRoles = const [],
}) => {
  'user': {
    'id': id,
    'name': 'Tariro Moyo',
    'email': 'tariro@example.test',
    'status': status,
    'email_verified': true,
    'created_at': '2030-01-05T10:00:00Z',
    'last_sign_in_at': '2030-02-01T09:00:00Z',
    'suspended_at': status == 'SUSPENDED' ? '2030-02-02T09:00:00Z' : null,
    'suspension_reason': status == 'SUSPENDED' ? 'Fake listings' : null,
    'deleted_at': null,
    'platform_roles': platformRoles,
    'account_roles': [
      {'role': 'LANDLORD', 'status': 'ACTIVE', 'onboarding_status': 'APPROVED'},
      {'role': 'AGENT', 'status': 'PENDING', 'onboarding_status': 'SUBMITTED'},
    ],
    'memberships': [
      {
        'organisation_id': 'org-1',
        'organisation_name': 'Sample Estates',
        'organisation_kind': 'AGENCY',
        'market_code': 'ZW',
        'role': 'OWNER',
        'role_label': 'Agency Principal',
        'status': 'ACTIVE',
      },
    ],
    'listing_counts': {'PUBLISHED': 3, 'DRAFT': 0, 'ARCHIVED': 1},
    'listings_total': 4,
  },
  'subscriptions': [
    {
      'id': subId,
      'invoice_number': 'RPS-2030-000001',
      'plan_name': 'Business',
      'period': 'YEARLY',
      'status': 'ACTIVE',
      'subscriber_kind': 'ORGANISATION',
      'subscriber_name': 'Sample Estates',
      'amount': '300.00',
      'currency_code': 'USD',
      'starts_at': '2030-01-01T00:00:00Z',
      'ends_at': '2031-01-01T00:00:00Z',
      'organisation_id': 'org-1',
      'organisation_name': 'Sample Estates',
    },
  ],
  'audit': [
    {
      'id': 'ev-1',
      'actor_user_id': 'admin-1',
      'actor_name': 'Nyasha Admin',
      'action': 'SUBSCRIPTION_APPROVED',
      'target_type': 'SUBSCRIPTION',
      'target_id': subId,
      'target_label': 'RPS-2030-000001',
      'reason': 'Paid by transfer',
      'before': {'status': 'PENDING_PAYMENT', 'extra': null},
      'after': {
        'status': 'ACTIVE',
        'payment': {'reference': 'B1'},
        'tags': [1],
      },
      'at': '2030-01-01T08:00:00Z',
    },
    {
      'id': 'ev-2',
      'actor_name': '',
      'action': 'SOMETHING_NEW',
      'target_type': 'REFERENCE_ITEM',
      'target_id': 'account_roles/AGENT',
      'target_label': '',
      'reason': '',
      'at': '2030-01-02T08:00:00Z',
    },
  ],
};

final reference = {
  'sets': {
    'account_roles': [
      {'code': 'LANDLORD', 'label': 'Landlord'},
      {'code': 'AGENT', 'label': 'Independent Agent'},
    ],
    'organisation_kinds': [
      {'code': 'AGENCY', 'label': 'Estate Agency'},
    ],
  },
};

final countries = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
    {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
  ],
};

void main() {
  setUp(forgetAdminCountries);

  group('account data', () {
    test('reads a summary, a detail and what a deletion did', () {
      final s = AdminUserSummary.fromJson(summaryJson());
      expect(s.platformRoles, ['SUPPORT']);
      expect(s.emailVerified, isFalse);
      final d = AdminUserDetail.fromJson(detailJson());
      expect(d.user.isDirectOwner, isTrue);
      expect(d.user.listingCounts['PUBLISHED'], 3);
      expect(d.subscriptions.single.summary, contains('USD 300.00'));
      expect(d.audit.first.actionLabel, contains('Payment recorded'));
      expect(d.audit.last.actionLabel, 'Something new');
      expect(d.audit.last.targetBadge, 'Reference row');
      final empty = AdminUserDetail.fromJson(const {});
      expect(empty.user.name, '');
      final deleted = AccountDeleted.fromJson({
        'sessions_revoked': 1,
        'organisations_left': 2,
      });
      expect(
        deleted.summary,
        '1 session ended · 2 organisations left · 0 listings withdrawn · '
        '0 listings unassigned · 0 subscriptions cancelled',
      );
      final labels = AccountLabels.fromJson(reference);
      expect(labels.role('SUPER_ADMIN'), 'Super Administrator');
      expect(labels.role('AGENT'), 'Independent Agent');
      expect(labels.role('LAW_FIRM'), 'Law firm');
      expect(labels.kind('AGENCY'), 'Estate Agency');
    });

    test('status words and tones', () {
      expect(accountStatus('SUSPENDED'), ('Suspended', Tone.warning));
      expect(accountStatus('ODD').$1, 'Odd');
      expect(onboardingStatus('CHANGES_REQUESTED').$2, Tone.warning);
      expect(onboardingStatus('X').$2, Tone.neutral);
      expect(
        subscriptionStatus(
          'ACTIVE',
          startsAt: '2031-01-01T00:00:00Z',
          now: DateTime.utc(2030),
        ),
        ('Paid, starts later', Tone.info),
      );
      for (final s in [
        'PENDING_PAYMENT',
        'ACTIVE',
        'EXPIRED',
        'REJECTED',
        'CANCELLED',
        'WHAT',
      ]) {
        expect(subscriptionStatus(s).$1, isNotEmpty);
      }
      expect(UserMfaStatus.fromJson(const {}).enrolled, isFalse);
    });
  });

  group('kit formatting', () {
    test('money, days, decimals, queries and words', () {
      expect(moneyText('1030', 'USD'), 'USD 1,030.00');
      expect(moneyText('1234567.5', 'ZAR'), 'ZAR 1,234,567.50');
      expect(moneyText('12000', 'ZAR', decimals: 0), 'ZAR 12,000');
      expect(moneyText('n/a', 'USD'), 'USD n/a');
      expect(toMinor('30.5'), BigInt.from(3050));
      expect(toMinor('30.555'), isNull);
      expect(toMinor('-1'), BigInt.from(-100));
      expect(fromMinor(BigInt.from(3050)), '30.50');
      expect(fromMinor(BigInt.from(-5)), '-0.05');
      expect(fromMinor(BigInt.from(7), 0), '7');
      expect(formatDay('2030-11-16'), '16 Nov 2030');
      expect(formatDay(null), '');
      expect(formatDay('soon'), 'soon');
      expect(formatUtcDay('2030-01-15T23:00:00Z'), '15 Jan 2030');
      expect(formatUtcDay('x'), 'x');
      expect(formatWhen('x'), 'x');
      expect(isoDay(DateTime.utc(2030, 3, 4)), '2030-03-04');
      expect(withQuery('/a', {'q': 'a b', 'x': null, 'y': ''}), '/a?q=a+b');
      expect(withQuery('/a', {}), '/a');
      expect(plural(1, 'account'), '1 account');
      expect(plural(2, 'person', 'people'), '2 people');
      expect(sentenceFromCode('OUT_FOR_SIGNING'), 'Out for signing');
      expect(sentenceFromCode(''), 'Unknown');
      expect(
        fieldText('Amount', 'must be a number'),
        'Amount must be a number.',
      );
      expect(fieldText('Amount', 'Too big.'), 'Too big.');
      expect(joinAnd(['A', 'B', 'C']), 'A, B and C');
      expect(joinAnd(['A']), 'A');
      expect(joinAnd([]), '');
      expect(
        newIdempotencyKey(),
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab]')),
      );
      final page = Paged.fromJson({
        'items': [1, 2],
        'total': 41,
        'page_size': 20,
      }, (m) => m);
      expect(page.items, isEmpty);
      expect(page.totalPages, 3);
      expect(const Paged<int>([], total: 0).totalPages, 1);
    });
  });

  group('the accounts list', () {
    testWidgets('rows, filters as query, paging and opening an account', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/reference': (_) => reference,
        'GET /v1/admin/users': (r) => {
          'items': [summaryJson()],
          'page': int.parse(r.url.queryParameters['page']!),
          'page_size': 20,
          'total': 25,
        },
        'GET /v1/admin/users/$userId': (_) => detailJson(),
      });
      await pumpAdmin(tester, test, const AdminUsersScreen());
      expect(find.text('Tariro Moyo'), findsOneWidget);
      expect(find.text('Email not confirmed'), findsOneWidget);
      expect(find.text('Support'), findsOneWidget);
      expect(find.text('Landlord'), findsWidgets);
      expect(find.textContaining('Zimbabwe · Joined'), findsOneWidget);
      expect(find.textContaining('Never signed in'), findsOneWidget);
      expect(find.text('25 accounts · page 1 of 2'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(
        sent(test, 'GET', '/v1/admin/users').last.url.queryParameters['page'],
        '2',
      );

      await tester.enterText(find.byKey(const Key('admin-search')), 'tariro');
      await tapShown(tester, find.byKey(const Key('admin-search-go')));
      var q = sent(test, 'GET', '/v1/admin/users').last.url.queryParameters;
      expect(q['q'], 'tariro');
      expect(q['page'], '1');
      expect(q['page_size'], '20');

      await tapShown(tester, find.byKey(const Key('user-status')));
      await tester.tap(find.text('Suspended').last);
      await settle(tester);
      q = sent(test, 'GET', '/v1/admin/users').last.url.queryParameters;
      expect(q['status'], 'SUSPENDED');

      await tapShown(tester, find.byKey(const Key('user-market')));
      await tester.tap(find.text('Botswana').last);
      await settle(tester);
      expect(
        sent(test, 'GET', '/v1/admin/users').last.url.queryParameters['market'],
        'BW',
      );

      await tapShown(tester, find.byKey(const Key('user-role')));
      await tester.tap(find.text('Moderator').last);
      await settle(tester);
      expect(
        sent(test, 'GET', '/v1/admin/users').last.url.queryParameters['role'],
        'MODERATOR',
      );

      await tapShown(tester, find.byKey(const Key('user-$userId')));
      expect(find.text('Details'), findsOneWidget);
      await goBack(tester);
      expect(find.byKey(const Key('user-$userId')), findsOneWidget);
    });

    testWidgets('empty with filters offers to clear them; errors retry', (
      tester,
    ) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/users': (r) {
          if (fail) return failure(500, 'BOOM');
          return {'items': <Object>[], 'page': 1, 'page_size': 20, 'total': 0};
        },
      });
      await pumpAdmin(tester, test, const AdminUsersScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('No accounts yet'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('admin-search')), 'nobody');
      await tapShown(tester, find.byKey(const Key('admin-search-go')));
      expect(find.text('No accounts match those filters'), findsOneWidget);
      await tapShown(tester, find.text('Clear filters'));
      expect(find.text('No accounts yet'), findsOneWidget);
      expect(
        sent(test, 'GET', '/v1/admin/users').last.url.queryParameters['q'],
        isNull,
      );
    });

    testWidgets('a role that may not read accounts is turned away', (
      tester,
    ) async {
      final test = await adminSignedIn({}, roles: const ['MODERATOR']);
      await pumpAdmin(tester, test, const AdminUsersScreen());
      expect(
        find.text('You do not have access to the accounts'),
        findsOneWidget,
      );
      expect(
        find.text(
          'It is for Super Administrators, Platform Administrators and '
          'Support.',
        ),
        findsOneWidget,
      );
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      expect(
        find.text('You do not have access to the accounts'),
        findsOneWidget,
      );
      expect(
        test.workRequests.where((r) => r.url.path.contains('users')),
        isEmpty,
      );
    });

    testWidgets('works at 200% text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/users': (_) => {
          'items': [summaryJson(verified: true)],
          'total': 1,
        },
        'GET /v1/admin/users/$userId': (_) => detailJson(),
      });
      await pumpAdmin(tester, test, const AdminUsersScreen(), textScale: 2);
      expect(tester.takeException(), isNull);
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('an account', () {
    testWidgets('shows every section with links and labels', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/reference': (_) => reference,
        'GET /v1/admin/users/$userId': (_) => detailJson(),
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      for (final t in [
        'Details',
        'Actions',
        'Roles',
        'Listings',
        'Organisations',
        'Listing packages',
        'Subscriptions',
        'Recent administrator actions',
      ]) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(find.text('Email confirmed'), findsOneWidget);
      expect(find.text('Application: Approved'), findsOneWidget);
      expect(find.text('Application: Under Review'), findsOneWidget);
      expect(find.text('Estate Agency · ZW'), findsOneWidget);
      expect(find.text('Agency Principal'), findsOneWidget);
      expect(find.text('Published'), findsOneWidget);
      expect(find.text('Draft'), findsNothing);
      expect(find.byKey(const Key('package-user')), findsOneWidget);
      expect(find.byKey(const Key('package-org-org-1')), findsOneWidget);
      expect(find.text('Something new'), findsOneWidget);
      expect(find.textContaining('by the system'), findsOneWidget);
      // No two-step card: the account has no administrator role.
      expect(find.byKey(const Key('user-mfa')), findsNothing);

      await tapShown(tester, find.byKey(const Key('audit-changes-ev-1')));
      expect(find.text('Status: PENDING_PAYMENT'), findsOneWidget);
      expect(find.text('Extra: –'), findsOneWidget);
      expect(find.text('Payment: {"reference":"B1"}'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('user-subscription-$subId')));
      expect(find.byType(AdminUserScreen), findsNothing);
      await goBack(tester);
      await tapShown(tester, find.byKey(const Key('package-user')));
      await goBack(tester);
      await tapShown(tester, find.byKey(const Key('package-org-org-1')));
      await goBack(tester);
      await tapShown(tester, find.byKey(const Key('user-audit-log')));
      await goBack(tester);
      await tapShown(tester, find.byKey(const Key('audit-target-ev-1')));
      await goBack(tester);
    });

    testWidgets('suspends with a reason, and checks the reason first', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/admin/users/$userId': (_) => detailJson(),
        'POST /v1/admin/users/$userId/suspend': (_) =>
            detailJson(status: 'SUSPENDED'),
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      await tapShown(tester, find.byKey(const Key('user-suspend')));
      expect(find.text('Suspend this account?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Write the reason for the suspension.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'ab');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Use at least 3 characters.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Fake listings',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/users/$userId/suspend').single),
        {'reason': 'Fake listings'},
      );
      expect(find.textContaining('The account is suspended.'), findsOneWidget);
      expect(find.text('Reason for suspension'), findsOneWidget);
      expect(find.byKey(const Key('user-reactivate')), findsOneWidget);
    });

    testWidgets('reactivates with an optional note', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/users/$userId': (_) => detailJson(status: 'SUSPENDED'),
        'POST /v1/admin/users/$userId/reactivate': (_) => detailJson(),
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      await tapShown(tester, find.byKey(const Key('user-reactivate')));
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/users/$userId/reactivate').single),
        isEmpty,
      );
      expect(find.textContaining('active again'), findsOneWidget);
    });

    testWidgets('deletes after the email is typed, and reports the counts', (
      tester,
    ) async {
      var deleted = false;
      final test = await adminSignedIn({
        'GET /v1/admin/users/$userId': (_) =>
            detailJson(status: deleted ? 'DELETED' : 'ACTIVE'),
        'POST /v1/admin/users/$userId/delete': (_) {
          deleted = true;
          return {
            'status': 'DELETED',
            'sessions_revoked': 2,
            'organisations_left': 1,
            'listings_withdrawn': 3,
            'listings_unassigned': 0,
            'subscriptions_cancelled': 1,
          };
        },
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      await tapShown(tester, find.byKey(const Key('user-delete')));
      expect(find.text('Delete this account?'), findsOneWidget);
      expect(find.textContaining('every session ends;'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Asked');
      await tester.enterText(
        find.byKey(const Key('dialog-confirm-text')),
        'wrong@example.test',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        find.text("Type the account's email address exactly as shown."),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('dialog-confirm-text')),
        ' TARIRO@example.test ',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        find.text('The account was deleted and anonymised.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('2 sessions ended · 1 organisation left'),
        findsOneWidget,
      );
      // A deleted account has no actions.
      expect(find.text('Actions'), findsNothing);
    });

    testWidgets('a sole owner cannot be deleted; conflicts reload', (
      tester,
    ) async {
      var conflict = false;
      final test = await adminSignedIn({
        'GET /v1/admin/users/$userId': (_) => detailJson(),
        'POST /v1/admin/users/$userId/delete': (_) =>
            failure(409, 'SOLE_OWNER'),
        'POST /v1/admin/users/$userId/suspend': (_) => conflict
            ? failure(409, 'USER_STATE_CONFLICT')
            : failure(403, 'ADMIN_ACCOUNT_PROTECTED'),
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      await tapShown(tester, find.byKey(const Key('user-delete')));
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Asked');
      await tester.enterText(
        find.byKey(const Key('dialog-confirm-text')),
        'tariro@example.test',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('This account cannot be deleted yet'), findsOneWidget);
      expect(find.textContaining('Nothing was changed.'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('user-suspend')));
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Spam');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        find.text(
          "Only a Super Administrator can act on an administrator's account.",
        ),
        findsOneWidget,
      );
      conflict = true;
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.byKey(const Key('dialog-confirm')), findsNothing);
      expect(find.textContaining('The account has changed'), findsOneWidget);
      expect(sent(test, 'GET', '/v1/admin/users/$userId'), hasLength(2));
    });

    testWidgets('a field problem shows under the reason', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/users/$userId': (_) => detailJson(),
        'POST /v1/admin/users/$userId/suspend': (_) => failure(
          400,
          'VALIDATION_FAILED',
          fields: {'reason': 'is too long'},
        ),
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      await tapShown(tester, find.byKey(const Key('user-suspend')));
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Spam');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Reason is too long.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dialog-cancel')));
      await settle(tester);
      expect(find.text('Suspend this account?'), findsNothing);
    });

    testWidgets('your own account and protected accounts have no buttons', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/users/$otherAdminId': (_) => detailJson(
            id: otherAdminId,
            platformRoles: [
              {'role': 'SUPPORT', 'market_code': null},
            ],
          ),
        },
        roles: const ['PLATFORM_ADMIN'],
      );
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: otherAdminId),
      );
      expect(
        find.textContaining('Only a Super Administrator can suspend'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('user-delete')), findsNothing);
      expect(find.text('All markets'), findsOneWidget);
      // Not a super administrator: no two-step card.
      expect(find.byKey(const Key('user-mfa')), findsNothing);
    });

    testWidgets('resets another administrator\'s two-step sign-in', (
      tester,
    ) async {
      var resetDone = false;
      final test = await adminSignedIn({
        'GET /v1/admin/users/$otherAdminId': (_) => detailJson(
          id: otherAdminId,
          platformRoles: [
            {'role': 'MARKET_ADMIN', 'market_code': 'ZW'},
          ],
        ),
        'GET /v1/admin/users/$otherAdminId/mfa': (_) => {
          'enrolled': !resetDone,
          'method': 'totp',
          'created_at': '2030-01-01T00:00:00Z',
          'recovery_codes_remaining': 8,
        },
        'POST /v1/admin/users/$otherAdminId/mfa/reset': (_) {
          resetDone = true;
          return {'enrolled': false, 'recovery_codes_remaining': 0};
        },
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: otherAdminId),
      );
      expect(find.text('Authenticator app set up'), findsOneWidget);
      expect(find.textContaining('8 recovery codes left'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('user-mfa-reset')));
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Called them back',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/users/$otherAdminId/mfa/reset').single,
        ),
        {'reason': 'Called them back'},
      );
      expect(
        find.textContaining('Two-step sign-in was reset.', skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('Not set up'), findsOneWidget);
      expect(find.text('There is nothing to reset.'), findsOneWidget);
    });

    testWidgets('a reset with nothing to reset says so', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/users/$otherAdminId': (_) => detailJson(
          id: otherAdminId,
          platformRoles: [
            {'role': 'SUPPORT', 'market_code': null},
          ],
        ),
        'GET /v1/admin/users/$otherAdminId/mfa': (_) => {'enrolled': true},
        'POST /v1/admin/users/$otherAdminId/mfa/reset': (_) =>
            failure(409, 'MFA_NOT_ENROLLED'),
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: otherAdminId),
      );
      await tapShown(tester, find.byKey(const Key('user-mfa-reset')));
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Asked');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        find.textContaining('There was nothing to reset', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('a bad id is not found at once; errors retry', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/users/$userId': (_) =>
            fail ? failure(500, 'BOOM') : detailJson(),
        'GET /v1/admin/users/$otherAdminId': (_) =>
            failure(404, 'USER_NOT_FOUND'),
      });
      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: 'nope'),
      );
      expect(find.text('We could not find that account'), findsOneWidget);
      expect(
        test.workRequests.where((r) => r.url.path.contains('nope')),
        isEmpty,
      );

      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: otherAdminId),
      );
      expect(find.text('We could not find that account'), findsOneWidget);

      await pumpAdmin(
        tester,
        test,
        AdminUserScreen(key: UniqueKey(), userId: userId),
      );
      expect(find.text('API says BOOM'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Details'), findsOneWidget);
    });
  });

  group('signing oversight', () {
    Map<String, dynamic> lease() => {
      'id': 'l-1',
      'reference': 'RPL-2030-000001',
      'status': 'SENT_FOR_SIGNING',
      'template': {
        'id': 't',
        'name': 'Residential',
        'version': 3,
        'market_code': 'ZA',
      },
      'organisation': {'id': 'o', 'name': 'Sample Estates'},
      'created_by': {'user_id': 'u', 'name': 'Rudo Agent'},
      'property_address': '12 Main Road, Cape Town',
      'landlords': [
        {'role': 'LANDLORD', 'name': 'Ann Owner'},
      ],
      'tenants': [
        {'role': 'TENANT', 'name': 'Ben Tenant'},
        {'role': 'TENANT', 'name': 'Cat Tenant'},
      ],
      'rent_amount': '12000.00',
      'rent_currency': 'ZAR',
      'updated_at': '2030-02-01T10:00:00Z',
    };

    Map<String, dynamic> agreement() => {
      'id': 'a-1',
      'reference': 'RPA-2030-000001',
      'name': 'Sale agreement',
      'status': 'OUT_FOR_SIGNATURE',
      'source': 'LEASE',
      'sender': {'user_id': 'u', 'name': 'Rudo Agent', 'email': 'r@x.test'},
      'organisation': null,
      'recipients': [
        {'order': 2, 'role': 'CC', 'name': 'Lawyer', 'status': 'CC'},
        {'order': 1, 'role': 'SIGNER', 'name': 'Buyer', 'status': 'ACTIVE'},
      ],
      'updated_at': '2030-02-01T10:00:00Z',
    };

    testWidgets('leases: rows, status chips and paging', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/leases': (r) => {
            'items': [lease()],
            'page': int.parse(r.url.queryParameters['page']!),
            'page_size': 20,
            'total': 21,
            'total_pages': 2,
          },
        },
        roles: const ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminLeasesScreen());
      expect(find.text('12 Main Road, Cape Town'), findsOneWidget);
      expect(find.text('Out for signing'), findsWidgets);
      expect(
        find.text(
          'RPL-2030-000001 · Residential v3 · by Rudo Agent, Sample Estates '
          '· ZAR 12,000',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Landlords: Ann Owner · Tenants: Ben Tenant, Cat Tenant',
        ),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('lease-status-SIGNED')));
      final q = sent(test, 'GET', '/v1/admin/leases').last.url.queryParameters;
      expect(q['status'], 'SIGNED');
      expect(q['page'], '1');
      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(
        sent(test, 'GET', '/v1/admin/leases').last.url.queryParameters['page'],
        '2',
      );
      await tapShown(tester, find.byKey(const Key('lease-status-all')));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/leases',
        ).last.url.queryParameters['status'],
        isNull,
      );
    });

    testWidgets('agreements: recipients in order with their status', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/agreements': (r) =>
              r.url.queryParameters['status'] == 'EXPIRED'
              ? {'items': <Object>[], 'total': 0}
              : {
                  'items': [agreement()],
                  'total': 1,
                },
        },
        roles: const ['SUPER_ADMIN'],
      );
      await pumpAdmin(
        tester,
        test,
        const AdminAgreementsScreen(),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await pumpAdmin(tester, test, const AdminAgreementsScreen());
      expect(find.text('Sale agreement'), findsOneWidget);
      expect(find.text('Lease'), findsOneWidget);
      expect(find.text('Buyer · Signer · Needs to act'), findsOneWidget);
      expect(find.text('Lawyer · Copy · Gets a copy'), findsOneWidget);
      final buyer = tester.getTopLeft(
        find.text('Buyer · Signer · Needs to act'),
      );
      final lawyer = tester.getTopLeft(
        find.text('Lawyer · Copy · Gets a copy'),
      );
      expect(buyer.dx < lawyer.dx || buyer.dy < lawyer.dy, isTrue);
      await tapShown(tester, find.byKey(const Key('agreement-status-EXPIRED')));
      expect(find.text('No agreements here'), findsOneWidget);
    });

    testWidgets('only Super Administrators and Support see them', (
      tester,
    ) async {
      final test = await adminSignedIn({}, roles: const ['FINANCE_ADMIN']);
      await pumpAdmin(tester, test, const AdminLeasesScreen());
      expect(find.text('You do not have access to the leases'), findsOneWidget);
      await pumpAdmin(tester, test, const AdminAgreementsScreen());
      expect(
        find.text('You do not have access to the agreements'),
        findsOneWidget,
      );
      expect(
        find.text('It is for Super Administrators and Support.'),
        findsOneWidget,
      );
    });

    test('status words', () {
      for (final s in [
        'DRAFT',
        'SENT_FOR_SIGNING',
        'SIGNED',
        'DECLINED',
        'CANCELLED',
        'EXPIRED',
        'NEW_ONE',
      ]) {
        expect(leaseStatus(s).$1, isNotEmpty);
      }
      for (final s in [
        'DRAFT',
        'OUT_FOR_SIGNATURE',
        'COMPLETED',
        'DECLINED',
        'CANCELLED',
        'EXPIRED',
        'NEW_ONE',
      ]) {
        expect(agreementStatus(s).$1, isNotEmpty);
      }
      for (final s in [
        'WAITING',
        'ACTIVE',
        'SIGNED',
        'APPROVED',
        'DECLINED',
        'CC',
        'NEW_ONE',
      ]) {
        expect(recipientStatus(s).$1, isNotEmpty);
      }
      expect(OversightLease.fromJson(const {}).rent, '0');
    });
  });
}
