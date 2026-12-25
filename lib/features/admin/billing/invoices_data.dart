import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

String _s(Object? v) => v == null ? '' : '$v';
String? _sn(Object? v) => v == null || '$v'.isEmpty ? null : '$v';
List<Map<String, dynamic>> _maps(Object? v) => [
  for (final i in (v as List?) ?? const [])
    if (i is Map<String, dynamic>) i,
];

/// One line of an invoice.
class InvoiceLine {
  InvoiceLine.fromJson(Map<String, dynamic> j)
    : id = _s(j['id']),
      description = _s(j['description']),
      quantity = (j['quantity'] as num?) ?? 1,
      unitAmount = _s(j['unit_amount']),
      amount = _s(j['amount']);

  final String id;
  final String description;
  final num quantity;
  final String unitAmount;
  final String amount;
}

/// The tax on an invoice, from the country's tax rule.
class InvoiceTax {
  InvoiceTax.fromJson(Map<String, dynamic> j)
    : name = _s(j['name']),
      rate = _s(j['rate']),
      inclusive = j['inclusive'] == true,
      amount = _s(j['amount']),
      isSample = j['is_sample'] == true;

  final String name;
  final String rate;
  final bool inclusive;
  final String amount;
  final bool isSample;

  /// "VAT 15% (included)".
  String get label => taxLabel(this);
}

