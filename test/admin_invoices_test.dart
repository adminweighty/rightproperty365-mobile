import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/admin/billing/invoices_data.dart';
import 'package:rightproperty365/features/admin/billing/invoices_screens.dart';
import 'package:rightproperty365/features/admin/billing/subscriptions_screens.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_format.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';

import 'admin_pages_support.dart';
import 'work_test.dart' show bodyOf, failure, settle;

Map<String, dynamic> invoiceJson({
  String id = 'inv-1',
  String? number = 'INV-ZW-2026-000001',
  String status = 'ISSUED',
  String label = 'Issued',
  String total = '115.00',
  String balance = '115.00',
  String paid = '0.00',
  String credited = '0.00',
  String? subscriptionId = 'sub-2',
  Map<String, dynamic>? tax = const {
    'name': 'VAT',
    'rate': '15.0000',
    'inclusive': false,
    'amount': '15.00',
    'is_sample': true,
  },
  String? voidReason,
  String? disputeReason,
}) => {
  'id': id,
  'number': number,
  'status': status,
  'status_label': label,
  'market_code': 'ZW',
  'currency_code': 'USD',
  'payer': {'kind': 'ORGANISATION', 'id': 'org-1', 'name': 'Sample Estates'},
  'renews_subscription_id': 'sub-1',
  'subscription_id': subscriptionId,
  'plan_name': 'Agency Pro',
  'period': 'QUARTERLY',
  'service_from': '2027-01-01',
  'service_to': '2027-04-01',
  'issue_on': number == null ? null : '2026-12-01',
  'due_on': '2026-12-15',
  'terms': 'Pay within 14 days.',
  'lines': [
    {
      'id': 'line-1',
      'description': 'Agency Pro, quarterly',
      'quantity': 1,
      'unit_amount': '100.00',
      'amount': '100.00',
    },
  ],
  'subtotal': '100.00',
  'tax': tax,
  'total': total,
  'amount_paid': paid,
  'amount_credited': credited,
  'balance': balance,
  'void_reason': voidReason,
  'dispute_reason': disputeReason,
  'replaces_invoice_id': null,
  'sent_at': null,
  'created_at': '2026-12-01T08:00:00Z',
  'updated_at': '2026-12-01T08:00:00Z',
};

Map<String, dynamic> adminInvoiceJson({
  List<String> actions = const [],
  int sendCount = 0,
  bool extras = false,
  Map<String, dynamic>? base,
}) => {
  ...(base ?? invoiceJson()),
  'created_by_name': extras ? 'Rudo Finance' : '',
  'send_count': sendCount,
  'last_sent_at': null,
  'payments': extras
      ? [
          {
            'id': 'pay-1',
            'receipt_number': 'RCT-1',
            'amount': '20.00',
            'method': 'BANK_TRANSFER',
            'method_label': 'Bank transfer',
            'reference': 'FNB-77',
            'received_on': '2026-12-02',
            'created_at': '2026-12-02T09:00:00Z',
          },
        ]
      : [],
  'credit_notes': extras
      ? [
          {
            'id': 'cn-1',
            'invoice_id': 'inv-1',
            'number': 'CN-1',
            'amount': '5.00',
            'reason': 'Goodwill',
            'created_at': '2026-12-02T09:00:00Z',
          },
        ]
      : [],
  'events': [
    {
      'action': 'CREATED',
      'actor_type': 'ADMIN',
      'actor_name': 'Rudo Finance',
      'note': '',
      'at': '2026-12-01T08:00:00Z',
    },
    {
      'action': 'OVERDUE',
      'actor_type': 'SYSTEM',
      'actor_name': '',
      'note': 'Past the due day',
      'at': '2026-12-16T00:00:00Z',
    },
  ],
  'actions': actions,
};

Map<String, dynamic> pageJson(
  List<Map<String, dynamic>> items, {
  int page = 1,
  int total = -1,
}) => {
  'items': items,
  'page': page,
  'page_size': 20,
  'total': total < 0 ? items.length : total,
};

Map<String, dynamic> subscriptionJson(
  String id, {
  String status = 'ACTIVE',
  String ends = '2030-01-01T00:00:00Z',
}) => {
  'id': id,
  'invoice_number': 'RPS-2026-$id',
  'plan_name': 'Agency Pro',
  'status': status,
  'market_code': 'ZW',
  'subscriber': {'kind': 'ORGANISATION', 'id': 'org-1', 'name': 'Sample $id'},
  'ends_at': ends,
};

