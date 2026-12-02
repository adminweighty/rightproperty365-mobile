import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/admin/billing/plans_data.dart';
import 'package:rightproperty365/features/admin/billing/plans_screens.dart';
import 'package:rightproperty365/features/admin/billing/subscriptions_screens.dart';
import 'package:rightproperty365/features/admin/billing/tax_rules_data.dart';
import 'package:rightproperty365/features/admin/billing/tax_rules_screens.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';

import 'admin_pages_support.dart';
import 'support.dart' show TestServices, pumpInApp;
import 'work_test.dart' show bodyOf, failure, settle;

final countries = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
    {'code': 'ZA', 'name': 'South Africa', 'currency_code': 'ZAR'},
    {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
    {'code': 'GB', 'name': 'United Kingdom', 'currency_code': 'GBP'},
  ],
};

final reference = {
  'sets': {
    'account_roles': [
      {'code': 'AGENT', 'label': 'Estate Agent'},
      {'code': 'LANDLORD', 'label': 'Landlord'},
    ],
  },
};

Map<String, dynamic> planJson({
  String id = 'p-1',
  String name = 'Agent Pro',
  String status = 'ACTIVE',
  String? packageCode = 'BUSINESS',
  List<Object> prices = const [
    {'currency_code': 'USD', 'period': 'YEARLY', 'amount': '100.00'},
    {'currency_code': 'USD', 'period': 'QUARTERLY', 'amount': '30.00'},
    {'currency_code': 'ZAR', 'period': 'QUARTERLY', 'amount': '1030.00'},
  ],
}) => {
  'id': id,
  'name': name,
  'description': 'For busy agents',
  'subscriber_kind': 'INDIVIDUAL',
  'eligible_roles': ['AGENT'],
  'features': [
    {'code': 'MAX_ACTIVE_LISTINGS', 'label': 'Active listings', 'limit': null},
    {'code': 'MAX_TEAM_MEMBERS', 'limit': 5},
  ],
  'benefits': ['Priority support'],
  'prices': prices,
  'status': status,
  'sort_order': 2,
  'package_code': packageCode,
  'created_at': '2026-01-01T08:00:00Z',
  'updated_at': '2026-02-01T08:00:00Z',
  'retired_at': status == 'RETIRED' ? '2026-03-01T08:00:00Z' : null,
};

Map<String, dynamic> plansJson({List<Object>? plans}) => {
  'plans':
      plans ??
      [
        planJson(),
        planJson(
          id: 'p-2',
          name: 'Old Org',
          status: 'RETIRED',
          packageCode: null,
          prices: const [],
        )..['subscriber_kind'] = 'ORGANISATION',
      ],
  'feature_codes': [
    'MAX_FEATURED_LISTINGS',
    'MAX_ACTIVE_LISTINGS',
    'MAX_TEAM_MEMBERS',
  ],
  'professional_roles': ['AGENT', 'LANDLORD'],
};

Map<String, dynamic> ruleJson({
  String id = 't-1',
  String status = 'ACTIVE',
  bool sample = true,
  String? to = '2027-03-01T00:00:00Z',
}) => {
  'id': id,
  'market_code': 'ZW',
  'tax_name': 'VAT',
  'rate': '15',
  'applies_to': 'SUBSCRIPTIONS',
  'inclusive': false,
  'effective_from': '2026-03-01T00:00:00Z',
  'effective_to': to,
  'registration_number_label': 'VAT number',
  'status': status,
  'is_sample': sample,
  'notes': 'From the 2026 budget',
  'created_at': '2026-01-01T08:00:00Z',
  'updated_at': '2026-02-01T08:00:00Z',
};

Finder byKeyPrefix(String prefix) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith(prefix),
);

/// Opens a select field and picks [option] in its sheet.
Future<void> pick(WidgetTester tester, Finder field, String option) async {
  await tapShown(tester, field);
  await tester.tap(
    find
        .descendant(of: find.byType(BottomSheet), matching: find.text(option))
        .last,
  );
  await settle(tester);
}

/// Pumps [screen] afresh on a tall phone, so long forms are built whole.
Future<void> pumpTall(
  WidgetTester tester,
  TestServices test,
  Widget screen, {
  double textScale = 1,
}) async {
  await pumpInApp(
    tester,
    test,
    KeyedSubtree(key: UniqueKey(), child: screen),
    textScale: textScale,
    size: const Size(390, 6000),
  );
  await settle(tester);
}

Future<void> enter(WidgetTester tester, Finder field, String text) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