/// "{name} {rate without trailing zeros}%", with " (included)" when the
/// tax is part of the prices.
String taxLabel(InvoiceTax tax) {
  var rate = tax.rate.trim();
  if (rate.contains('.')) {
    rate = rate
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  return '${tax.name} $rate%${tax.inclusive ? ' (included)' : ''}';
}

/// Who pays an invoice.
typedef InvoicePayer = ({String kind, String id, String name});

/// A renewal invoice as the list shows it.
class Invoice {
  Invoice.fromJson(Map<String, dynamic> j)
    : id = _s(j['id']),
      number = _sn(j['number']),
      status = _s(j['status']),
      statusLabel = _sn(j['status_label']) ?? sentenceFromCode(_s(j['status'])),
      marketCode = _s(j['market_code']),
      currencyCode = _s(j['currency_code']),
      payer = (
        kind: _s((j['payer'] as Map?)?['kind']),
        id: _s((j['payer'] as Map?)?['id']),
        name: _s((j['payer'] as Map?)?['name']),
      ),
      renewsSubscriptionId = _s(j['renews_subscription_id']),
      subscriptionId = _sn(j['subscription_id']),
      planName = _s(j['plan_name']),
      period = _s(j['period']),
      serviceFrom = _s(j['service_from']),
      serviceTo = _s(j['service_to']),
      issueOn = _sn(j['issue_on']),
      dueOn = _s(j['due_on']),
      terms = _s(j['terms']),
      lines = [for (final l in _maps(j['lines'])) InvoiceLine.fromJson(l)],
      subtotal = _sn(j['subtotal']) ?? '0.00',
      tax = j['tax'] is Map<String, dynamic>
          ? InvoiceTax.fromJson(j['tax'] as Map<String, dynamic>)
          : null,
      total = _sn(j['total']) ?? '0.00',
      amountPaid = _sn(j['amount_paid']) ?? '0.00',
      amountCredited = _sn(j['amount_credited']) ?? '0.00',
      balance = _sn(j['balance']) ?? '0.00',
      voidReason = _sn(j['void_reason']),
      disputeReason = _sn(j['dispute_reason']),
      replacesInvoiceId = _sn(j['replaces_invoice_id']),
      sentAt = _sn(j['sent_at']),
      createdAt = _s(j['created_at']),
      updatedAt = _s(j['updated_at']);

  final String id;

  /// Null while it is a draft.
  final String? number;
  final String status;
  final String statusLabel;
  final String marketCode;
  final String currencyCode;
  final InvoicePayer payer;
  final String renewsSubscriptionId;

  /// The renewal it pays, set when it is issued.
  final String? subscriptionId;
  final String planName;
  final String period;
  final String serviceFrom;

  /// The day after the service ends.
  final String serviceTo;
  final String? issueOn;
  final String dueOn;
  final String terms;
  final List<InvoiceLine> lines;
  final String subtotal;
  final InvoiceTax? tax;
  final String total;
  final String amountPaid;
  final String amountCredited;
  final String balance;
  final String? voidReason;
  final String? disputeReason;
  final String? replacesInvoiceId;
  final String? sentAt;
  final String createdAt;
  final String updatedAt;

  /// An amount of this invoice as "USD 30.00".
  String money(String amount) => moneyText(amount, currencyCode);

  /// The last day of service (`service_to` is exclusive).
  String get serviceLastDay {
    final to = parseDay(serviceTo);
    return to == null
        ? serviceTo
        : isoDay(to.subtract(const Duration(days: 1)));
  }
}

/// Money received for an invoice.
class InvoicePayment {
  InvoicePayment.fromJson(Map<String, dynamic> j)
    : id = _s(j['id']),
      receiptNumber = _s(j['receipt_number']),
      amount = _s(j['amount']),
      method = _s(j['method']),
      methodLabel =
          _sn(j['method_label']) ??
          paymentMethodLabels[_s(j['method'])] ??
          sentenceFromCode(_s(j['method'])),
      reference = _s(j['reference']),
      receivedOn = _s(j['received_on']),
      createdAt = _s(j['created_at']);

  final String id;
  final String receiptNumber;
  final String amount;
  final String method;
  final String methodLabel;
  final String reference;
  final String receivedOn;
  final String createdAt;
}

/// A credit note that lowered what is due.
class CreditNote {
  CreditNote.fromJson(Map<String, dynamic> j)
    : id = _s(j['id']),
      invoiceId = _s(j['invoice_id']),
      number = _s(j['number']),
      amount = _s(j['amount']),
      reason = _s(j['reason']),
      createdAt = _s(j['created_at']);

  final String id;
  final String invoiceId;
  final String number;
  final String amount;
  final String reason;
  final String createdAt;
}

/// One step in an invoice's history.
class InvoiceEvent {
  InvoiceEvent.fromJson(Map<String, dynamic> j)
    : action = _s(j['action']),
      actorType = _s(j['actor_type']),
      actorName = _s(j['actor_name']),
      note = _s(j['note']),
      at = _s(j['at']);

  final String action;
  final String actorType;
  final String actorName;
  final String note;
  final String at;

  /// "Draft created"; an unknown action as it came.
  String get label => invoiceEventLabels[action] ?? action;

  /// Who did it: the name, else RightProperty365 or Finance.
  String get actor => actorName.isNotEmpty
      ? actorName
      : (actorType == 'SYSTEM' ? 'RightProperty365' : 'Finance');
}

/// An invoice with its payments, credit notes, history and what the
/// administrator may do with it now.
class AdminInvoice extends Invoice {
  AdminInvoice.fromJson(super.j)
    : createdByName = _s(j['created_by_name']),
      sendCount = (j['send_count'] as num?)?.toInt() ?? 0,
      lastSentAt = _sn(j['last_sent_at']),
      payments = [
        for (final p in _maps(j['payments'])) InvoicePayment.fromJson(p),
      ],
      creditNotes = [
        for (final c in _maps(j['credit_notes'])) CreditNote.fromJson(c),
      ],
      events = [for (final e in _maps(j['events'])) InvoiceEvent.fromJson(e)],
      actions = [
        for (final a in (j['actions'] as List?) ?? const [])
          if (a is String) a,
      ],
      super.fromJson();

  final String createdByName;
  final int sendCount;
  final String? lastSentAt;
  final List<InvoicePayment> payments;
  final List<CreditNote> creditNotes;
  final List<InvoiceEvent> events;

  /// The actions allowed now; empty for read-only roles.
  final List<String> actions;

  bool may(String action) => actions.contains(action);
}

/// A subscription that can be renewed by an invoice.
class RenewableSubscription {
  RenewableSubscription.fromJson(Map<String, dynamic> j)
    : id = _s(j['id']),
      invoiceNumber = _s(j['invoice_number']),
      planName = _s(j['plan_name']),
      subscriberName = _s((j['subscriber'] as Map?)?['name']),
      marketCode = _s(j['market_code']),
      status = _s(j['status']),
      endsAt = _sn(j['ends_at']);

  final String id;
  final String invoiceNumber;
  final String planName;
  final String subscriberName;
  final String marketCode;
  final String status;
  final String? endsAt;

  /// "{subscriber} · {plan}".
  String get label => '$subscriberName · $planName';

  /// "{invoice number}, ends|ended {day}".
  String get detail {
    if (endsAt == null) return invoiceNumber;
    final at = DateTime.tryParse(endsAt!);
    final ended = at != null && at.isBefore(DateTime.now());
    return '$invoiceNumber, ${ended ? 'ended' : 'ends'} ${formatDay(endsAt)}';
  }
}

/// Status colours.
const invoiceStatusTones = {
  'DRAFT': Tone.neutral,
  'ISSUED': Tone.info,
  'PART_PAID': Tone.primary,
  'PAID': Tone.success,
  'OVERDUE': Tone.danger,
  'VOID': Tone.neutral,
  'DISPUTED': Tone.warning,
};

Tone invoiceTone(String status) => invoiceStatusTones[status] ?? Tone.neutral;

/// Action names.
const invoiceActionLabels = {
  'edit': 'Edit draft',
  'issue': 'Issue and email',
  'discard': 'Discard draft',
  'record_payment': 'Record a payment',
  'resend': 'Email again',
  'credit_note': 'Credit note',
  'void': 'Void',
  'dispute': 'Mark disputed',
  'resolve_dispute': 'Resolve dispute',
  'reissue': 'Reissue as a new draft',
};

/// History step names.
const invoiceEventLabels = {
  'CREATED': 'Draft created',
  'EDITED': 'Draft edited',
  'ISSUED': 'Issued and emailed',
  'RESENT': 'Emailed again',
  'PAYMENT_RECORDED': 'Payment recorded',
  'CREDIT_NOTE': 'Credit note',
  'OVERDUE': 'Became overdue',
  'VOIDED': 'Voided',
  'DISPUTED': 'Marked disputed',
  'DISPUTE_RESOLVED': 'Dispute resolved',
  'REISSUED': 'Reissued',
  'PAID': 'Paid in full',
};

/// Ways money arrives; the first four are offered for offline payments.
const paymentMethodLabels = {
  'BANK_TRANSFER': 'Bank transfer',
  'CASH': 'Cash',
  'CARD_OFFLINE': 'Card (offline terminal)',
  'OTHER': 'Other',
  'GATEWAY': 'Online payment',
};

/// Offline payment methods, in the order offered.
const offlinePaymentMethods = [
  'BANK_TRANSFER',
  'CASH',
  'CARD_OFFLINE',
  'OTHER',
];

/// Period names.
const invoicePeriodLabels = {
  'ONE_OFF': 'One-off',
  'WEEKLY': 'Weekly',
  'FORTNIGHTLY': 'Fortnightly',
  'MONTHLY': 'Monthly',
  'TWO_MONTHS': 'Every 2 months',
  'QUARTERLY': 'Quarterly',
  'YEARLY': 'Yearly',
};

/// One status tab of the list.
typedef InvoiceTab = ({String value, String label, String? status});

const invoiceTabs = <InvoiceTab>[
  (value: 'open', label: 'Unpaid', status: 'ISSUED,PART_PAID,OVERDUE'),
  (value: 'overdue', label: 'Overdue', status: 'OVERDUE'),
  (value: 'draft', label: 'Drafts', status: 'DRAFT'),
  (value: 'paid', label: 'Paid', status: 'PAID'),
  (value: 'disputed', label: 'Disputed', status: 'DISPUTED'),
  (value: 'void', label: 'Void', status: 'VOID'),
  (value: 'all', label: 'All', status: null),
];

/// Words for the API's invoice error codes.
const invoiceErrorMessages = {
  'INVOICE_OVERPAYMENT': 'That is more than what is due on this invoice.',
  'INVOICE_HAS_PAYMENTS':
      'This invoice has payments, so it cannot be voided. Issue a credit '
      'note instead.',
  'INVOICE_RESEND_TOO_SOON':
      'This invoice was emailed less than 10 minutes ago.',
  'RENEWAL_EXISTS':
      'This subscriber already has a renewal waiting for payment or paid. '
      'Cancel it first, or wait until it starts.',
  'SUBSCRIPTION_NOT_INVOICEABLE':
      'This subscription is not active and did not end in the last 90 '
      'days, so it cannot be renewed by an invoice.',
  'PRICE_NOT_AVAILABLE': 'The plan has no price for this currency and period.',
  'INVOICE_STATE_CONFLICT':
      'The invoice changed in the meantime. Reload it and try again.',
};

/// The words for a failure: a known code's text, else the API's message.
String invoiceErrorText(Object failure) {
  if (failure is ApiFailure) {
    return invoiceErrorMessages[failure.code] ??
        (failure.status == 403
            ? 'You do not have access to this.'
            : failure.message);
  }
  return 'Something went wrong on our side. Please try again.';
}

/// The administrator's renewal invoices.
class InvoicesAdmin {
  InvoicesAdmin(this.api);

  final ApiClient api;

  static const _base = '/v1/admin/invoices';

  Future<AdminInvoice> _one(Future<ApiResponse> call) async {
    final body = (await call).body;
    final json = body['invoice'];
    return AdminInvoice.fromJson(json is Map<String, dynamic> ? json : body);
  }

  /// One page of invoices. [status] is one status or a comma list.
  Future<Paged<Invoice>> list({
    int page = 1,
    String? status,
    String? market,
    String? query,
  }) async {
    final response = await api.get(
      withQuery(_base, {
        'page': page,
        'page_size': 20,
        'status': status,
        'market': market,
        'q': query,
      }),
    );
    return Paged.fromJson(response.body, Invoice.fromJson);
  }

  Future<AdminInvoice> get(String id) => _one(api.get('$_base/$id'));

  /// Drafts a renewal invoice for the next period of a subscription.
  Future<AdminInvoice> create({
    required String renewsSubscriptionId,
    String? period,
    String? dueOn,
  }) => _one(
    api.postJson(_base, {
      'renews_subscription_id': renewsSubscriptionId,
      if (period != null && period.isNotEmpty) 'period': period,
      if (dueOn != null && dueOn.isNotEmpty) 'due_on': dueOn,
    }),
  );

  Future<AdminInvoice> edit(
    String id, {
    required String period,
    required String dueOn,
    required String terms,
  }) => _one(
    api.patchJson('$_base/$id', {
      'period': period,
      'due_on': dueOn,
      'terms': terms,
    }),
  );

  Future<void> discard(String id) => api.delete('$_base/$id');

  Future<AdminInvoice> issue(String id) =>
      _one(api.postJson('$_base/$id/issue', {}));

  Future<AdminInvoice> resend(String id) =>
      _one(api.postJson('$_base/$id/resend', {}));

  /// Answers the new draft.
  Future<AdminInvoice> reissue(String id) =>
      _one(api.postJson('$_base/$id/reissue', {}));

  Future<AdminInvoice> recordPayment(
    String id, {
    required String amount,
    required String method,
    required String reference,
    required String receivedOn,
  }) => _one(
    api.postJson('$_base/$id/payments', {
      'amount': amount,
      'method': method,
      'reference': reference,
      'received_on': receivedOn,
    }),
  );

  Future<AdminInvoice> creditNote(
    String id, {
    required String amount,
    required String reason,
  }) => _one(
    api.postJson('$_base/$id/credit-notes', {
      'amount': amount,
      'reason': reason,
    }),
  );

  /// `void`, `dispute` or `resolve-dispute`, with the reason.
  Future<AdminInvoice> withReason(String id, String action, String reason) =>
      _one(api.postJson('$_base/$id/$action', {'reason': reason}));

  /// The first page of active subscriptions and of ended ones.
  Future<List<RenewableSubscription>> renewable() async {
    final seen = <String>{};
    final out = <RenewableSubscription>[];
    for (final status in ['ACTIVE', 'EXPIRED']) {
      final body = (await api.get(
        withQuery('/v1/admin/subscriptions', {
          'status': status,
          'page': 1,
          'page_size': 20,
        }),
      )).body;
      for (final j in _maps(body['items'])) {
        final s = RenewableSubscription.fromJson(j);
        if (s.id.isNotEmpty && seen.add(s.id)) out.add(s);
      }
    }
    return out;
  }
}
