import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/billing/subscription.dart';
import 'package:rightproperty365/features/billing/subscription_screens.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';

import 'api_routes.dart';
import 'support.dart';
import 'tradesmen_test.dart' show sent;
import 'work_test.dart' show failure, serve, settle;

Map<String, Object?> sub(
  String id, {
  String status = 'ACTIVE',
  String plan = 'Agent Starter',
  String category = 'LISTINGS',
  String period = 'QUARTERLY',
  String amount = '72.00',
  int quantity = 1,
  String? unit,
  Object? payment,
  String? instructions,
  bool online = false,
}) => {
  'id': id,
  'invoice_number': 'INV-$id',
  'plan_id': 'plan-1',
  'plan_name': plan,
  'category': category,
  'quantity': quantity,
  'unit_label': unit,
  'period': period,
  'status': status,
  'subscriber': {'kind': 'INDIVIDUAL', 'id': 'u1', 'name': 'Tendai Ncube'},
  'organisation_id': null,
  'requested_by': {'id': 'u1', 'name': 'Tendai Ncube'},
  'market_code': 'ZW',
  'currency_code': 'USD',
  'amount': amount,
  'starts_at': status == 'PENDING_PAYMENT' ? null : '2026-11-01T00:00:00Z',
  'ends_at': status == 'PENDING_PAYMENT' ? null : '2027-02-01T00:00:00Z',
  'renewal_opens_at': status == 'ACTIVE' ? '2027-01-02T00:00:00Z' : null,
  'payment': payment,
  'refund_due': false,
  'created_at': '2026-10-30T08:00:00Z',
  'updated_at': '2026-10-30T08:00:00Z',
  'payment_instructions': instructions,
  'online_payment_available': online,
};

const paid = {
  'reference': 'BANK-778',
  'amount': '72.00',
  'received_on': '2026-10-31',
  'recorded_by_name': 'Finance',
  'recorded_by': 'ADMIN',
};

Map<String, Object?> subscriber({
  Object? current,
  Object? upcoming,
  Object? pending,
  bool canRenew = false,
  List<Object?> extras = const [],
  List<Object?> history = const [],
  String name = 'Tendai Ncube',
  String id = 'u1',
}) => {
  'subscriber': {'kind': 'INDIVIDUAL', 'id': id, 'name': name},
  'current': current,
  'upcoming': upcoming,
  'pending': pending,
  'can_renew': canRenew,
  'usage': {
    'active_listings': 3,
    'max_active_listings': 10,
    'limit_enforced': true,
  },
  'history': history,
  'extras': extras,
};

Map<String, Object?> plan(
  String id,
  String name, {
  String category = 'LISTINGS',
  String? unit,
  List<Map<String, String>> prices = const [
    {'currency_code': 'USD', 'period': 'QUARTERLY', 'amount': '72.00'},
  ],
  String? offerEnds,
}) => {
  'id': id,
  'name': name,
  'description': 'About $name.',
  'subscriber_kind': 'ANY',
  'code': name.toUpperCase().replaceAll(' ', '_'),
  'category': category,
  'unit_label': unit,
  'min_units': unit == null ? 1 : 15,
  'max_units': null,
  'offer_ends_on': offerEnds,
  'eligible_roles': ['AGENT'],
  'features': <Object>[],
  'benefits': ['Verified badge'],
  'prices': prices,
  'status': 'ACTIVE',
  'sort_order': 10,
  'created_at': '2026-12-03T00:00:00Z',
  'updated_at': '2026-12-03T00:00:00Z',
  'retired_at': null,
};

final pricing = {
  'packages': [
    plan('p3', 'Vetting check', category: 'CHECK'),
    plan(
      'p1',
      'Founding Agent',
      unit: 'property',
      offerEnds: '2026-12-30',
      prices: [
        {'currency_code': 'USD', 'period': 'QUARTERLY', 'amount': '24.00'},
        {'currency_code': 'USD', 'period': 'MONTHLY', 'amount': '9.00'},
      ],
    ),
    plan('p2', 'Trade Basic', category: 'DIRECTORY'),
  ],
  'founding': {'enabled': false, 'places': 100, 'places_left': 0},
  'payment_note': 'Pay by bank transfer, quoting the invoice number.',
};