void main() {
  setUp(forgetAdminCountries);

  group('plan data', () {
    test('reads a plan, and one with fields missing', () {
      final plan = SubscriptionPlan.fromJson(planJson());
      expect(plan.name, 'Agent Pro');
      expect(plan.eligibleRoles, ['AGENT']);
      expect(plan.feature('MAX_ACTIVE_LISTINGS')!.limit, isNull);
      expect(plan.feature('MAX_TEAM_MEMBERS')!.limit, 5);
      expect(plan.feature('MAX_FEATURED_LISTINGS'), isNull);
      expect(plan.benefits, ['Priority support']);
      expect(plan.prices.first.toJson(), {
        'currency_code': 'USD',
        'period': 'YEARLY',
        'amount': '100.00',
      });
      expect(plan.retired, isFalse);
      final empty = SubscriptionPlan.fromJson(const {});
      expect(empty.id, '');
      expect(empty.subscriberKind, 'INDIVIDUAL');
      expect(empty.status, 'ACTIVE');
      expect(empty.prices, isEmpty);
      expect(empty.packageCode, isNull);
      final lists = AdminPlans.fromJson(plansJson());
      expect(lists.plans, hasLength(2));
      expect(lists.featureCodes, hasLength(3));
      expect(lists.professionalRoles, ['AGENT', 'LANDLORD']);
      expect(AdminPlans.fromJson(const {}).plans, isEmpty);
      expect(PlanFeature.fromJson(const {}).code, '');
      expect(PlanPrice.fromJson(const {}).amount, '');
    });

    test('words for prices, limits, roles and errors', () {
      final plan = SubscriptionPlan.fromJson(planJson());
      expect(
        planPricesText(plan.prices),
        'USD 30.00 quarterly · USD 100.00 yearly · ZAR 1,030.00 quarterly',
      );
      expect(planPricesText(const []), 'No prices');
      expect(
        planLimitText(plan),
        'Active listings: Unlimited · '
        'Listing package: BUSINESS',
      );
      expect(
        planLimitText(SubscriptionPlan.fromJson(const {'id': 'x'})),
        'Active listings: Not set',
      );
      expect(
        planLimitText(
          SubscriptionPlan.fromJson(const {
            'features': [
              {'code': 'MAX_ACTIVE_LISTINGS', 'limit': 40},
            ],
          }),
        ),
        'Active listings: 40',
      );
      expect(planStatusLabel('RETIRED'), 'Retired');
      expect(planStatusLabel('ACTIVE'), 'Offered');
      expect(featureLabel('MAX_TEAM_MEMBERS'), 'Team members');
      expect(featureLabel('MAX_ROOMS', 'Rooms'), 'Rooms');
      expect(featureLabel('MAX_ROOMS'), 'Max rooms');
      expect(
        accountRoleLabel('AGENT', const {'AGENT': 'Estate Agent'}),
        'Estate Agent',
      );
      expect(
        accountRoleLabel('PROPERTY_MANAGER', const {}),
        'Property manager',
      );
      expect(
        planActionMessage(
          const ApiFailure(status: 409, code: 'PLAN_RETIRED', message: 'x'),
        ),
        'This plan was retired, so it cannot be changed.',
      );
      expect(
        planActionMessage(
          const ApiFailure(status: 400, code: 'OTHER', message: 'API words'),
        ),
        'API words',
      );
      expect(planActionMessage(Exception()), startsWith('Something'));
    });

    test('currencies: common first, then A to Z, USD always', () {
      final options = planCurrencyOptions(const [
        (code: 'BW', name: 'Botswana', currency: 'BWP'),
        (code: 'ZA', name: 'South Africa', currency: 'ZAR'),
        (code: 'NA', name: 'Namibia', currency: 'NAD'),
        (code: 'GB', name: 'United Kingdom', currency: 'GBP'),
        (code: 'XX', name: 'Nowhere', currency: ''),
      ]);
      expect(
        [for (final o in options) o.value],
        ['USD', 'ZAR', 'GBP', 'BWP', 'NAD'],
      );
      expect(options[1].keywords, 'South Africa');
      expect([for (final o in planCurrencyOptions(const [])) o.value], ['USD']);
    });
  });

  group('the plan list', () {
    testWidgets('shows the plans, filters by status and opens one', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) => plansJson(),
        'GET /v1/reference': (_) => reference,
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/subscription-plans/p-1': (_) => {'plan': planJson()},
      });
      await pumpTall(tester, test, const AdminPlansScreen());

      expect(find.text('Agent Pro'), findsOneWidget);
      expect(find.text('Old Org'), findsOneWidget);
      expect(find.text('For Estate Agent'), findsWidgets);
      expect(find.text('For an organisation'), findsOneWidget);
      expect(find.text('No prices'), findsOneWidget);
      expect(
        find.text('Active listings: Unlimited · Listing package: BUSINESS'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-open-p-1')),
          matching: find.text('Edit'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-open-p-2')),
          matching: find.text('View'),
        ),
        findsOneWidget,
      );

      await tapShown(tester, find.byKey(const Key('plan-status-RETIRED')));
      expect(find.text('Agent Pro'), findsNothing);
      expect(find.text('Old Org'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('plan-status-ACTIVE')));
      expect(find.text('Old Org'), findsNothing);

      final before = sent(test, 'GET', '/v1/admin/subscription-plans').length;
      await tapShown(tester, find.byKey(const Key('plan-open-p-1')));
      expect(find.byType(AdminPlanScreen), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(
        sent(test, 'GET', '/v1/admin/subscription-plans').length,
        greaterThan(before),
      );
    });

    testWidgets('empty, with a create button for managers', (tester) async {
      final test = await adminSignedIn(
        {'GET /v1/admin/subscription-plans': (_) => plansJson(plans: [])},
        roles: ['FINANCE_ADMIN'],
      );
      await pumpTall(tester, test, const AdminPlansScreen());
      expect(find.text('No plans here'), findsOneWidget);
      expect(find.text('Create a plan'), findsOneWidget);
      await tapShown(tester, find.text('Create a plan'));
      expect(find.text('New plan'), findsWidgets);
    });

    testWidgets('a failed load can be tried again', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) =>
            ++calls == 1 ? failure(500, 'BOOM') : plansJson(),
      });
      await pumpTall(tester, test, const AdminPlansScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Agent Pro'), findsOneWidget);
    });

    testWidgets('support reads only; others see no access', (tester) async {
      final test = await adminSignedIn(
        {'GET /v1/admin/subscription-plans': (_) => plansJson()},
        roles: ['SUPPORT'],
      );
      await pumpTall(tester, test, const AdminPlansScreen());
      expect(find.byKey(const Key('new-plan')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-open-p-1')),
          matching: find.text('View'),
        ),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('plans-subscriptions')));
      expect(find.byType(AdminSubscriptionsScreen), findsOneWidget);
    });

    testWidgets('a moderator has no access', (tester) async {
      final test = await adminSignedIn(const {}, roles: ['MODERATOR']);
      await pumpTall(tester, test, const AdminPlansScreen());
      expect(
        find.text('You do not have access to the subscription plans'),
        findsOneWidget,
      );
      await pumpTall(tester, test, const AdminPlanScreen(id: 'p-1'));
      expect(
        find.text('You do not have access to the subscription plans'),
        findsOneWidget,
      );
    });

    testWidgets('fits at 200% text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) => plansJson(),
        'GET /v1/admin/subscription-plans/p-1': (_) => {'plan': planJson()},
      });
      await pumpTall(tester, test, const AdminPlansScreen(), textScale: 2);
      expect(tester.takeException(), isNull);
      await pumpTall(
        tester,
        test,
        const AdminPlanScreen(id: 'p-1'),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the plan editor', () {
    testWidgets('checks a new plan, creates it and shows it', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/subscription-plans': (_) => plansJson(),
          'GET /v1/reference': (_) => reference,
          'GET /v1/countries': (_) => countries,
          'POST /v1/admin/subscription-plans': (_) => {
            'plan': planJson(id: 'p-9', name: 'Starter'),
          },
          'GET /v1/admin/subscription-plans/p-9': (_) => {
            'plan': planJson(id: 'p-9', name: 'Starter'),
          },
        },
        roles: ['FINANCE_ADMIN'],
      );
      await pumpTall(tester, test, const AdminPlansScreen());
      await tapShown(tester, find.byKey(const Key('new-plan')));
      expect(find.text('New plan'), findsWidgets);

      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(find.text("Enter the plan's name."), findsOneWidget);
      expect(
        find.text('Choose at least one role the plan is offered to.'),
        findsOneWidget,
      );
      expect(
        find.text('Enter the most active listings, or tick Unlimited.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Enter at least one price: a quarterly or a yearly amount in one '
          'currency.',
        ),
        findsOneWidget,
      );
      expect(sent(test, 'POST', '/v1/admin/subscription-plans'), isEmpty);

      await enter(tester, find.byKey(const Key('plan-name')), 'x' * 121);
      await enter(
        tester,
        find.byKey(const Key('plan-description')),
        'd' * 2001,
      );
      await enter(tester, find.byKey(const Key('plan-sort_order')), '1.5');
      await enter(tester, find.byKey(const Key('plan-package_code')), 'b');
      await enter(
        tester,
        find.byKey(const Key('plan-limit-MAX_ACTIVE_LISTINGS')),
        '2000000',
      );
      await enter(tester, find.byKey(const Key('plan-price-quarterly-0')), '0');
      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(find.text('Use 120 characters or fewer.'), findsOneWidget);
      expect(find.text('Use 2000 characters or fewer.'), findsOneWidget);
      expect(
        find.text('Enter a whole number, or leave it empty.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Use 2 to 32 capital letters'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Active listings: enter a whole number from 0 to 1,000,000, or '
          'tick Unlimited.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'USD quarterly: enter an amount above 0 with at most two '
          'decimals, for example 30.00.',
        ),
        findsOneWidget,
      );

      // Two rows of one currency.
      await tapShown(tester, find.byKey(const Key('plan-add-price')));
      await pick(tester, byKeyPrefix('plan-price-currency-1-').first, 'USD');
      await enter(
        tester,
        find.byKey(const Key('plan-price-quarterly-0')),
        '30',
      );
      await enter(tester, find.byKey(const Key('plan-price-yearly-1')), '100');
      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(
        find.text('USD is listed twice. Use one row per currency.'),
        findsOneWidget,
      );
      await pick(tester, byKeyPrefix('plan-price-currency-1-').first, 'ZAR');
      // A row with an amount but no currency.
      await tapShown(tester, find.byKey(const Key('plan-add-price')));
      await enter(tester, find.byKey(const Key('plan-price-yearly-2')), '5');
      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(find.text('Choose the currency of each price.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('plan-price-remove-2')));

      // Benefits.
      await tapShown(tester, find.byKey(const Key('plan-add-benefit')));
      await tapShown(tester, find.byKey(const Key('plan-add-benefit')));
      final benefits = byKeyPrefix('plan-benefit-').evaluate().toList();
      expect(find.text('Benefit 2'), findsOneWidget);
      final first = benefits.first.widget.key! as ValueKey<String>;
      await enter(tester, find.byKey(first), 'b' * 201);
      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(
        find.text('Keep each benefit to 200 characters or fewer.'),
        findsOneWidget,
      );
      await enter(tester, find.byKey(first), '  Priority support ');
      await tapShown(tester, find.byTooltip('Remove benefit 2'));
      expect(find.text('Benefit 2'), findsNothing);

      await enter(tester, find.byKey(const Key('plan-name')), ' Starter ');
      await enter(tester, find.byKey(const Key('plan-description')), '');
      await enter(tester, find.byKey(const Key('plan-sort_order')), '-3');
      await enter(tester, find.byKey(const Key('plan-package_code')), 'pro_1');
      await enter(
        tester,
        find.byKey(const Key('plan-limit-MAX_ACTIVE_LISTINGS')),
        '',
      );
      await tapShown(
        tester,
        find.byKey(const Key('plan-unlimited-MAX_ACTIVE_LISTINGS')),
      );
      await enter(
        tester,
        find.byKey(const Key('plan-limit-MAX_TEAM_MEMBERS')),
        '4',
      );
      await tapShown(tester, find.byKey(const Key('plan-role-LANDLORD')));
      await tapShown(tester, find.byKey(const Key('plan-role-AGENT')));
      await tapShown(tester, find.byKey(const Key('plan-role-LANDLORD')));
      await pick(
        tester,
        byKeyPrefix('plan-kind-').first,
        'For an organisation (its principal takes it)',
      );
      await tapShown(tester, find.byKey(const Key('plan-save')));

      final post = sent(test, 'POST', '/v1/admin/subscription-plans').single;
      expect(bodyOf(post), {
        'name': 'Starter',
        'description': '',
        'subscriber_kind': 'ORGANISATION',
        'eligible_roles': ['AGENT'],
        'features': [
          {'code': 'MAX_ACTIVE_LISTINGS', 'limit': null},
          {'code': 'MAX_TEAM_MEMBERS', 'limit': 4},
        ],
        'benefits': ['Priority support'],
        'prices': [
          {'currency_code': 'USD', 'period': 'QUARTERLY', 'amount': '30'},
          {'currency_code': 'ZAR', 'period': 'YEARLY', 'amount': '100'},
        ],
        'sort_order': -3,
        'package_code': 'PRO_1',
      });
      expect(
        find.text('The plan was created. It is offered at once.'),
        findsOneWidget,
      );
      expect(find.text('Starter'), findsWidgets);

      final before = sent(test, 'GET', '/v1/admin/subscription-plans').length;
      await tester.pageBack();
      await settle(tester);
      expect(find.byType(AdminPlansScreen), findsOneWidget);
      expect(
        sent(test, 'GET', '/v1/admin/subscription-plans').length,
        greaterThan(before),
      );
    });

    testWidgets('saves changes and clears the package code', (tester) async {
      var answer = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) => plansJson(),
        'GET /v1/admin/subscription-plans/p-1': (_) => {'plan': planJson()},
        'PATCH /v1/admin/subscription-plans/p-1': (_) => switch (++answer) {
          1 => failure(
            422,
            'VALIDATION_FAILED',
            fields: {'name': 'must be unique', 'prices[0].amount': 'Too big.'},
          ),
          2 => failure(409, 'PLAN_RETIRED'),
          3 => failure(422, 'VALIDATION_FAILED', fields: {'other': 'Odd.'}),
          _ => {'plan': planJson(name: 'Agent Max', packageCode: null)},
        },
      });
      await pumpTall(tester, test, const AdminPlanScreen(id: 'p-1'));
      expect(find.text('Agent Pro'), findsWidgets);
      expect(find.textContaining('Updated'), findsOneWidget);
      expect(find.text('Offered'), findsOneWidget);
      expect(find.textContaining('Changes apply to new requests'), findsOne);
      expect(find.text('AGENT'), findsNothing);

      await enter(tester, find.byKey(const Key('plan-name')), 'Agent Max');
      await enter(tester, find.byKey(const Key('plan-package_code')), '');
      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(find.text('Name must be unique.'), findsOneWidget);
      expect(find.text('Too big.'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(
        find.text('This plan was retired, so it cannot be changed.'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('plan-save')));
      expect(find.text('Odd.'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('plan-save')));
      final patch = sent(
        test,
        'PATCH',
        '/v1/admin/subscription-plans/p-1',
      ).last;
      final body = bodyOf(patch);
      expect(body['name'], 'Agent Max');
      expect(body['package_code'], '');
      expect(body['sort_order'], 2);
      expect(body['features'], [
        {'code': 'MAX_ACTIVE_LISTINGS', 'limit': null},
        {'code': 'MAX_TEAM_MEMBERS', 'limit': 5},
      ]);
      expect(body['prices'], [
        {'currency_code': 'USD', 'period': 'QUARTERLY', 'amount': '30.00'},
        {'currency_code': 'USD', 'period': 'YEARLY', 'amount': '100.00'},
        {'currency_code': 'ZAR', 'period': 'QUARTERLY', 'amount': '1030.00'},
      ]);
      expect(find.text('The plan was saved.'), findsOneWidget);
    });

    testWidgets('retires a plan', (tester) async {
      var answer = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) => plansJson(),
        'GET /v1/admin/subscription-plans/p-1': (_) => {'plan': planJson()},
        'POST /v1/admin/subscription-plans/p-1/retire': (_) =>
            switch (++answer) {
              1 => failure(429, 'RATE_LIMITED'),
              2 => failure(409, 'PLAN_RETIRED'),
              _ => {'plan': planJson(status: 'RETIRED')},
            },
      });
      await pumpTall(tester, test, const AdminPlanScreen(id: 'p-1'));
      await tapShown(tester, find.byKey(const Key('plan-retire')));
      expect(find.text('Retire this plan?'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'That was a lot of changes at once. Please wait a minute and try '
          'again.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Retire this plan?'), findsNothing);
      expect(find.text('This plan is retired.'), findsNothing);

      await tapShown(tester, find.byKey(const Key('plan-retire')));
      await tapShown(tester, find.text('Yes, retire it'));
      expect(find.text('This plan is retired.'), findsOneWidget);
      expect(find.byKey(const Key('plan-save')), findsNothing);
      expect(find.text('Retired'), findsOneWidget);
    });

    testWidgets('read-only for support, and for a retired plan', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/subscription-plans': (_) => plansJson(),
          'GET /v1/admin/subscription-plans/p-1': (_) => {'plan': planJson()},
          'GET /v1/admin/subscription-plans/p-2': (_) => {
            'plan': planJson(id: 'p-2', status: 'RETIRED'),
          },
        },
        roles: ['SUPPORT'],
      );
      await pumpTall(tester, test, const AdminPlanScreen(id: 'p-1'));
      expect(
        find.text(
          'Read-only. Finance Administrators and Super Administrators change '
          'plans.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('plan-save')), findsNothing);
      expect(find.byKey(const Key('plan-add-benefit')), findsNothing);
      expect(
        tester.widget<TextField>(find.byKey(const Key('plan-name'))).enabled,
        isFalse,
      );

      await pumpTall(tester, test, const AdminPlanScreen());
      expect(find.text('You do not have access to new plans'), findsOneWidget);

      final admin = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) => plansJson(),
        'GET /v1/admin/subscription-plans/p-2': (_) => {
          'plan': planJson(id: 'p-2', status: 'RETIRED'),
        },
      });
      await pumpTall(tester, admin, const AdminPlanScreen(id: 'p-2'));
      expect(find.text('This plan is retired.'), findsOneWidget);
      expect(find.byKey(const Key('plan-retire')), findsNothing);
    });

    testWidgets('a missing plan, a failed load, no roles', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/subscription-plans': (_) => {
          'plans': <Object>[],
          'feature_codes': <Object>[],
          'professional_roles': <Object>[],
        },
        'GET /v1/admin/subscription-plans/p-3': (_) =>
            ++calls == 1 ? failure(500, 'BOOM') : {'plan': planJson()},
        'GET /v1/reference': (_) => failure(500, 'DOWN'),
      });
      await pumpTall(tester, test, const AdminPlanScreen(id: 'nope'));
      expect(find.text('We could not find that plan'), findsOneWidget);
      expect(find.text('Back to the plans'), findsOneWidget);

      await pumpTall(tester, test, const AdminPlanScreen(id: 'p-3'));
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      // The plan's own role stays offered, named from its code.
      expect(find.text('Agent'), findsOneWidget);
      expect(find.text('Most featured listings'), findsOneWidget);

      await pumpTall(tester, test, const AdminPlanScreen());
      expect(
        find.text('No professional roles were sent by the API.'),
        findsOneWidget,
      );
      expect(find.text('No benefits listed.'), findsOneWidget);
    });
  });

  group('tax rule data', () {
    test('reads a rule, and one with fields missing', () {
      final rule = TaxRule.fromJson(ruleJson());
      expect(rule.title, 'VAT 15%');
      expect(rule.inclusionText, 'added to prices');
      expect(rule.isSample, isTrue);
      expect(rule.retired, isFalse);
      expect(taxPeriodText(rule), '1 Mar 2026 to 28 Feb 2027');
      expect(
        taxPeriodText(TaxRule.fromJson(ruleJson(to: null))),
        'From 1 Mar 2026, open-ended',
      );
      final empty = TaxRule.fromJson(const {});
      expect(empty.id, '');
      expect(empty.status, 'ACTIVE');
      expect(empty.effectiveTo, isNull);
      expect(empty.notes, isNull);
      expect(
        TaxRule.fromJson(const {'inclusive': true}).inclusionText,
        'included in prices',
      );
      expect(taxStatusLabel('RETIRED'), 'Retired');
      expect(taxStatusLabel('ACTIVE'), 'Active');
      expect(taxAppliesToLabel('VENUE_BOOKINGS'), 'Venue bookings');
      expect(taxAppliesToLabel('OTHER_USE'), 'Other use');
      expect(utcDayOf('2026-03-01T23:30:00+02:00'), '2026-03-01');
      expect(utcDayOf('2026-03-01'), '2026-03-01');
      expect(utcDayOf(null), isNull);
      expect(utcDayOf('nonsense'), isNull);
      expect(startOfUtcDay('2026-03-01'), '2026-03-01T00:00:00Z');
    });

    test('rates', () {
      expect(normaliseRate('015.50'), '15.50');
      expect(normaliseRate('0'), '0');
      expect(normaliseRate('00.5'), '0.5');
      expect(normaliseRate('abc'), 'abc');
      expect(rateProblem(''), startsWith('Enter the rate as a percent'));
      expect(rateProblem('12.34567'), 'Use at most 4 decimal places.');
      expect(rateProblem('15%'), startsWith('Enter digits only'));
      expect(rateProblem('100.0001'), 'The rate must be from 0 to 100.');
      expect(rateProblem('100'), isNull);
      expect(rateProblem('12.5'), isNull);
    });
  });

  group('the tax rule list', () {
    testWidgets('filters, rows and the empty states', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/countries': (_) => countries,
          'GET /v1/admin/tax-rules': (req) =>
              req.url.queryParameters.containsKey('status')
              ? {'tax_rules': <Object>[]}
              : {
                  'tax_rules': [
                    ruleJson(),
                    ruleJson(id: 't-2', status: 'RETIRED', sample: false),
                  ],
                },
        },
        roles: ['FINANCE_ADMIN'],
      );
      await pumpTall(tester, test, const AdminTaxRulesScreen());
      expect(find.text('VAT 15%'), findsNWidgets(2));
      expect(
        find.text('Zimbabwe (ZW) · Subscriptions · added to prices'),
        findsNWidgets(2),
      );
      expect(find.text('1 Mar 2026 to 28 Feb 2027'), findsNWidgets(2));
      expect(find.text('Sample — confirm with a tax adviser'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('tax-rule-open-t-1')),
          matching: find.text('Edit'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('tax-rule-open-t-2')),
          matching: find.text('View'),
        ),
        findsOneWidget,
      );

      await pick(tester, byKeyPrefix('tax-filter-country-').first, 'Zimbabwe');
      await pick(
        tester,
        find.byKey(const Key('tax-filter-applies')),
        'Venue bookings',
      );
      final last = sent(test, 'GET', '/v1/admin/tax-rules').last;
      expect(last.url.queryParameters, {
        'market': 'ZW',
        'applies_to': 'VENUE_BOOKINGS',
      });
      await tapShown(tester, find.byKey(const Key('tax-status-RETIRED')));
      expect(
        sent(test, 'GET', '/v1/admin/tax-rules').last.url.queryParameters,
        {'market': 'ZW', 'applies_to': 'VENUE_BOOKINGS', 'status': 'RETIRED'},
      );
      expect(find.text('No rules match these filters'), findsOneWidget);

      await tapShown(tester, find.text('Add a rule'));
      expect(find.text('New tax rule'), findsWidgets);
      expect(find.text('Zimbabwe'), findsWidgets);
    });

    testWidgets('no rules yet; a failed load; no access', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/tax-rules': (_) =>
            ++calls == 1 ? failure(500, 'BOOM') : {'tax_rules': <Object>[]},
      });
      await pumpTall(tester, test, const AdminTaxRulesScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('No tax rules yet'), findsOneWidget);

      final support = await adminSignedIn(const {}, roles: ['SUPPORT']);
      await pumpTall(tester, support, const AdminTaxRulesScreen());
      expect(find.text('You do not have access to the tax rules'), findsOne);
      expect(
        find.text('It is for Super Administrators and Finance Administrators.'),
        findsOneWidget,
      );
      await pumpTall(tester, support, const AdminTaxRuleScreen(id: 't-1'));
      expect(find.text('You do not have access to the tax rules'), findsOne);
    });

    testWidgets('looks up the rule in force', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/tax-rules': (_) => {'tax_rules': <Object>[]},
        'GET /v1/admin/tax-rules/lookup': (_) => switch (++calls) {
          1 => {'tax_rule': ruleJson()},
          2 => {'tax_rule': null},
          _ => failure(400, 'BAD_MARKET'),
        },
      });
      await pumpTall(tester, test, const AdminTaxRulesScreen());
      await tapShown(tester, find.byKey(const Key('tax-lookup-go')));
      expect(find.text('Choose the country.'), findsOneWidget);
      expect(sent(test, 'GET', '/v1/admin/tax-rules/lookup'), isEmpty);

      await pick(tester, byKeyPrefix('tax-lookup-country-').first, 'Zimbabwe');
      tester
          .widget<DayField>(find.byKey(const Key('tax-lookup-day')))
          .onChanged('2026-05-04');
      await tester.pump();
      await tapShown(tester, find.byKey(const Key('tax-lookup-go')));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/tax-rules/lookup',
        ).last.url.queryParameters,
        {
          'market': 'ZW',
          'applies_to': 'SUBSCRIPTIONS',
          'at': '2026-05-04T00:00:00Z',
        },
      );
      expect(find.text('Subscriptions in Zimbabwe, 4 May 2026:'), findsOne);
      expect(find.text('VAT 15%, added to prices'), findsOneWidget);

      tester
          .widget<DayField>(find.byKey(const Key('tax-lookup-day')))
          .onChanged(null);
      await tester.pump();
      await pick(
        tester,
        find.byKey(const Key('tax-lookup-applies')),
        'Listing fees',
      );
      await tapShown(tester, find.byKey(const Key('tax-lookup-go')));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/tax-rules/lookup',
        ).last.url.queryParameters,
        {'market': 'ZW', 'applies_to': 'LISTING_FEES'},
      );
      expect(
        find.text('No active rule covers Listing fees in Zimbabwe, today.'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('tax-lookup-go')));
      expect(find.text('API says BAD_MARKET'), findsOneWidget);
    });
  });

  group('the tax rule editor', () {
    testWidgets('checks, creates and shows a new rule', (tester) async {
      var answer = 0;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/tax-rules': (_) => {'tax_rules': <Object>[]},
        'POST /v1/admin/tax-rules': (_) => switch (++answer) {
          1 => failure(409, 'TAX_RULE_OVERLAP'),
          2 => failure(
            422,
            'VALIDATION_FAILED',
            fields: {'tax_name': 'Too long.', 'other': 'Odd.'},
          ),
          3 => failure(500, 'BOOM'),
          _ => {'tax_rule': ruleJson(id: 't-9')},
        },
        'GET /v1/admin/tax-rules/t-9': (_) => {'tax_rule': ruleJson(id: 't-9')},
      });
      await pumpTall(tester, test, const AdminTaxRulesScreen());
      await tapShown(tester, find.byKey(const Key('new-tax-rule')));
      expect(find.text('New tax rule'), findsWidgets);

      await tapShown(tester, find.byKey(const Key('tax-save')));
      expect(find.text('Choose the country.'), findsOneWidget);
      expect(find.text("Enter the tax's name, for example VAT."), findsOne);
      expect(
        find.text('Enter the rate as a percent, for example 15 or 12.5.'),
        findsOneWidget,
      );
      expect(find.text('Enter the first day the rule applies.'), findsOne);

      await pick(tester, byKeyPrefix('tax-country-').first, 'South Africa');
      await pick(tester, byKeyPrefix('tax-applies-').first, 'Listing fees');
      await enter(tester, find.byKey(const Key('tax-name')), ' VAT ');
      await enter(tester, find.byKey(const Key('tax-rate')), '015.50');
      tester
          .widget<DayField>(find.byKey(const Key('tax-from')))
          .onChanged('2026-03-01');
      tester
          .widget<DayField>(find.byKey(const Key('tax-to')))
          .onChanged('2026-03-01');
      await tester.pump();
      await tapShown(tester, find.byKey(const Key('tax-save')));
      expect(find.text('The end must be after the start.'), findsOneWidget);

      tester
          .widget<DayField>(find.byKey(const Key('tax-to')))
          .onChanged('2027-03-01');
      await enter(
        tester,
        find.byKey(const Key('tax-registration')),
        ' VAT number ',
      );
      await enter(tester, find.byKey(const Key('tax-notes')), ' Budget ');
      await tapShown(tester, find.byKey(const Key('tax-inclusive')));
      await tapShown(tester, find.byKey(const Key('tax-save')));
      expect(find.text(taxOverlapMessage), findsOneWidget);
      expect(bodyOf(sent(test, 'POST', '/v1/admin/tax-rules').first), {
        'market_code': 'ZA',
        'tax_name': 'VAT',
        'rate': '15.50',
        'applies_to': 'LISTING_FEES',
        'inclusive': true,
        'effective_from': '2026-03-01T00:00:00Z',
        'effective_to': '2027-03-01T00:00:00Z',
        'registration_number_label': 'VAT number',
        'notes': 'Budget',
        'is_sample': true,
      });

      await tapShown(tester, find.byKey(const Key('tax-save')));
      expect(find.text('Too long.'), findsOneWidget);
      expect(find.text('Odd.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('tax-save')));
      expect(find.text('API says BOOM'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('tax-save')));
      expect(find.text('Rule created.'), findsOneWidget);
      expect(find.text('VAT 15%, ZW'), findsOneWidget);

      final before = sent(test, 'GET', '/v1/admin/tax-rules').length;
      await tester.pageBack();
      await settle(tester);
      expect(
        sent(test, 'GET', '/v1/admin/tax-rules').length,
        greaterThan(before),
      );
    });

    testWidgets('saves a rule and retires it', (tester) async {
      var retire = 0;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/tax-rules/t-1': (_) => {
          'tax_rule': ruleJson(status: retire > 1 ? 'RETIRED' : 'ACTIVE'),
        },
        'PATCH /v1/admin/tax-rules/t-1': (_) => {
          'tax_rule': ruleJson(sample: false),
        },
        'POST /v1/admin/tax-rules/t-1/retire': (_) => ++retire == 1
            ? failure(409, 'TAX_RULE_RETIRED')
            : <String, Object>{},
      });
      await pumpTall(tester, test, const AdminTaxRuleScreen(id: 't-1'));
      expect(find.text('VAT 15%, ZW'), findsOneWidget);
      expect(find.text('This is a sample value.'), findsOneWidget);
      expect(find.textContaining('Created '), findsOneWidget);
      expect(find.text('Fixed once the rule exists.'), findsNWidgets(2));

      await enter(tester, find.byKey(const Key('tax-rate')), '16');
      await tapShown(tester, find.byKey(const Key('tax-sample')));
      tester.widget<DayField>(find.byKey(const Key('tax-to'))).onChanged(null);
      await tester.pump();
      await tapShown(tester, find.byKey(const Key('tax-save')));
      final body = bodyOf(
        sent(test, 'PATCH', '/v1/admin/tax-rules/t-1').single,
      );
      expect(body.containsKey('market_code'), isFalse);
      expect(body.containsKey('applies_to'), isFalse);
      expect(body['rate'], '16');
      expect(body['is_sample'], false);
      expect(body['effective_to'], isNull);
      expect(body['effective_from'], '2026-03-01T00:00:00Z');
      expect(find.text('Rule saved.'), findsOneWidget);
      expect(find.text('This is a sample value.'), findsNothing);

      await tapShown(tester, find.byKey(const Key('tax-retire')));
      expect(find.text('Retire this tax rule?'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('API says TAX_RULE_RETIRED'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Retire this tax rule?'), findsNothing);
      expect(find.text('A retired rule cannot be changed.'), findsOneWidget);
      expect(find.text('15% (added to prices)'), findsOneWidget);
      expect(find.byKey(const Key('tax-save')), findsNothing);
    });

    testWidgets('a failed load; 200% text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/tax-rules': (_) => {
          'tax_rules': [ruleJson()],
        },
        'GET /v1/admin/tax-rules/t-2': (_) => {
          'tax_rule': ruleJson(id: 't-2', status: 'RETIRED'),
        },
      });
      await pumpTall(tester, test, const AdminTaxRuleScreen(id: 'gone'));
      expect(find.byKey(const Key('admin-retry')), findsOneWidget);

      await pumpTall(tester, test, const AdminTaxRulesScreen(), textScale: 2);
      expect(tester.takeException(), isNull);
      await pumpTall(
        tester,
        test,
        const AdminTaxRuleScreen(id: 't-2'),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await pumpTall(
        tester,
        test,
        const AdminTaxRuleScreen(market: 'zw'),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
