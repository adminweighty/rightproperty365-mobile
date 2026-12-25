import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/features/admin/billing/payments_screen.dart';
import 'package:rightproperty365/features/admin/billing/subscriptions_data.dart';
import 'package:rightproperty365/features/admin/billing/subscriptions_screens.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';

import 'admin_pages_support.dart';
import 'support.dart' show TestServices;
import 'work_test.dart' show bodyOf, failure, settle;

Map<String, dynamic> subJson({
  String id = 's-1',
  String status = 'PENDING_PAYMENT',
  Map<String, dynamic> extra = const {},
}) => {
  'id': id,
  'invoice_number': 'RPS-2026-000123',
  'plan_id': 'p-1',
  'plan_name': 'Agent Pro',
  'period': 'QUARTERLY',
  'status': status,
  'subscriber': {'kind': 'INDIVIDUAL', 'id': 'u-1', 'name': 'Tariro Moyo'},
  'organisation_id': null,
  'requested_by': {'id': 'u-1', 'name': 'Tariro Moyo'},
  'market_code': 'ZW',
  'currency_code': 'USD',
  'amount': '1030.00',
  'renewal_of': null,
  'starts_at': null,
  'ends_at': null,
  'activated_at': null,
  'renewal_opens_at': null,
  'payment': null,
  'rejected_at': null,
  'rejection_reason': null,
  'cancelled_at': null,
  'cancel_reason': null,
  'cancelled_by': null,
  'refund_due': false,
  'refund_note': null,
  'expired_at': null,
  'created_at': '2026-11-16T10:00:00Z',
  'updated_at': '2026-11-16T10:00:00Z',
  ...extra,
};

Map<String, dynamic> detailJson({
  String status = 'PENDING_PAYMENT',
  Map<String, dynamic> extra = const {},
  List<Map<String, dynamic>> events = const [],
  Map<String, dynamic> usage = const {
    'active_listings': 3,
    'max_active_listings': 10,
    'limit_enforced': true,
    'package_code': 'PRO',
  },
}) => {
  'subscription': subJson(status: status, extra: extra),
  'events': events,
  'usage': usage,
};

Map<String, dynamic> paymentJson({
  String id = 'pay-1',
  String status = 'SUCCEEDED',
  String amount = '1030.00',
  String refunded = '0.00',
  String? paid,
  List<Map<String, dynamic>> refunds = const [],
  Map<String, dynamic> extra = const {},
}) => {
  'id': id,
  'subscription_id': 's-1',
  'invoice_number': 'RPS-2026-000123',
  'provider': 'fake',
  'status': status,
  'amount': amount,
  'currency_code': 'USD',
  'refunded_amount': refunded,
  'hosted_url': null,
  'expires_at': null,
  'created_at': '2026-11-16T10:00:00Z',
  'succeeded_at': '2026-11-16T10:05:00Z',
  'failed_at': null,
  'expired_at': null,
  'refunded_at': null,
  'subscriber': {'kind': 'ORGANISATION', 'id': 'o-1', 'name': 'Sample Estates'},
  'market_code': 'ZW',
  'provider_ref': 'chk_1',
  'payment_ref': 'pi_1',
  'paid_amount': paid,
  'paid_currency_code': paid == null ? null : 'USD',
  'review_reason': null,
  'failure_reason': null,
  'opened_by': {'id': 'u-1', 'name': 'Tariro Moyo'},
  'refunds': refunds,
  ...extra,
};

Map<String, dynamic> refundJson({
  String id = 'r-1',
  String amount = '30.00',
  String status = 'PENDING',
}) => {
  'id': id,
  'amount': amount,
  'currency_code': 'USD',
  'reason': 'Asked to stop',
  'status': status,
  'provider_refund_ref': null,
  'requested_by': {'id': 'admin-1', 'name': 'Nyasha Admin'},
  'created_at': '2026-11-17T10:00:00Z',
  'completed_at': null,
  'failure_reason': status == 'FAILED' ? 'Card closed' : null,
};

Map<String, dynamic> page(List<Map<String, dynamic>> items, {int total = 0}) =>
    {
      'items': items,
      'page': 1,
      'page_size': 20,
      'total': total == 0 ? items.length : total,
    };

const _sub = '/v1/admin/subscriptions/s-1';

String today() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

Future<void> openDetail(
  WidgetTester tester,
  TestServices test, {
  double textScale = 1,
}) => pumpAdmin(
  tester,
  test,
  const AdminSubscriptionScreen(id: 's-1'),
  textScale: textScale,
);