void main() {
  group('the account subscription', () {
    test('reads what each subscriber holds, extras included', () async {
      final (:api, :requests) = routedApi({
        'GET /v1/me/subscriptions': (_) => {
          'subscribers': [
            subscriber(
              current: sub('s1', payment: paid),
              pending: sub(
                's2',
                status: 'PENDING_PAYMENT',
                instructions: 'Pay into the account on the invoice.',
              ),
              canRenew: true,
              extras: [
                sub(
                  's3',
                  plan: 'Trade Basic',
                  category: 'DIRECTORY',
                  quantity: 2,
                  unit: 'person',
                ),
              ],
              history: [sub('s0', status: 'EXPIRED')],
            ),
          ],
        },
        'GET /v1/me/package': (_) => apiError(403, 'FORBIDDEN'),
        'POST /v1/me/subscriptions/s2/cancel': (_) => {
          'subscription': sub('s2', status: 'CANCELLED'),
        },
        'POST /v1/me/subscriptions/s1/renew': (_) =>
            apiError(409, 'RENEWAL_NOT_OPEN'),
      });
      final repo = MySubscriptionsRepository(api);
      final mine = (await repo.mine()).single;
      expect(mine.current!.subscription.planName, 'Agent Starter');
      expect(mine.current!.subscription.payment!.reference, 'BANK-778');
      expect(mine.pending!.paymentInstructions, contains('invoice'));
      expect(mine.canRenew, isTrue);
      expect(mine.usage.maxActiveListings, 10);
      expect(mine.extras.single.subscription.category, 'DIRECTORY');
      expect(mine.extras.single.subscription.quantity, 2);
      expect(mine.history.single.subscription.status, 'EXPIRED');
      expect(mine.empty, isFalse);
      // Not a direct owner: no package line, no error.
      expect(await repo.package(), isEmpty);

      await repo.cancel('s2');
      expect(requests.last.method, 'POST');
      expect(requests.last.url.path, '/v1/me/subscriptions/s2/cancel');
      await expectLater(
        repo.renew('s1'),
        throwsA(
          isA<ApiFailure>().having(
            (f) => f.message,
            'message',
            contains('too early to renew'),
          ),
        ),
      );
    });

    test('the app has no call that asks for a plan or starts a payment', () {
      // FR-041: view, cancel and renew only. Guard against a later slip.
      final source = File('lib/features/billing/subscription.dart')
          .readAsStringSync();
      expect(source, isNot(contains('/checkout')));
      expect(source, isNot(contains("postJson('/v1/me/subscriptions'")));
      expect(
        File('pubspec.yaml').readAsStringSync(),
        isNot(contains('in_app_purchase')),
      );
    });

    testWidgets('shows the plan, its payment, what waits and the extras', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/subscriptions': (_) => {
          'subscribers': [
            subscriber(
              current: sub('s1', payment: paid),
              pending: sub(
                's2',
                status: 'PENDING_PAYMENT',
                plan: 'Agent Plus',
                amount: '120.00',
                instructions: 'Pay into the account on the invoice.',
              ),
              extras: [
                sub(
                  's3',
                  plan: 'Trade Basic',
                  category: 'DIRECTORY',
                  quantity: 2,
                  unit: 'person',
                  period: 'MONTHLY',
                ),
              ],
              history: [sub('s0', status: 'EXPIRED', plan: 'Old plan')],
            ),
          ],
        },
        'GET /v1/me/package': (_) => {
          'account': {'kind': 'DIRECT_OWNER', 'id': 'u1', 'name': 'Tendai'},
          'markets': [
            {
              'market': {'code': 'ZW', 'name': 'Zimbabwe'},
              'package': {'code': 'OWNER_3', 'name': 'Owner 3'},
              'limit': 3,
              'used': 3,
              'at_limit': true,
              'over_limit': false,
              'message': 'You have used all 3 listings of your package.',
            },
          ],
        },
      });
      await pumpInApp(
        tester,
        test,
        const SubscriptionScreen(),
        size: const Size(390, 4200),
      );
      await settle(tester);
      expect(find.text('Agent Starter'), findsOneWidget);
      expect(find.text('Active'), findsWidgets);
      // The running plan and the earlier one.
      expect(find.text('Quarterly · USD 72.00'), findsNWidgets(2));
      expect(find.text('3 of 10 active listings used'), findsOneWidget);
      expect(find.byKey(const Key('subscription-payment-s1')), findsOneWidget);
      expect(find.textContaining('reference BANK-778'), findsOneWidget);
      expect(find.textContaining('recorded by our team'), findsOneWidget);

      expect(find.text('Agent Plus'), findsOneWidget);
      expect(find.text('Waiting for payment'), findsWidgets);
      expect(find.text('Pay into the account on the invoice.'), findsOneWidget);
      // Extras, by category, with their quantity.
      expect(find.text('Directory profiles'), findsOneWidget);
      expect(find.text('Monthly · 2 × person · USD 72.00'), findsOneWidget);
      expect(find.text('Old plan'), findsOneWidget);
      // The direct owner's package.
      expect(find.text('Owner 3 (Zimbabwe)'), findsOneWidget);
      expect(find.text('3 of 3 listings'), findsOneWidget);

      // Paying and choosing are on the website, and it says so.
      expect(find.byKey(const Key('payment-on-website')), findsOneWidget);
      await tester.tap(find.byKey(const Key('subscription-pay-s2')));
      await settle(tester);
      expect(
        test.opened.single.toString(),
        'https://rightproperty365.com/account/subscription',
      );
      expect(sent(test, 'POST', '/v1/me/subscriptions/s2/checkout'), isEmpty);
      // No renew button before renewal opens.
      expect(find.byKey(const Key('subscription-renew-s1')), findsNothing);
    });

    testWidgets('withdraws a waiting request after asking', (tester) async {
      final test = TestServices();
      var cancelled = false;
      serve(test, {
        'GET /v1/me/subscriptions': (_) => {
          'subscribers': [
            subscriber(
              pending: cancelled ? null : sub('s2', status: 'PENDING_PAYMENT'),
            ),
          ],
        },
        'GET /v1/me/package': (_) => failure(403, 'FORBIDDEN'),
        'POST /v1/me/subscriptions/s2/cancel': (_) {
          cancelled = true;
          return {'subscription': sub('s2', status: 'CANCELLED')};
        },
      });
      await pumpInApp(tester, test, const SubscriptionScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('subscription-cancel-s2')));
      await settle(tester);
      expect(find.textContaining('Invoice INV-s2'), findsWidgets);
      // "Keep it" changes nothing.
      await tester.tap(find.text('Keep it'));
      await settle(tester);
      expect(sent(test, 'POST', '/v1/me/subscriptions/s2/cancel'), isEmpty);

      await tester.tap(find.byKey(const Key('subscription-cancel-s2')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('subscription-cancel-confirm')));
      await settle(tester);
      expect(
        sent(test, 'POST', '/v1/me/subscriptions/s2/cancel'),
        hasLength(1),
      );
      expect(
        find.text('The request was withdrawn. Nothing is owed for it.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('subscription-pending-s2')), findsNothing);
      expect(find.text('No plan yet, and none asked for.'), findsOneWidget);
    });

    testWidgets('renews when renewal is open, and explains a refusal', (
      tester,
    ) async {
      final test = TestServices();
      var refuse = true;
      var renewed = false;
      serve(test, {
        'GET /v1/me/subscriptions': (_) => {
          'subscribers': [
            subscriber(
              current: sub('s1', payment: paid),
              canRenew: !renewed,
              pending: renewed ? sub('s9', status: 'PENDING_PAYMENT') : null,
            ),
          ],
        },
        'GET /v1/me/package': (_) => failure(403, 'FORBIDDEN'),
        'POST /v1/me/subscriptions/s1/renew': (_) {
          if (refuse) return failure(409, 'SUBSCRIPTION_PENDING_EXISTS');
          renewed = true;
          return {'subscription': sub('s9', status: 'PENDING_PAYMENT')};
        },
      });
      await pumpInApp(
        tester,
        test,
        const SubscriptionScreen(),
        size: const Size(390, 3200),
      );
      await settle(tester);
      Future<void> renew() async {
        await tester.tap(find.byKey(const Key('subscription-renew-s1')));
        await settle(tester);
        // The dialog says where payment happens.
        expect(find.textContaining('Payment is on the website'), findsWidgets);
        await tester.tap(find.byKey(const Key('subscription-renew-confirm')));
        await settle(tester);
      }

      await renew();
      expect(
        find.textContaining('already a request waiting for payment'),
        findsOneWidget,
      );
      refuse = false;
      await renew();
      expect(
        find.textContaining('Your renewal invoice has been raised'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('subscription-pending-s9')), findsOneWidget);
      expect(find.byKey(const Key('subscription-renew-s1')), findsNothing);
      final body = sent(
        test,
        'POST',
        '/v1/me/subscriptions/s1/renew',
      ).last.body;
      expect(body, '{}');
    });

    testWidgets('says so with no subscription, and fits at 200% text', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/subscriptions': (_) => {'subscribers': <Object>[]},
        'GET /v1/me/package': (_) => failure(403, 'FORBIDDEN'),
      });
      await pumpInApp(
        tester,
        test,
        const SubscriptionScreen(),
        textScale: 2,
        size: const Size(360, 3000),
      );
      await settle(tester);
      expect(find.byKey(const Key('subscription-none')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('subscription-website')));
      await settle(tester);
      expect(test.opened, hasLength(1));
    });
  });

  group('the price list', () {
    test('groups the plans as the schedule does, and lists every price', () {
      final list = PriceList.fromJson(pricing);
      expect(list.byCategory.map((g) => g.category), [
        'LISTINGS',
        'DIRECTORY',
        'CHECK',
      ]);
      expect(list.paymentNote, contains('bank transfer'));
      final founding = list.plans.firstWhere((p) => p.id == 'p1');
      expect(planPriceLines(founding), [
        'USD 9.00 per property, monthly',
        'USD 24.00 per property, quarterly',
      ]);
    });

    testWidgets('a guest sees the public list and is sent to the website', (
      tester,
    ) async {
      final test = TestServices();
      serve(test, {'GET /v1/pricing': (_) => pricing});
      await pumpInApp(
        tester,
        test,
        const PricingScreen(),
        size: const Size(390, 4000),
      );
      await settle(tester);
      expect(find.text('Listings'), findsOneWidget);
      expect(find.text('Directory profiles'), findsOneWidget);
      expect(find.text('Checks and verification'), findsOneWidget);
      expect(find.text('Founding Agent'), findsOneWidget);
      expect(find.text('USD 24.00 per property, quarterly'), findsOneWidget);
      expect(find.text('Offer ends 30 Dec 2026'), findsOneWidget);
      expect(find.text('Verified badge'), findsNWidgets(3));
      expect(find.byKey(const Key('payment-on-website')), findsOneWidget);
      expect(sent(test, 'GET', '/v1/me/subscription-plans'), isEmpty);

      await tester.tap(find.byKey(const Key('pricing-website')));
      await settle(tester);
      expect(
        test.opened.single.toString(),
        'https://rightproperty365.com/pricing',
      );
    });

    testWidgets('says so when the list is empty', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/pricing': (_) => {'packages': <Object>[], 'payment_note': ''},
      });
      await pumpInApp(tester, test, const PricingScreen());
      await settle(tester);
      expect(find.byKey(const Key('pricing-empty')), findsOneWidget);
    });
  });

  test(
    'website and notification links open the subscription and prices',
    () async {
      final test = TestServices();
      Future<String?> to(String link) async =>
          switch (await resolveNotificationLink(link, test.services)) {
            InApp(:final location) => location,
            _ => null,
          };
      expect(await to('/account/subscription'), Routes.subscription);
      expect(await to('/account/subscriptions/abc'), Routes.subscription);
      expect(await to('/pricing'), Routes.pricing);
      expect(await to('/pricing/zw'), Routes.pricing);
      expect(await to('/account/invoices'), Routes.invoices);
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:path="/pricing"'));
      expect(manifest, contains('android:pathPrefix="/pricing/"'));
    },
  );
}