final countries = {
  'GET /v1/countries': (_) => {
    'data': [
      {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
      {'code': 'ZA', 'name': 'South Africa', 'currency_code': 'ZAR'},
    ],
  },
};

String todayIso() {
  final now = DateTime.now();
  return isoDay(DateTime.utc(now.year, now.month, now.day));
}

Future<void> pick(WidgetTester tester, Key field, String option) async {
  await tapShown(tester, find.byKey(field));
  await tester.tap(find.text(option).last);
  await settle(tester);
}

void main() {
  setUp(forgetAdminCountries);

  group('models', () {
    test('read every field of an invoice', () {
      final i = AdminInvoice.fromJson(
        adminInvoiceJson(sendCount: 2, extras: true)..['actions'] = ['void', 7],
      );
      expect(i.number, 'INV-ZW-2026-000001');
      expect(i.statusLabel, 'Issued');
      expect(i.payer.name, 'Sample Estates');
      expect(i.subscriptionId, 'sub-2');
      expect(i.lines.single.quantity, 1);
      expect(i.lines.single.unitAmount, '100.00');
      expect(i.tax!.label, 'VAT 15%');
      expect(i.tax!.isSample, isTrue);
      expect(i.serviceLastDay, '2027-03-31');
      expect(i.money('1030.5'), 'USD 1,030.50');
      expect(i.payments.single.methodLabel, 'Bank transfer');
      expect(i.payments.single.receivedOn, '2026-12-02');
      expect(i.creditNotes.single.number, 'CN-1');
      expect(i.creditNotes.single.invoiceId, 'inv-1');
      expect(i.events.first.label, 'Draft created');
      expect(i.events.first.actor, 'Rudo Finance');
      expect(i.events.last.actor, 'RightProperty365');
      expect(i.actions, ['void']);
      expect(i.may('void'), isTrue);
      expect(i.may('issue'), isFalse);
      expect(i.sendCount, 2);
      expect(i.createdByName, 'Rudo Finance');
    });

    test('cope with missing fields', () {
      final i = AdminInvoice.fromJson({'status': 'PART_PAID'});
      expect(i.number, isNull);
      expect(i.statusLabel, 'Part paid');
      expect(i.tax, isNull);
      expect(i.lines, isEmpty);
      expect(i.balance, '0.00');
      expect(i.serviceLastDay, '');
      expect(i.actions, isEmpty);
      expect(i.payer.name, '');
      final p = InvoicePayment.fromJson({'method': 'CASH'});
      expect(p.methodLabel, 'Cash');
      expect(
        InvoicePayment.fromJson({'method': 'ODD_WAY'}).methodLabel,
        'Odd way',
      );
      final e = InvoiceEvent.fromJson({'action': 'STRANGE'});
      expect(e.label, 'STRANGE');
      expect(e.actor, 'Finance');
      final s = RenewableSubscription.fromJson({'id': 's'});
      expect(s.detail, '');
      expect(s.label, ' · ');
    });

    test('words: tax label, tones, errors, renewable detail', () {
      InvoiceTax tax(String rate, bool inclusive) => InvoiceTax.fromJson({
        'name': 'VAT',
        'rate': rate,
        'inclusive': inclusive,
      });
      expect(tax('15.5000', true).label, 'VAT 15.5% (included)');
      expect(tax('15', false).label, 'VAT 15%');
      expect(tax('0.0000', false).label, 'VAT 0%');
      expect(invoiceTone('OVERDUE'), Tone.danger);
      expect(invoiceTone('ODD'), Tone.neutral);
      const f = ApiFailure(status: 409, code: 'RENEWAL_EXISTS', message: 'x');
      expect(invoiceErrorText(f), startsWith('This subscriber already'));
      expect(
        invoiceErrorText(
          const ApiFailure(status: 403, code: 'FORBIDDEN', message: 'x'),
        ),
        'You do not have access to this.',
      );
      expect(
        invoiceErrorText(
          const ApiFailure(status: 400, code: 'OTHER', message: 'API words'),
        ),
        'API words',
      );
      expect(invoiceErrorText(Exception()), startsWith('Something went'));
      final ended = RenewableSubscription.fromJson(
        subscriptionJson('a', status: 'EXPIRED', ends: '2020-03-01'),
      );
      expect(ended.detail, 'RPS-2026-a, ended 1 Mar 2020');
      final active = RenewableSubscription.fromJson(subscriptionJson('b'));
      expect(active.detail, startsWith('RPS-2026-b, ends '));
    });
  });

  group('the invoice list', () {
    testWidgets('shows rows and sends the filters', (tester) async {
      final test = await adminSignedIn({
        ...countries,
        'GET /v1/admin/invoices': (req) => pageJson(
          [
            invoiceJson(balance: '95.00'),
            invoiceJson(
              id: 'inv-2',
              number: null,
              status: 'DRAFT',
              label: 'Draft',
            ),
          ],
          page: int.parse(req.url.queryParameters['page'] ?? '1'),
          total: 21,
        ),
      });
      await pumpAdmin(tester, test, const AdminInvoicesScreen());

      expect(
        find.descendant(
          of: find.byKey(const Key('invoice-inv-1')),
          matching: find.text('INV-ZW-2026-000001'),
        ),
        findsOneWidget,
      );
      expect(find.text('Draft'), findsWidgets);
      expect(find.text('Sample Estates'), findsNWidgets(2));
      expect(
        find.textContaining('Agency Pro · total USD 115.00 · USD 95.00 due'),
        findsOneWidget,
      );
      expect(find.text('21 invoices · page 1 of 2'), findsOneWidget);
      expect(find.byKey(const Key('invoices-new')), findsOneWidget);
      var q = sent(test, 'GET', '/v1/admin/invoices').last.url.queryParameters;
      expect(q, {
        'page': '1',
        'page_size': '20',
        'status': 'ISSUED,PART_PAID,OVERDUE',
      });

      await tapShown(tester, find.byKey(const Key('page-next')));
      q = sent(test, 'GET', '/v1/admin/invoices').last.url.queryParameters;
      expect(q['page'], '2');

      await tapShown(tester, find.byKey(const Key('invoice-tab-draft')));
      q = sent(test, 'GET', '/v1/admin/invoices').last.url.queryParameters;
      expect(q['status'], 'DRAFT');
      expect(q['page'], '1');

      await tapShown(tester, find.byKey(const Key('invoice-tab-all')));
      q = sent(test, 'GET', '/v1/admin/invoices').last.url.queryParameters;
      expect(q.containsKey('status'), isFalse);

      await tester.enterText(
        find.byKey(const Key('invoice-search')),
        ' Sample ',
      );
      await tapShown(tester, find.byKey(const Key('invoice-search-go')));
      await pick(tester, const Key('invoice-country'), 'Zimbabwe');
      q = sent(test, 'GET', '/v1/admin/invoices').last.url.queryParameters;
      expect(q['q'], 'Sample');
      expect(q['market'], 'ZW');

      await tapShown(tester, find.byKey(const Key('invoice-clear')));
      q = sent(test, 'GET', '/v1/admin/invoices').last.url.queryParameters;
      expect(q.containsKey('q'), isFalse);
      expect(q.containsKey('market'), isFalse);
      expect(find.byKey(const Key('invoice-clear')), findsNothing);
    });

    testWidgets('empty words follow the tab and filters', (tester) async {
      final test = await adminSignedIn({
        ...countries,
        'GET /v1/admin/invoices': (_) => pageJson([]),
      });
      await pumpAdmin(
        tester,
        test,
        const AdminInvoicesScreen(initialTab: 'nonsense'),
      );
      expect(find.text('No unpaid invoices'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('invoice-tab-paid')));
      expect(find.text('No invoices here'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pumpAdmin(
        tester,
        test,
        const AdminInvoicesScreen(initialQuery: 'INV', initialTab: 'void'),
      );
      expect(find.text('No invoices match those filters'), findsOneWidget);
      final q = sent(test, 'GET', '/v1/admin/invoices').last.url;
      expect(q.queryParameters['status'], 'VOID');
      expect(q.queryParameters['q'], 'INV');
    });

    testWidgets('a failed load can be tried again', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/invoices': (_) =>
            fail ? failure(500, 'INTERNAL') : pageJson([invoiceJson()]),
      });
      await pumpAdmin(tester, test, const AdminInvoicesScreen());
      expect(find.text('API says INTERNAL'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('1 invoice'), findsOneWidget);
    });

    testWidgets('Support reads but cannot create; others are kept out', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/invoices': (_) => pageJson([invoiceJson()]),
        },
        roles: ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminInvoicesScreen());
      expect(find.byKey(const Key('invoices-new')), findsNothing);
      expect(find.byKey(const Key('invoices-subscriptions')), findsOneWidget);

      final other = await adminSignedIn({}, roles: ['CONTENT_ADMIN']);
      await tester.pumpWidget(const SizedBox());
      await pumpAdmin(tester, other, const AdminInvoicesScreen());
      expect(
        find.text('You do not have access to the invoices'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await pumpAdmin(tester, other, const AdminInvoiceScreen(id: 'inv-1'));
      expect(
        find.text('You do not have access to the invoices'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await pumpAdmin(tester, test, const AdminNewInvoiceScreen());
      expect(
        find.text('You do not have access to creating invoices'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Super Administrators, Finance Administrators and Platform',
        ),
        findsOneWidget,
      );
    });

    testWidgets('opens an invoice, the subscriptions and the new page, and '
        'reloads on return', (tester) async {
      final test = await adminSignedIn({
        ...countries,
        'GET /v1/admin/invoices': (_) => pageJson([invoiceJson()]),
        'GET /v1/admin/invoices/inv-1': (_) => {'invoice': adminInvoiceJson()},
        'GET /v1/admin/subscriptions': (_) => pageJson([]),
      });
      await pumpAdmin(tester, test, const AdminInvoicesScreen());
      await tapShown(tester, find.byKey(const Key('invoice-open-inv-1')));
      expect(find.byType(AdminInvoiceScreen), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(sent(test, 'GET', '/v1/admin/invoices'), hasLength(2));

      await tapShown(tester, find.byKey(const Key('invoices-new')));
      expect(find.byType(AdminNewInvoiceScreen), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(sent(test, 'GET', '/v1/admin/invoices'), hasLength(3));

      await tapShown(tester, find.byKey(const Key('invoices-subscriptions')));
      expect(find.byType(AdminSubscriptionsScreen), findsOneWidget);
    });

    testWidgets('works at 200% text', (tester) async {
      final test = await adminSignedIn({
        ...countries,
        'GET /v1/admin/invoices': (_) => pageJson([invoiceJson()]),
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(
            extras: true,
            actions: [
              'resend',
              'void',
              'dispute',
              'reissue',
              'record_payment',
              'credit_note',
            ],
          ),
        },
      });
      await pumpAdmin(tester, test, const AdminInvoicesScreen(), textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await pumpAdmin(
        tester,
        test,
        const AdminInvoiceScreen(id: 'inv-1'),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Record a payment'), 300);
      expect(tester.takeException(), isNull);
    });
  });

  group('one invoice', () {
    testWidgets('shows the document, receipts, credit notes and history', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(
            extras: true,
            sendCount: 2,
            base: invoiceJson(
              status: 'DISPUTED',
              label: 'Disputed',
              paid: '20.00',
              credited: '5.00',
              balance: '90.00',
              voidReason: 'Old',
              disputeReason: 'Chargeback',
            ),
          ),
        },
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));

      expect(find.text('Invoice INV-ZW-2026-000001'), findsOneWidget);
      expect(find.text('Disputed'), findsWidgets);
      expect(find.text('1 Dec 2026'), findsOneWidget);
      expect(find.text('15 Dec 2026'), findsOneWidget);
      expect(find.text('1 Jan 2027 to 31 Mar 2027'), findsOneWidget);
      expect(find.text('Agency Pro, quarterly'), findsOneWidget);
      expect(find.text('Qty 1 · Unit USD 100.00'), findsOneWidget);
      expect(find.text('VAT 15%'), findsOneWidget);
      expect(find.text('Sample tax rate (test data)'), findsOneWidget);
      expect(find.text('−USD 20.00'), findsOneWidget);
      expect(find.text('−USD 5.00'), findsOneWidget);
      expect(find.text('USD 90.00'), findsOneWidget);
      expect(
        find.text('Agency Pro, quarterly. Pay within 14 days.'),
        findsOneWidget,
      );
      expect(find.text('Voided: Old'), findsOneWidget);
      expect(find.text('Under review: Chargeback'), findsOneWidget);
      expect(
        find.text('RCT-1 · Bank transfer · FNB-77 · received 2 Dec 2026'),
        findsOneWidget,
      );
      expect(find.text('CN-1 · Goodwill'), findsOneWidget);
      expect(
        find.text('Created by Rudo Finance · emailed 2 times'),
        findsOneWidget,
      );
      expect(find.text('Became overdue'), findsOneWidget);
      expect(find.text('Past the due day'), findsOneWidget);
      // Read-only: no action bar, no forms.
      expect(find.byKey(const Key('invoice-action-void')), findsNothing);
      expect(find.byKey(const Key('invoice-payment-card')), findsNothing);

      await tapShown(tester, find.byKey(const Key('invoice-print')));
      expect(test.opened.single.toString(), endsWith('/admin/invoices/inv-1'));

      await tapShown(tester, find.byKey(const Key('invoice-pays')));
      expect(find.byType(AdminSubscriptionScreen), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('invoice-renews')));
      expect(find.byType(AdminSubscriptionScreen), findsOneWidget);
    });

    testWidgets('a draft without tax; a failed load can be retried', (
      tester,
    ) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => fail
            ? failure(404, 'NOT_FOUND')
            : {
                'invoice': adminInvoiceJson(
                  sendCount: 1,
                  base: invoiceJson(
                    number: null,
                    status: 'DRAFT',
                    label: 'Draft',
                    tax: null,
                    subscriptionId: null,
                  ),
                ),
              },
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));
      expect(find.text('API says NOT_FOUND'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('Draft invoice (not numbered yet)'), findsOneWidget);
      expect(find.text('Not yet'), findsOneWidget);
      expect(find.text('None for this country'), findsOneWidget);
      expect(find.byKey(const Key('invoice-pays')), findsNothing);
      expect(
        find.text('Created by the finance team · emailed once'),
        findsOneWidget,
      );
    });

    testWidgets('issue: confirm, send, notice; and an error', (tester) async {
      var fail = false;
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(
            actions: ['issue', 'edit', 'discard'],
            base: invoiceJson(number: null, status: 'DRAFT', label: 'Draft'),
          ),
        },
        'POST /v1/admin/invoices/inv-1/issue': (_) => fail
            ? failure(409, 'INVOICE_STATE_CONFLICT')
            : {
                'invoice': adminInvoiceJson(actions: ['resend']),
              },
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));
      await tapShown(tester, find.byKey(const Key('invoice-action-issue')));
      expect(find.text('Issue this invoice?'), findsOneWidget);
      expect(
        find.textContaining('emailed to Sample Estates for USD 115.00'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('dialog-cancel')));
      expect(sent(test, 'POST', '/v1/admin/invoices/inv-1/issue'), isEmpty);

      fail = true;
      await tapShown(tester, find.byKey(const Key('invoice-action-issue')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'The invoice changed in the meantime. Reload it and try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Reference: trace-1'), findsOneWidget);

      fail = false;
      await tapShown(tester, find.byKey(const Key('invoice-action-issue')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/invoices/inv-1/issue').last),
        isEmpty,
      );
      expect(find.text('Issued and emailed to the payer.'), findsOneWidget);
      expect(find.byKey(const Key('invoice-action-resend')), findsOneWidget);
      expect(find.byKey(const Key('invoice-action-issue')), findsNothing);
    });

    testWidgets('resend: notice and the too-soon error', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(actions: ['resend']),
        },
        'POST /v1/admin/invoices/inv-1/resend': (_) => fail
            ? failure(429, 'INVOICE_RESEND_TOO_SOON')
            : {
                'invoice': adminInvoiceJson(actions: ['resend']),
              },
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));
      await tapShown(tester, find.byKey(const Key('invoice-action-resend')));
      expect(
        find.text('This invoice was emailed less than 10 minutes ago.'),
        findsOneWidget,
      );
      fail = false;
      await tapShown(tester, find.byKey(const Key('invoice-action-resend')));
      expect(find.text('Emailed to the payer again.'), findsOneWidget);
    });

    testWidgets('reissue opens the new draft in place', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(actions: ['reissue']),
        },
        'POST /v1/admin/invoices/inv-1/reissue': (_) => {
          'invoice': adminInvoiceJson(
            base: invoiceJson(id: 'inv-9', number: null, status: 'DRAFT'),
          ),
        },
        'GET /v1/admin/invoices/inv-9': (_) => {
          'invoice': adminInvoiceJson(
            base: invoiceJson(id: 'inv-9', number: null, status: 'DRAFT'),
          ),
        },
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));
      await tapShown(tester, find.byKey(const Key('invoice-action-reissue')));
      expect(sent(test, 'GET', '/v1/admin/invoices/inv-9'), hasLength(1));
      expect(find.text('Draft invoice (not numbered yet)'), findsOneWidget);
      expect(find.byType(AdminInvoiceScreen), findsOneWidget);
    });

    testWidgets('void, dispute and resolve ask for a reason', (tester) async {
      var voidAnswer = failure(409, 'INVOICE_HAS_PAYMENTS') as Object;
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(
            actions: ['void', 'dispute', 'resolve_dispute'],
          ),
        },
        'POST /v1/admin/invoices/inv-1/void': (_) => voidAnswer,
        'POST /v1/admin/invoices/inv-1/dispute': (_) => {
          'invoice': adminInvoiceJson(actions: ['resolve_dispute']),
        },
        'POST /v1/admin/invoices/inv-1/resolve-dispute': (_) => {
          'invoice': adminInvoiceJson(actions: ['void']),
        },
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));

      await tapShown(tester, find.byKey(const Key('invoice-action-void')));
      expect(find.text('Void this invoice?'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'no');
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text('Give a reason (3 to 1000 characters).'),
        findsOneWidget,
      );
      expect(sent(test, 'POST', '/v1/admin/invoices/inv-1/void'), isEmpty);

      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Sent in error',
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'This invoice has payments, so it cannot be voided. Issue a credit '
          'note instead.',
        ),
        findsOneWidget,
      );
      voidAnswer = failure(
        422,
        'VALIDATION_FAILED',
        fields: {'reason': 'Too vague.'},
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Too vague.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-cancel')));

      await tapShown(tester, find.byKey(const Key('invoice-action-dispute')));
      expect(find.text('Mark this invoice disputed?'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Chargeback',
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/invoices/inv-1/dispute').single),
        {'reason': 'Chargeback'},
      );
      expect(find.text('Mark disputed: done.'), findsOneWidget);

      await tapShown(
        tester,
        find.byKey(const Key('invoice-action-resolve_dispute')),
      );
      expect(find.text('Resolve the dispute?'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Bank confirmed',
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Resolve dispute: done.'), findsOneWidget);

      voidAnswer = {'invoice': adminInvoiceJson()};
      await tapShown(tester, find.byKey(const Key('invoice-action-void')));
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Sent in error',
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Void: done.'), findsOneWidget);
    });

    testWidgets('discard goes back to the list, which reloads', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        ...countries,
        'GET /v1/admin/invoices': (_) => pageJson([invoiceJson()]),
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(actions: ['discard']),
        },
        'DELETE /v1/admin/invoices/inv-1': (_) =>
            fail ? failure(409, 'INVOICE_STATE_CONFLICT') : <String, Object>{},
      });
      await pumpAdmin(tester, test, const AdminInvoicesScreen());
      await tapShown(tester, find.byKey(const Key('invoice-inv-1')));
      await tapShown(tester, find.byKey(const Key('invoice-action-discard')));
      expect(find.text('Discard this draft?'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.byType(AdminInvoiceScreen), findsOneWidget);
      expect(find.textContaining('The invoice changed'), findsOneWidget);

      fail = false;
      await tapShown(tester, find.byKey(const Key('invoice-action-discard')));
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.byType(AdminInvoiceScreen), findsNothing);
      expect(sent(test, 'DELETE', '/v1/admin/invoices/inv-1'), hasLength(2));
      expect(sent(test, 'GET', '/v1/admin/invoices'), hasLength(2));
    });

    testWidgets('edit the draft: body, notice and field errors', (
      tester,
    ) async {
      var answer = failure(
        422,
        'VALIDATION_FAILED',
        fields: {'terms': 'Too long.', 'period': 'Not offered.'},
      ) as Object;
      final draft = invoiceJson(number: null, status: 'DRAFT', label: 'Draft');
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(actions: ['edit'], base: draft),
        },
        'PATCH /v1/admin/invoices/inv-1': (_) => answer,
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));
      await pick(tester, const Key('invoice-edit-period'), 'Yearly');
      await tester.enterText(
        find.byKey(const Key('invoice-edit-terms')),
        'Pay soon.',
      );
      await tapShown(tester, find.byKey(const Key('invoice-edit-save')));
      expect(find.text('Too long.'), findsOneWidget);
      expect(find.text('Not offered.'), findsOneWidget);
      expect(bodyOf(sent(test, 'PATCH', '/v1/admin/invoices/inv-1').last), {
        'period': 'YEARLY',
        'due_on': '2026-12-15',
        'terms': 'Pay soon.',
      });

      answer = failure(409, 'INVOICE_STATE_CONFLICT');
      await tapShown(tester, find.byKey(const Key('invoice-edit-save')));
      expect(find.textContaining('The invoice changed'), findsOneWidget);

      answer = {
        'invoice': adminInvoiceJson(actions: ['edit'], base: draft),
      };
      await tapShown(tester, find.byKey(const Key('invoice-edit-save')));
      expect(find.text('Draft saved.'), findsOneWidget);
    });

    testWidgets('record a payment: part, full, overpayment, field error', (
      tester,
    ) async {
      late Object answer;
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(actions: ['record_payment']),
        },
        'POST /v1/admin/invoices/inv-1/payments': (_) => answer,
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));
      expect(find.text('Due: USD 115.00'), findsOneWidget);
      expect(find.text('Amount (USD)'), findsOneWidget);

      answer = failure(409, 'INVOICE_OVERPAYMENT');
      await tester.enterText(find.byKey(const Key('payment-amount')), '500');
      await tapShown(tester, find.byKey(const Key('payment-save')));
      expect(
        find.text('That is more than what is due on this invoice.'),
        findsOneWidget,
      );

      answer = failure(
        422,
        'VALIDATION_FAILED',
        fields: {'amount': 'must be a number', 'method': 'is not offered'},
      );
      await tapShown(tester, find.byKey(const Key('payment-save')));
      expect(find.text('Amount must be a number.'), findsOneWidget);
      expect(find.text('Method is not offered.'), findsOneWidget);

      answer = {
        'invoice': adminInvoiceJson(
          actions: ['record_payment'],
          base: invoiceJson(
            status: 'PART_PAID',
            balance: '65.00',
            paid: '50.00',
          ),
        ),
      };
      await tester.enterText(find.byKey(const Key('payment-amount')), '50.00');
      await pick(tester, const Key('payment-method'), 'Cash');
      await tester.enterText(find.byKey(const Key('payment-reference')), 'R-1');
      await tapShown(tester, find.byKey(const Key('payment-save')));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/invoices/inv-1/payments').last),
        {
          'amount': '50.00',
          'method': 'CASH',
          'reference': 'R-1',
          'received_on': todayIso(),
        },
      );
      expect(find.text('Part payment recorded.'), findsOneWidget);
      final amount = tester.widget<TextField>(
        find.byKey(const Key('payment-amount')),
      );
      expect(amount.controller!.text, '65.00');

      answer = {
        'invoice': adminInvoiceJson(
          base: invoiceJson(status: 'PAID', label: 'Paid', balance: '0.00'),
        ),
      };
      await tapShown(tester, find.byKey(const Key('payment-save')));
      expect(
        find.text(
          'Payment recorded. The invoice is paid and the renewal is active.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('invoice-payment-card')), findsNothing);
    });

    testWidgets('credit note: body, notice and errors', (tester) async {
      late Object answer;
      final test = await adminSignedIn({
        'GET /v1/admin/invoices/inv-1': (_) => {
          'invoice': adminInvoiceJson(actions: ['credit_note']),
        },
        'POST /v1/admin/invoices/inv-1/credit-notes': (_) => answer,
      });
      await pumpAdmin(tester, test, const AdminInvoiceScreen(id: 'inv-1'));
      expect(find.text('At most USD 115.00'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('credit-amount')), '10.00');
      await tester.enterText(
        find.byKey(const Key('credit-reason')),
        'Goodwill',
      );
      answer = failure(
        422,
        'VALIDATION_FAILED',
        fields: {'reason': 'must be at least 3 characters'},
      );
      await tapShown(tester, find.byKey(const Key('credit-save')));
      expect(
        find.text('Reason must be at least 3 characters.'),
        findsOneWidget,
      );
      answer = {
        'invoice': adminInvoiceJson(actions: ['credit_note']),
      };
      await tapShown(tester, find.byKey(const Key('credit-save')));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/invoices/inv-1/credit-notes').last,
        ),
        {'amount': '10.00', 'reason': 'Goodwill'},
      );
      expect(find.text('Credit note issued.'), findsOneWidget);
    });
  });

  group('a new renewal invoice', () {
    Map<String, Object Function(http.Request)> routes(
      Object Function() create,
    ) => {
      'GET /v1/admin/subscriptions': (req) =>
          req.url.queryParameters['status'] == 'ACTIVE'
          ? pageJson([subscriptionJson('a'), subscriptionJson('b')])
          : pageJson([
              subscriptionJson('b'),
              subscriptionJson('c', status: 'EXPIRED', ends: '2026-10-01'),
            ]),
      'POST /v1/admin/invoices': (_) => create(),
      'GET /v1/admin/invoices/inv-7': (_) => {
        'invoice': adminInvoiceJson(
          base: invoiceJson(id: 'inv-7', number: null, status: 'DRAFT'),
        ),
      },
    };

    testWidgets('requires a subscription, then drafts and opens it', (
      tester,
    ) async {
      late Object answer;
      final test = await adminSignedIn(routes(() => answer));
      await pumpAdmin(tester, test, const AdminNewInvoiceScreen());
      final asked = sent(test, 'GET', '/v1/admin/subscriptions');
      expect(asked.map((r) => r.url.queryParameters['status']), [
        'ACTIVE',
        'EXPIRED',
      ]);
      expect(asked.first.url.queryParameters['page_size'], '20');

      await tapShown(tester, find.byKey(const Key('new-invoice-create')));
      expect(find.text('Choose the subscription to renew.'), findsOneWidget);
      expect(sent(test, 'POST', '/v1/admin/invoices'), isEmpty);

      await tapShown(tester, find.byKey(const Key('new-invoice-subscription')));
      expect(find.text('Ended'), findsOneWidget);
      expect(find.textContaining('Sample b'), findsOneWidget);
      await tester.tap(find.textContaining('Sample a · Agency Pro'));
      await settle(tester);

      answer = failure(409, 'RENEWAL_EXISTS');
      await tapShown(tester, find.byKey(const Key('new-invoice-create')));
      expect(bodyOf(sent(test, 'POST', '/v1/admin/invoices').last), {
        'renews_subscription_id': 'a',
      });
      expect(find.textContaining('already has a renewal'), findsOneWidget);

      answer = failure(
        422,
        'VALIDATION_FAILED',
        fields: {'period': 'Not offered for this plan.', 'due_on': 'Too soon.'},
      );
      await pick(tester, const Key('new-invoice-period'), 'Yearly');
      await tapShown(tester, find.byKey(const Key('new-invoice-create')));
      expect(find.text('Not offered for this plan.'), findsOneWidget);
      expect(find.text('Too soon.'), findsOneWidget);
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/invoices').last)['period'],
        'YEARLY',
      );

      answer = {
        'invoice': adminInvoiceJson(
          base: invoiceJson(id: 'inv-7', number: null, status: 'DRAFT'),
        ),
      };
      await tapShown(tester, find.byKey(const Key('new-invoice-create')));
      expect(find.byType(AdminNewInvoiceScreen), findsNothing);
      expect(find.byType(AdminInvoiceScreen), findsOneWidget);
      expect(find.text('Draft invoice (not numbered yet)'), findsOneWidget);
    });

    testWidgets('a preset subscription not in the lists; load error', (
      tester,
    ) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/subscriptions': (_) =>
            fail ? failure(500, 'INTERNAL') : pageJson([]),
        'POST /v1/admin/invoices': (_) => {
          'invoice': adminInvoiceJson(
            base: invoiceJson(id: 'inv-7', number: null, status: 'DRAFT'),
          ),
        },
        'GET /v1/admin/invoices/inv-7': (_) => {
          'invoice': adminInvoiceJson(
            base: invoiceJson(id: 'inv-7', number: null, status: 'DRAFT'),
          ),
        },
      });
      await pumpAdmin(
        tester,
        test,
        const AdminNewInvoiceScreen(subscriptionId: 'sub-x'),
      );
      expect(find.text('API says INTERNAL'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('The subscription you came from'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('new-invoice-create')));
      expect(bodyOf(sent(test, 'POST', '/v1/admin/invoices').single), {
        'renews_subscription_id': 'sub-x',
      });
      expect(find.byType(AdminInvoiceScreen), findsOneWidget);
    });
  });
}