void main() {
  setUp(forgetAdminCountries);

  group('models', () {
    test('read a full subscription detail', () {
      final d = SubscriptionDetail.fromJson(
        detailJson(
          status: 'ACTIVE',
          extra: {
            'starts_at': '2999-01-01T00:00:00Z',
            'payment': {
              'reference': 'BANK-1',
              'amount': '1030.00',
              'received_on': '2026-11-16',
              'note': 'Paid early',
              'recorded_by_name': 'Gateway',
              'recorded_by': 'GATEWAY',
              'provider': 'fake',
            },
            'online_payment_available': true,
            'refund_due': true,
          },
          events: [
            {
              'id': 'e-1',
              'action': 'REQUESTED',
              'actor_type': 'SUBSCRIBER',
              'actor_name': 'Tariro Moyo',
              'note': '',
              'at': '2026-11-16T10:00:00Z',
            },
            {'id': 'e-2', 'action': 'SOMETHING_NEW'},
          ],
        ),
      );
      final s = d.subscription;
      expect(s.invoiceNumber, 'RPS-2026-000123');
      expect(s.amountText, 'USD 1,030.00');
      expect(s.periodLabel, 'Quarterly');
      expect(s.shownStatus(), ('Paid, starts later', Tone.info));
      expect(s.payment!.byGateway, isTrue);
      expect(s.payment!.note, 'Paid early');
      expect(s.onlinePaymentAvailable, isTrue);
      expect(s.refundDue, isTrue);
      expect(s.subscriber.isOrganisation, isFalse);
      expect(d.events.first.label, 'Requested');
      expect(d.events.last.label, 'Something new');
      expect(d.usage.maxActiveListings, 10);
      expect(d.usage.packageCode, 'PRO');
    });

    test('fill in what is missing', () {
      final d = SubscriptionDetail.fromJson({});
      expect(d.subscription.id, '');
      expect(d.subscription.amount, '0.00');
      expect(d.subscription.subscriber.kind, 'INDIVIDUAL');
      expect(d.subscription.requestedBy.id, isNull);
      expect(d.subscription.payment, isNull);
      expect(d.subscription.shownStatus(), ('', Tone.neutral));
      expect(d.events, isEmpty);
      expect(d.usage.activeListings, 0);
      expect(d.usage.maxActiveListings, isNull);
      expect(d.usage.limitEnforced, isFalse);
      final p = AdminPaymentView.fromJson({});
      expect(p.refundedAmount, '0.00');
      expect(p.openedBy, isNull);
      expect(p.refunds, isEmpty);
      expect(p.shownStatus, ('Unknown', Tone.neutral));
      expect(RefundView.fromJson({}).shownStatus.$1, 'Unknown');
      final r = RefundResult.fromJson({});
      expect(r.refund.amount, '0.00');
      expect(r.subscription.status, '');
    });

    test('status words and what is left to refund', () {
      expect(Subscription.fromJson(subJson(status: 'EXPIRED')).shownStatus(), (
        'Ended',
        Tone.neutral,
      ));
      expect(Subscription.fromJson(subJson(status: 'WEIRD')).shownStatus(), (
        'WEIRD',
        Tone.neutral,
      ));
      final p = AdminPaymentView.fromJson(
        paymentJson(
          status: 'PARTIALLY_REFUNDED',
          refunded: '100.00',
          paid: '1050.00',
          refunds: [
            refundJson(),
            refundJson(id: 'r-2', status: 'SUCCEEDED'),
          ],
        ),
      );
      expect(p.shownStatus, ('Partly refunded (USD 100.00)', Tone.info));
      // 1050.00 paid − 100.00 refunded − 30.00 waiting.
      expect(p.refundableMinor, BigInt.from(92000));
      expect(p.refunds.first.shownStatus.$1, 'Waiting for the provider');
      expect(
        AdminPaymentView.fromJson(paymentJson(status: 'ODD_ONE')).shownStatus,
        ('Odd one', Tone.neutral),
      );
      expect(providerLabel('fake'), 'Test gateway (fake)');
      expect(providerLabel('stripe'), 'stripe');
      expect(kindText('ORGANISATION'), '(organisation)');
    });
  });

  group('the subscription list', () {
    testWidgets('lists the requests waiting for payment', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/subscriptions': (_) => page([
          subJson(
            extra: {
              'refund_due': true,
              'starts_at': '2026-12-01',
              'ends_at': '2027-03-01',
            },
          ),
          subJson(id: 's-2', status: 'ACTIVE', extra: {'founding': true}),
        ]),
        'GET /v1/admin/subscription-plans': (_) => {
          'plans': [
            {'id': 'p-1', 'name': 'Agent Pro', 'status': 'ACTIVE'},
            {'id': 'p-2', 'name': 'Old plan', 'status': 'RETIRED'},
          ],
        },
      });
      await pumpAdmin(tester, test, const AdminSubscriptionsScreen());

      final get = sent(test, 'GET', '/v1/admin/subscriptions').single;
      expect(get.url.queryParameters, {
        'status': 'PENDING_PAYMENT',
        'page': '1',
        'page_size': '20',
      });
      expect(find.text('2 subscriptions'), findsOneWidget);
      expect(find.byKey(const Key('subscription-s-1')), findsOneWidget);
      expect(find.text('Refund due'), findsOneWidget);
      expect(find.text('Founding price'), findsOneWidget);
      expect(find.text('Tariro Moyo (person)'), findsNWidgets(2));
      expect(
        find.text('Agent Pro · Quarterly · USD 1,030.00 · Zimbabwe'),
        findsNWidgets(2),
      );
      expect(
        find.text('Requested 16 Nov 2026 · 1 Dec 2026 to 1 Mar 2027'),
        findsOneWidget,
      );

      await tapShown(tester, find.byKey(const Key('subscription-plan')));
      expect(find.text('Old plan (retired)'), findsOneWidget);
      await tester.tap(find.text('Agent Pro').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('subscription-filter')));
      expect(
        sent(test, 'GET', '/v1/admin/subscriptions').last.url.queryParameters,
        containsPair('plan_id', 'p-1'),
      );

      await tapShown(tester, find.byKey(const Key('open-subscription-s-1')));
      expect(find.byType(AdminSubscriptionScreen), findsOneWidget);
    });

    testWidgets('sends the filters and clears them', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/subscriptions': (req) =>
            req.url.queryParameters['q'] == 'nobody'
            ? page(const [])
            : page([subJson()], total: 45),
        'GET /v1/admin/subscription-plans': (_) =>
            failure(500, 'INTERNAL_ERROR'),
      });
      await pumpAdmin(tester, test, const AdminSubscriptionsScreen());
      expect(find.text('45 subscriptions · page 1 of 3'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/subscriptions',
        ).last.url.queryParameters['page'],
        '2',
      );

      await tapShown(tester, find.byKey(const Key('subscription-status-all')));
      expect(
        sent(test, 'GET', '/v1/admin/subscriptions').last.url.queryParameters,
        {'page': '1', 'page_size': '20'},
      );

      await tester.enterText(
        find.byKey(const Key('subscription-search')),
        'nobody',
      );
      await tapShown(tester, find.byKey(const Key('subscription-period')));
      await tester.tap(find.text('Yearly').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('subscription-country')));
      await tester.tap(find.text('Zimbabwe').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('subscription-kind')));
      await tester.tap(find.text('Organisations').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('subscription-filter')));
      expect(
        sent(test, 'GET', '/v1/admin/subscriptions').last.url.queryParameters,
        {
          'q': 'nobody',
          'period': 'YEARLY',
          'market': 'ZW',
          'subscriber_kind': 'ORGANISATION',
          'page': '1',
          'page_size': '20',
        },
      );
      expect(find.text('No subscriptions match those filters'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('subscription-clear')));
      expect(
        sent(test, 'GET', '/v1/admin/subscriptions').last.url.queryParameters,
        {'page': '1', 'page_size': '20'},
      );
      expect(find.byKey(const Key('subscription-clear')), findsNothing);
    });

    testWidgets('says when nothing is there, and retries a failure', (
      tester,
    ) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/subscriptions': (_) =>
            fail ? failure(500, 'INTERNAL_ERROR') : page(const []),
      });
      await pumpAdmin(tester, test, const AdminSubscriptionsScreen());
      expect(find.text('API says INTERNAL_ERROR'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Nothing is waiting for payment'), findsOneWidget);
      await tapShown(
        tester,
        find.byKey(const Key('subscription-status-ACTIVE')),
      );
      expect(find.text('No subscriptions here'), findsOneWidget);
    });

    testWidgets('opens online payments and plans', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/subscriptions': (_) => page(const []),
        'GET /v1/admin/payments': (_) => page(const []),
      });
      await pumpAdmin(tester, test, const AdminSubscriptionsScreen());
      await tapShown(tester, find.byKey(const Key('open-payments')));
      expect(find.byType(AdminPaymentsScreen), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('open-subscriptions')));
      expect(
        find.byType(AdminSubscriptionsScreen, skipOffstage: false),
        findsNWidgets(2),
      );
    });

    testWidgets('is closed to administrators without the role', (tester) async {
      final test = await adminSignedIn(const {}, roles: ['MODERATOR']);
      await pumpAdmin(tester, test, const AdminSubscriptionsScreen());
      expect(
        find.text('You do not have access to the subscriptions'),
        findsOneWidget,
      );
      expect(
        find.text(
          'It is for Super Administrators, Finance Administrators, '
          'Platform Administrators and Support.',
        ),
        findsOneWidget,
      );
      expect(
        test.workRequests.where((r) => r.url.path.contains('subscr')),
        isEmpty,
      );

      await pumpAdmin(tester, test, const AdminSubscriptionScreen(id: 's-1'));
      expect(
        find.text('You do not have access to the subscriptions'),
        findsOneWidget,
      );
      await pumpAdmin(tester, test, const AdminPaymentsScreen());
      expect(
        find.text('You do not have access to the online payments'),
        findsOneWidget,
      );
    });
  });

  group('API 0.70.0', () {
    test('periods, quantity and the offer that ended', () {
      expect(periodLabels.keys, [
        'ONE_OFF',
        'WEEKLY',
        'FORTNIGHTLY',
        'MONTHLY',
        'TWO_MONTHS',
        'QUARTERLY',
        'YEARLY',
      ]);
      expect(periodLengths.keys, periodLabels.keys);
      expect(periodLabelOf('TWO_MONTHS'), 'Every 2 months');
      expect(periodLabelOf('SIX_MONTHLY'), isNot(contains('_')));
      expect(actionMessage['PLAN_OFFER_ENDED'], contains('has ended'));

      final flat = Subscription.fromJson(subJson());
      expect(flat.quantity, 1);
      expect(flat.quantityText, isNull);
      expect(flat.planText, 'Agent Pro');
      final perUnit = Subscription.fromJson(
        subJson(
          extra: const {
            'period': 'MONTHLY',
            'quantity': 3,
            'unit_label': 'property',
            'category': 'LISTINGS',
          },
        ),
      );
      expect(perUnit.periodLabel, 'Monthly');
      expect(perUnit.quantityText, '3 (priced per property)');
      expect(perUnit.planText, 'Agent Pro × 3');
      expect(perUnit.category, 'LISTINGS');
    });

    testWidgets('a subscription priced per unit shows its quantity', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(
          extra: const {
            'period': 'FORTNIGHTLY',
            'quantity': 4,
            'unit_label': 'room',
            'category': 'HOSTING',
          },
        ),
        'GET $_sub/payments': (_) => {'payments': <Object>[]},
      });
      await pumpAdmin(tester, test, const AdminSubscriptionScreen(id: 's-1'));
      expect(find.text('4 (priced per room)'), findsOneWidget);
      expect(find.text('Hosts, venues and developments'), findsOneWidget);
      expect(find.text('Fortnightly (2 weeks)'), findsOneWidget);
    });

    testWidgets('a Platform Administrator records payments', (tester) async {
      final test = await adminSignedIn(
        {
          'GET $_sub': (_) => detailJson(),
          'GET $_sub/payments': (_) => {'payments': <Object>[]},
        },
        roles: ['PLATFORM_ADMIN'],
      );
      await pumpAdmin(tester, test, const AdminSubscriptionScreen(id: 's-1'));
      expect(find.byKey(const Key('reject')), findsOneWidget);
    });
  });

  group('a subscription', () {
    testWidgets('shows its details, usage and history', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(
          status: 'CANCELLED',
          extra: {
            'renewal_of': 's-0',
            'activated_at': '2026-11-16T11:00:00Z',
            'starts_at': '2026-11-16',
            'ends_at': '2027-02-16',
            'renewal_opens_at': '2027-01-17',
            'expired_at': '2027-02-16T00:00:00Z',
            'rejected_at': '2026-11-16T12:00:00Z',
            'rejection_reason': 'Wrong plan',
            'cancelled_at': '2026-11-17T12:00:00Z',
            'cancel_reason': 'Left the trade',
            'cancelled_by': 'ADMIN',
            'refund_due': true,
            'founding': true,
            'refund_note': 'Pay back half',
            'payment': {
              'reference': 'BANK-1',
              'amount': '1030.00',
              'received_on': '2026-11-16',
              'note': 'Paid early',
              'recorded_by_name': 'Payment provider',
              'recorded_by': 'GATEWAY',
            },
          },
          events: [
            {
              'id': 'e-1',
              'action': 'PAYMENT_RECORDED',
              'actor_type': 'ADMIN',
              'actor_name': 'Nyasha Admin',
              'note': 'Bank transfer',
              'at': '2026-11-16T10:00:00Z',
            },
          ],
          usage: {
            'active_listings': 4,
            'max_active_listings': null,
            'limit_enforced': false,
          },
        ),
        'GET $_sub/payments': (_) => failure(404, 'ONLINE_PAYMENT_NOT_OFFERED'),
      });
      await openDetail(tester, test);

      expect(find.text('Invoice RPS-2026-000123'), findsOneWidget);
      expect(find.text('Cancelled'), findsWidgets);
      expect(find.text('Renewal'), findsOneWidget);
      expect(
        find.text('Agent Pro for Tariro Moyo · USD 1,030.00'),
        findsOneWidget,
      );
      expect(find.text('Quarterly (3 months)'), findsOneWidget);
      expect(find.text('ZW · USD'), findsOneWidget);
      expect(find.textContaining('Left the trade'), findsOneWidget);
      expect(find.textContaining(' by an administrator'), findsOneWidget);
      expect(find.textContaining('Wrong plan'), findsOneWidget);
      expect(find.textContaining('A refund is due.'), findsOneWidget);
      expect(find.textContaining('Pay back half'), findsOneWidget);
      expect(
        find.textContaining("Confirmed by the payment provider's signed"),
        findsOneWidget,
      );
      expect(find.text('Paid early'), findsOneWidget);
      expect(find.byKey(const Key('online-payments')), findsNothing);
      expect(find.textContaining('(founding price)'), findsOneWidget);
      expect(find.text('active listings (no limit)'), findsOneWidget);
      expect(
        find.text('The limit is shown only. It is not enforced yet.'),
        findsOneWidget,
      );
      expect(find.text('Payment recorded'), findsWidgets);
      expect(find.textContaining('Nyasha Admin · '), findsOneWidget);
      expect(find.text('Bank transfer'), findsOneWidget);
      // Neither active nor waiting: no actions.
      expect(find.byKey(const Key('reject')), findsNothing);
      expect(find.byKey(const Key('cancel')), findsNothing);
      expect(find.byKey(const Key('renewal-invoice')), findsNothing);

      await tapShown(tester, find.byKey(const Key('open-previous')));
      expect(
        find.byType(AdminSubscriptionScreen, skipOffstage: false),
        findsNWidgets(2),
      );
    });

    testWidgets('links people for those who may read accounts', (tester) async {
      final test = await adminSignedIn(
        {
          'GET $_sub': (_) => detailJson(status: 'ACTIVE'),
          'GET $_sub/payments': (_) => {'payments': []},
        },
        roles: ['FINANCE_ADMIN'],
      );
      await openDetail(tester, test);
      expect(find.byKey(const Key('open-subscriber')), findsNothing);
      expect(find.byKey(const Key('open-requester')), findsNothing);
      expect(find.byKey(const Key('open-plan')), findsOneWidget);
      expect(find.text('of 10 active listings'), findsOneWidget);
      expect(
        find.text('The limit is enforced by the listing package PRO.'),
        findsOneWidget,
      );
      expect(find.text('Nothing recorded yet.'), findsOneWidget);
      expect(find.byKey(const Key('renewal-invoice')), findsOneWidget);
      expect(find.byKey(const Key('subscriber-invoices')), findsOneWidget);
      expect(find.byKey(const Key('reject')), findsNothing);
      expect(find.byKey(const Key('cancel')), findsOneWidget);
      expect(find.byKey(const Key('record-payment-card')), findsNothing);
    });

    testWidgets('hides the actions from support', (tester) async {
      final test = await adminSignedIn(
        {
          'GET $_sub': (_) => detailJson(),
          'GET $_sub/payments': (_) => {'payments': []},
        },
        roles: ['SUPPORT'],
      );
      await openDetail(tester, test);
      expect(find.byKey(const Key('open-subscriber')), findsOneWidget);
      expect(find.byKey(const Key('record-payment-card')), findsNothing);
      expect(find.byKey(const Key('reject')), findsNothing);
      expect(find.byKey(const Key('cancel')), findsNothing);
    });

    testWidgets('says when it is not found, and retries other failures', (
      tester,
    ) async {
      var code = 404;
      final test = await adminSignedIn({
        'GET $_sub': (_) => code == 200
            ? detailJson()
            : failure(code, code == 404 ? 'SUBSCRIPTION_NOT_FOUND' : 'BOOM'),
        'GET $_sub/payments': (_) => failure(500, 'BOOM'),
      });
      await openDetail(tester, test);
      expect(find.text('We could not find that subscription'), findsOneWidget);
      expect(find.text('Back to subscriptions'), findsOneWidget);

      code = 500;
      await pumpAdmin(
        tester,
        test,
        AdminSubscriptionScreen(key: UniqueKey(), id: 's-1'),
      );
      expect(find.text('API says BOOM'), findsOneWidget);
      code = 200;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Invoice RPS-2026-000123'), findsOneWidget);
      // The online payments failed on their own.
      expect(find.byKey(const Key('online-payments')), findsOneWidget);
      expect(find.text('API says BOOM'), findsOneWidget);
    });
  });

  group('record payment and activate', () {
    testWidgets('checks the form and sends the payment', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(extra: {'renewal_of': 's-0'}),
        'GET $_sub/payments': (_) => {'payments': []},
        'POST $_sub/approve': (_) => detailJson(status: 'ACTIVE'),
      });
      await openDetail(tester, test);
      expect(
        find.textContaining('(or when the current paid period ends'),
        findsOneWidget,
      );
      expect(find.text('Amount received (USD)'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('payment-amount')), '10');
      await tester.enterText(find.byKey(const Key('payment-note')), 'x' * 1001);
      await tapShown(tester, find.byKey(const Key('record-payment')));
      expect(
        find.text('Enter the bank reference or receipt number.'),
        findsOneWidget,
      );
      expect(
        find.text('The amount must be at least USD 1,030.00.'),
        findsOneWidget,
      );
      expect(find.text('Use 1000 characters or fewer.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('payment-amount')), '1,030');
      await tapShown(tester, find.byKey(const Key('record-payment')));
      expect(
        find.text('Enter the amount received, for example 30.00.'),
        findsOneWidget,
      );
      expect(sent(test, 'POST', '$_sub/approve'), isEmpty);

      await tester.enterText(
        find.byKey(const Key('payment-reference')),
        ' BANK-9 ',
      );
      await tester.enterText(find.byKey(const Key('payment-amount')), '1040.5');
      await tester.enterText(find.byKey(const Key('payment-note')), '  ');
      await tapShown(tester, find.byKey(const Key('record-payment')));
      expect(bodyOf(sent(test, 'POST', '$_sub/approve').single), {
        'payment_reference': 'BANK-9',
        'amount': '1040.5',
        'received_on': today(),
      });
      expect(
        find.text(
          'The payment was recorded and the subscription is active. The '
          'requester has been emailed.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('record-payment-card')), findsNothing);
    });

    Future<TestServices> failing(
      WidgetTester tester,
      http.Response answer,
    ) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(),
        'GET $_sub/payments': (_) => {'payments': []},
        'POST $_sub/approve': (_) => answer,
      });
      await openDetail(tester, test);
      await tester.enterText(
        find.byKey(const Key('payment-reference')),
        'BANK-9',
      );
      await tester.enterText(
        find.byKey(const Key('payment-note')),
        'Paid in cash',
      );
      await tapShown(tester, find.byKey(const Key('record-payment')));
      return test;
    }

    testWidgets('sends the note and reloads on a conflict', (tester) async {
      final test = await failing(
        tester,
        failure(409, 'SUBSCRIPTION_STATE_CONFLICT'),
      );
      expect(
        bodyOf(sent(test, 'POST', '$_sub/approve').single)['note'],
        'Paid in cash',
      );
      expect(
        find.text(
          'The subscription has changed since this page loaded. It has been '
          'loaded again.',
        ),
        findsOneWidget,
      );
      expect(sent(test, 'GET', _sub), hasLength(2));
    });

    testWidgets('shows an amount that is too low under the amount', (
      tester,
    ) async {
      await failing(tester, failure(422, 'PAYMENT_AMOUNT_TOO_LOW'));
      expect(
        find.text('The amount must be at least USD 1,030.00.'),
        findsOneWidget,
      );
    });

    testWidgets('shows field errors under their fields', (tester) async {
      await failing(
        tester,
        failure(
          400,
          'VALIDATION_FAILED',
          fields: {'received_on': 'must be a date'},
        ),
      );
      expect(find.text('Date received must be a date.'), findsOneWidget);
    });

    testWidgets('shows other errors in words', (tester) async {
      await failing(tester, failure(429, 'RATE_LIMITED'));
      expect(
        find.text(
          'That was a lot of changes at once. Please wait a minute and try '
          'again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Reference: trace-1'), findsOneWidget);
    });
  });

  group('reject and cancel', () {
    testWidgets('rejects with a refund due', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(),
        'GET $_sub/payments': (_) => {'payments': []},
        'POST $_sub/reject': (_) => detailJson(status: 'REJECTED'),
      });
      await openDetail(tester, test);
      await tapShown(tester, find.byKey(const Key('reject')));
      expect(find.text('Reject this request?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(
        find.text(
          'Write a reason of at least 3 characters. The requester is emailed '
          'it.',
        ),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Paid the wrong invoice',
      );
      await tester.tap(find.byKey(const Key('dialog-tick')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('dialog-note')),
        'Refund in full',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(bodyOf(sent(test, 'POST', '$_sub/reject').single), {
        'reason': 'Paid the wrong invoice',
        'refund_due': true,
        'refund_note': 'Refund in full',
      });
      expect(
        find.text('The request was rejected. The requester has been emailed.'),
        findsOneWidget,
      );
    });

    testWidgets('cancels an active one', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(status: 'ACTIVE'),
        'GET $_sub/payments': (_) => {'payments': []},
        'POST $_sub/cancel': (_) => detailJson(status: 'CANCELLED'),
      });
      await openDetail(tester, test);
      await tapShown(tester, find.byKey(const Key('cancel')));
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Breach of terms',
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(bodyOf(sent(test, 'POST', '$_sub/cancel').single), {
        'reason': 'Breach of terms',
        'refund_due': false,
      });
      expect(
        find.text(
          'The subscription was cancelled. The requester has been emailed.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows the API problems', (tester) async {
      var answer = failure(
        400,
        'VALIDATION_FAILED',
        fields: {'reason': 'is too short'},
      );
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(),
        'GET $_sub/payments': (_) => {'payments': []},
        'POST $_sub/cancel': (_) => answer,
      });
      await openDetail(tester, test);
      await tapShown(tester, find.byKey(const Key('cancel')));
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Stop');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Reason is too short.'), findsOneWidget);

      answer = failure(
        400,
        'VALIDATION_FAILED',
        fields: {'refund_note': 'is too long'},
      );
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('Refund note is too long.'), findsOneWidget);

      answer = failure(404, 'SUBSCRIPTION_NOT_FOUND');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.text('We could not find that subscription.'), findsOneWidget);

      answer = failure(409, 'SUBSCRIPTION_STATE_CONFLICT');
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await settle(tester);
      expect(find.byKey(const Key('dialog-confirm')), findsNothing);
      expect(
        find.text(
          'The subscription has changed since this page loaded. It has been '
          'loaded again.',
        ),
        findsOneWidget,
      );
      expect(sent(test, 'GET', _sub), hasLength(2));
    });
  });

  group('online payments and refunds', () {
    testWidgets('lists the payments and refunds part of one', (tester) async {
      var payments = [
        paymentJson(
          status: 'PARTIALLY_REFUNDED',
          refunded: '30.00',
          paid: '1050.00',
          refunds: [
            refundJson(status: 'SUCCEEDED'),
            refundJson(id: 'r-2', amount: '20.00'),
          ],
          extra: {'failure_reason': 'Card declined once'},
        ),
        paymentJson(
          id: 'pay-0',
          status: 'FAILED',
          extra: {'review_reason': 'Amount did not match'},
          refunds: [refundJson(id: 'r-0', status: 'FAILED')],
        ),
      ];
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(
          status: 'ACTIVE',
          extra: {'online_payment_available': true},
        ),
        'GET $_sub/payments': (_) => {'payments': payments},
        'POST $_sub/refund': (_) => {
          'refund': refundJson(id: 'r-3', amount: '100.00'),
          'payment': payments.first,
          'subscription': subJson(status: 'ACTIVE'),
        },
      });
      await openDetail(tester, test);

      expect(find.text('Partly refunded (USD 30.00)'), findsOneWidget);
      expect(find.text('Paid USD 1,050.00'), findsOneWidget);
      expect(find.text('Refunded USD 30.00'), findsOneWidget);
      expect(find.text('Test gateway (fake)'), findsNWidgets(2));
      expect(find.text('Payment ref: pi_1'), findsNWidgets(2));
      expect(find.text('Checkout ref: chk_1'), findsNWidgets(2));
      expect(find.text('Review: Amount did not match'), findsOneWidget);
      expect(find.text('Card declined once'), findsOneWidget);
      expect(find.text('Waiting for the provider'), findsOneWidget);
      expect(find.text('Card closed'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('refund')));
      expect(find.text('Refund this payment?'), findsOneWidget);
      // 1050.00 − 30.00 − 20.00 waiting.
      expect(
        find.textContaining('At most USD 1,000.00 can be'),
        findsOneWidget,
      );
      expect(find.textContaining('A full refund cancels'), findsOneWidget);
      expect(find.text('Yes, refund USD 1,000.00 in full'), findsOneWidget);

      Future<void> tryAmount(String amount, String error) async {
        await tester.enterText(find.byKey(const Key('refund-amount')), amount);
        await tester.tap(find.byKey(const Key('refund-confirm')));
        await settle(tester);
        expect(find.text(error), findsOneWidget, reason: amount);
      }

      await tryAmount('', 'Enter the amount to refund.');
      expect(
        find.text('Write a reason of at least 3 characters.'),
        findsOneWidget,
      );
      await tryAmount(
        '1,000',
        'Enter the amount without commas, with a full stop for the decimals, '
            'for example 30.00.',
      );
      await tryAmount(
        '10.555',
        'Enter an amount with at most two decimals, for example 30.00.',
      );
      await tryAmount('0', 'Enter an amount above zero.');
      await tryAmount(
        '1000.01',
        'The most that can be refunded is USD 1,000.00.',
      );

      await tester.enterText(find.byKey(const Key('refund-amount')), '1 00');
      expect(find.textContaining('After a partial refund'), findsOneWidget);
      expect(find.text('Yes, refund it'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('refund-reason')),
        ' x' * 501,
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(find.text('Use 1000 characters or fewer.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('refund-reason')),
        ' Goodwill ',
      );
      payments = [
        paymentJson(status: 'PARTIALLY_REFUNDED', refunded: '100.00'),
      ];
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);

      final post = sent(test, 'POST', '$_sub/refund').single;
      expect(bodyOf(post), {'amount': '100.00', 'reason': 'Goodwill'});
      expect(
        post.headers['Idempotency-Key'],
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4')),
      );
      expect(
        find.text(
          'A refund of USD 100.00 was sent to the payment provider. It '
          'confirms it by itself.',
        ),
        findsOneWidget,
      );
      expect(sent(test, 'GET', '$_sub/payments'), hasLength(2));
    });

    testWidgets('reuses the key on a retry and makes a new one on an edit', (
      tester,
    ) async {
      var answer = failure(502, 'PAYMENT_PROVIDER_ERROR');
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(status: 'ACTIVE'),
        'GET $_sub/payments': (_) => {
          'payments': [paymentJson()],
        },
        'POST $_sub/refund': (_) => answer,
      });
      await openDetail(tester, test);
      await tapShown(tester, find.byKey(const Key('refund')));
      await tester.enterText(
        find.byKey(const Key('refund-reason')),
        'Asked to stop',
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(
        find.text(
          'The payment provider could not be reached. Nothing was charged. '
          'Please try again later.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      var keys = [
        for (final r in sent(test, 'POST', '$_sub/refund'))
          r.headers['Idempotency-Key'],
      ];
      expect(keys, hasLength(2));
      expect(keys[0], keys[1]);
      expect(
        bodyOf(sent(test, 'POST', '$_sub/refund').first)['amount'],
        '1030.00',
      );

      await tester.enterText(
        find.byKey(const Key('refund-reason')),
        'Asked to stop now',
      );
      answer = failure(
        400,
        'VALIDATION_FAILED',
        fields: {'amount': 'must be positive'},
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      keys = [
        for (final r in sent(test, 'POST', '$_sub/refund'))
          r.headers['Idempotency-Key'],
      ];
      expect(keys[2], isNot(keys[1]));
      expect(find.text('Amount must be positive.'), findsOneWidget);

      answer = failure(
        400,
        'VALIDATION_FAILED',
        fields: {'reason': 'is not allowed'},
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(find.text('Reason is not allowed.'), findsOneWidget);

      answer = failure(400, 'SOMETHING_ELSE');
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(find.text('API says SOMETHING_ELSE'), findsOneWidget);

      answer = failure(422, 'REFUND_EXCEEDS_PAYMENT');
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(find.byKey(const Key('refund-confirm')), findsNothing);
      expect(
        find.text(
          'That is more than what is left to refund. The payments have been '
          'loaded again.',
        ),
        findsOneWidget,
      );

      await tapShown(tester, find.byKey(const Key('refund')));
      await tester.tap(find.byKey(const Key('refund-cancel')));
      await settle(tester);
      expect(find.byKey(const Key('refund-confirm')), findsNothing);
    });

    testWidgets('says a full refund cancelled the subscription', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(status: 'ACTIVE'),
        'GET $_sub/payments': (_) => {
          'payments': [paymentJson()],
        },
        'POST $_sub/refund': (_) => {
          'refund': refundJson(amount: '1030.00', status: 'SUCCEEDED'),
          'payment': paymentJson(status: 'REFUNDED', refunded: '1030.00'),
          'subscription': subJson(status: 'CANCELLED'),
        },
      });
      await openDetail(tester, test);
      await tapShown(tester, find.byKey(const Key('refund')));
      await tester.enterText(
        find.byKey(const Key('refund-reason')),
        'Asked to stop',
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(
        find.text(
          'USD 1,030.00 was refunded in full. The subscription is cancelled '
          'and the subscriber has been emailed.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('refunds a payment under review', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(),
        'GET $_sub/payments': (_) => {
          'payments': [paymentJson(status: 'REVIEW', paid: '20.00')],
        },
        'POST $_sub/refund': (_) => {
          'refund': refundJson(amount: '20.00', status: 'SUCCEEDED'),
          'payment': paymentJson(status: 'REFUNDED'),
          'subscription': subJson(),
        },
      });
      await openDetail(tester, test);
      await tapShown(tester, find.byKey(const Key('refund')));
      expect(find.text('Refund the payment under review?'), findsOneWidget);
      expect(
        find.textContaining('This payment is under review'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('refund-reason')),
        'Wrong amount',
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(find.text('USD 20.00 was refunded.'), findsOneWidget);
    });

    testWidgets('closes on no gateway payment', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(status: 'ACTIVE'),
        'GET $_sub/payments': (_) => {
          'payments': [paymentJson()],
        },
        'POST $_sub/refund': (_) => failure(409, 'NO_GATEWAY_PAYMENT'),
      });
      await openDetail(tester, test);
      await tapShown(tester, find.byKey(const Key('refund')));
      await tester.enterText(
        find.byKey(const Key('refund-reason')),
        'Asked to stop',
      );
      await tester.tap(find.byKey(const Key('refund-confirm')));
      await settle(tester);
      expect(
        find.textContaining('There is no paid online payment'),
        findsOneWidget,
      );
    });

    testWidgets('says nothing is left, and hides refunds from support', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(status: 'ACTIVE'),
        'GET $_sub/payments': (_) => {
          'payments': [
            paymentJson(status: 'REFUNDED', refunded: '1030.00'),
            paymentJson(id: 'pay-0', status: 'OPEN'),
          ],
        },
      });
      await openDetail(tester, test);
      expect(
        find.textContaining('Nothing is left to refund online.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('refund')), findsNothing);

      final support = await adminSignedIn(
        {
          'GET $_sub': (_) => detailJson(status: 'ACTIVE'),
          'GET $_sub/payments': (_) => {
            'payments': [paymentJson()],
          },
        },
        roles: ['SUPPORT'],
      );
      await openDetail(tester, support);
      expect(find.byKey(const Key('online-payments')), findsOneWidget);
      expect(find.byKey(const Key('refund')), findsNothing);
      expect(
        find.textContaining('Nothing is left to refund online.'),
        findsNothing,
      );
    });

    testWidgets('works with twice the text size', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(
          extra: {
            'payment': {
              'reference': 'BANK-1',
              'amount': '1030.00',
              'received_on': '2026-11-16',
              'recorded_by_name': 'Nyasha Admin',
              'recorded_by': 'ADMIN',
            },
          },
        ),
        'GET $_sub/payments': (_) => {
          'payments': [paymentJson()],
        },
      });
      await openDetail(tester, test, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Invoice RPS-2026-000123'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('refund')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tapShown(tester, find.byKey(const Key('refund')));
      expect(tester.takeException(), isNull);
    });
  });

  group('links from a subscription', () {
    testWidgets('open the subscriber, plan and invoices', (tester) async {
      final test = await adminSignedIn({
        'GET $_sub': (_) => detailJson(status: 'EXPIRED'),
        'GET $_sub/payments': (_) => {'payments': []},
      });
      await openDetail(tester, test);
      for (final key in [
        'open-subscriber',
        'open-requester',
        'open-plan',
        'renewal-invoice',
        'subscriber-invoices',
      ]) {
        await tapShown(tester, find.byKey(Key(key)));
        expect(find.byKey(Key(key)), findsNothing, reason: key);
        await tester.pageBack();
        await settle(tester);
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
    });
  });

  group('online payments page', () {
    testWidgets('lists, filters and opens payments', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/payments': (req) =>
              req.url.queryParameters['q'] == 'none'
              ? page(const [])
              : page([
                  paymentJson(
                    status: 'REVIEW',
                    paid: '1000.00',
                    refunded: '5.00',
                    extra: {
                      'review_reason': 'Paid too little',
                      'payment_ref': null,
                    },
                  ),
                  paymentJson(id: 'pay-2', status: 'SUCCEEDED'),
                ]),
          'GET $_sub': (_) => detailJson(),
          'GET $_sub/payments': (_) => {'payments': []},
        },
        roles: ['FINANCE_ADMIN'],
      );
      await pumpAdmin(tester, test, const AdminPaymentsScreen());
      expect(
        sent(test, 'GET', '/v1/admin/payments').single.url.queryParameters,
        {'page': '1', 'page_size': '20'},
      );
      expect(find.text('2 payments'), findsOneWidget);
      expect(find.text('Needs review'), findsWidgets);
      expect(
        find.text(
          'USD 1,030.00 · paid USD 1,000.00 · refunded USD 5.00 · '
          'Test gateway (fake)',
        ),
        findsOneWidget,
      );
      expect(find.text('Review: Paid too little'), findsOneWidget);
      expect(find.textContaining('· chk_1'), findsOneWidget);
      expect(find.textContaining('· pi_1'), findsOneWidget);
      expect(find.text('Sample Estates (organisation)'), findsNWidgets(2));

      await tapShown(tester, find.byKey(const Key('payments-csv')));
      expect(test.opened.last.path, '/admin/payments');

      await tapShown(tester, find.byKey(const Key('payment-status-REVIEW')));
      expect(
        sent(test, 'GET', '/v1/admin/payments').last.url.queryParameters,
        containsPair('status', 'REVIEW'),
      );

      await tester.enterText(find.byKey(const Key('payment-search')), 'none');
      await tapShown(tester, find.byKey(const Key('payment-provider')));
      await tester.tap(find.text('Test gateway (fake)').last);
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('payment-filter')));
      expect(sent(test, 'GET', '/v1/admin/payments').last.url.queryParameters, {
        'status': 'REVIEW',
        'provider': 'fake',
        'q': 'none',
        'page': '1',
        'page_size': '20',
      });
      expect(find.text('No payments match those filters'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('payment-clear')));
      expect(find.text('Review: Paid too little'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('open-payment-pay-1')));
      expect(find.byType(AdminSubscriptionScreen), findsOneWidget);
    });

    testWidgets('says when nothing is there', (tester) async {
      final test = await adminSignedIn(
        {'GET /v1/admin/payments': (_) => page(const [])},
        roles: ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminPaymentsScreen());
      expect(find.byKey(const Key('payments-csv-card')), findsNothing);
      expect(find.text('No online payments here'), findsOneWidget);
      expect(
        find.textContaining('Online payments appear here once'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('payment-status-REVIEW')));
      expect(find.text('Nothing needs review'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('payment-status-FAILED')));
      expect(find.text('No online payments here'), findsOneWidget);
      expect(
        find.textContaining('Online payments appear here once'),
        findsNothing,
      );
    });

    testWidgets('works with twice the text size', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/payments': (_) => page([paymentJson()]),
        'GET /v1/admin/subscriptions': (_) => page([subJson()]),
      });
      await pumpAdmin(tester, test, const AdminPaymentsScreen(), textScale: 2);
      expect(tester.takeException(), isNull);
      await pumpAdmin(
        tester,
        test,
        const AdminSubscriptionsScreen(),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
