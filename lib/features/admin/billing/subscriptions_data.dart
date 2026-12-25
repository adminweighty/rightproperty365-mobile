import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// What each period is called (API 0.70.0): "Quarterly", "Yearly".
const periodLabels = {
  'ONE_OFF': 'One-off',
  'WEEKLY': 'Weekly',
  'FORTNIGHTLY': 'Fortnightly',
  'MONTHLY': 'Monthly',
  'TWO_MONTHS': 'Every 2 months',
  'QUARTERLY': 'Quarterly',
  'YEARLY': 'Yearly',
};

/// How long a period lasts: "3 months", "1 year". A one-off purchase is
/// kept for 30 days.
const periodLengths = {
  'ONE_OFF': '30 days',
  'WEEKLY': '1 week',
  'FORTNIGHTLY': '2 weeks',
  'MONTHLY': '1 month',
  'TWO_MONTHS': '2 months',
  'QUARTERLY': '3 months',
  'YEARLY': '1 year',
};

/// A period's name; one this app does not know is its code in words.
String periodLabelOf(String period) =>
    periodLabels[period] ?? sentenceFromCode(period);

/// A subscription status's words and colour.
const subscriptionStatuses = <String, (String, Tone)>{
  'PENDING_PAYMENT': ('Awaiting payment', Tone.warning),
  'ACTIVE': ('Active', Tone.success),
  'EXPIRED': ('Ended', Tone.neutral),
  'REJECTED': ('Rejected', Tone.danger),
  'CANCELLED': ('Cancelled', Tone.neutral),
};

/// "(person)" / "(organisation)".
String kindText(String kind) =>
    kind == 'ORGANISATION' ? '(organisation)' : '(person)';

/// Who cancelled, as words after "by".
const cancelledByText = {
  'SUBSCRIBER': 'the subscriber',
  'ADMIN': 'an administrator',
  'SYSTEM': 'the system',
};

/// What each history entry is called.
const eventLabels = {
  'REQUESTED': 'Requested',
  'RENEWAL_REQUESTED': 'Renewal requested',
  'CANCELLED': 'Cancelled',
  'PAYMENT_RECORDED': 'Payment recorded',
  'ACTIVATED': 'Activated',
  'REJECTED': 'Rejected',
  'EXPIRED': 'Ended',
  'REFUNDED': 'Refunded',
  'INVOICED': 'Renewal invoiced',
};

/// An online payment status's words and colour.
const paymentStatuses = <String, (String, Tone)>{
  'OPEN': ('Open', Tone.info),
  'SUCCEEDED': ('Paid', Tone.success),
  'FAILED': ('Failed', Tone.danger),
  'EXPIRED': ('Expired', Tone.neutral),
  'REVIEW': ('Needs review', Tone.warning),
  'PARTIALLY_REFUNDED': ('Partly refunded', Tone.info),
  'REFUNDED': ('Refunded', Tone.neutral),
};

/// A refund status's words and colour.
const refundStatuses = <String, (String, Tone)>{
  'PENDING': ('Waiting for the provider', Tone.info),
  'SUCCEEDED': ('Refunded', Tone.success),
  'FAILED': ('Failed', Tone.danger),
};

/// "Test gateway (fake)" for the test gateway, else the provider's name.
String providerLabel(String provider) =>
    provider == 'fake' ? 'Test gateway (fake)' : provider;

/// Plain words for the API's error codes on subscription pages.
const actionMessage = {
  'PLAN_NOT_ELIGIBLE': 'This plan is not offered to your approved roles.',
  'NOT_ORGANISATION_OWNER':
      'Only the principal (owner) of the organisation can take a plan for it.',
  'SUBSCRIPTION_PENDING_EXISTS':
      'There is already a request waiting for payment. Pay that invoice, or '
      'withdraw it first.',
  'SUBSCRIPTION_ACTIVE_EXISTS':
      'There is already a subscription in force or paid for later. Renew it '
      'when renewal opens.',
  'PLAN_NOT_AVAILABLE': 'This plan is no longer offered.',
  'PLAN_OFFER_ENDED':
      'The offer for this plan has ended, so it can no longer be taken.',
  'PRICE_NOT_AVAILABLE':
      'This plan has no price in that currency for that period.',
  'PLAN_NOT_FOUND': 'We could not find that plan.',
  'PLAN_RETIRED': 'This plan was retired, so it cannot be changed.',
  'RENEWAL_NOT_OPEN':
      'Renewal opens 30 days before the end of the current period.',
  'SUBSCRIPTION_NOT_FOUND': 'We could not find that subscription.',
  'SUBSCRIPTION_STATE_CONFLICT':
      'The subscription has changed since this page loaded. It has been '
      'loaded again.',
  'PAYMENT_AMOUNT_TOO_LOW':
      'The amount received must cover the invoice amount.',
  'RATE_LIMITED':
      'That was a lot of changes at once. Please wait a minute and try again.',
};

/// The words for a failed subscription action.
String actionText(ApiFailure f) => actionMessage[f.code] ?? f.message;

/// Plain words for the refund's error codes.
const refundMessages = {
  'PAYMENT_PROVIDER_ERROR':
      'The payment provider could not be reached. Nothing was charged. '
      'Please try again later.',
  'ONLINE_PAYMENT_NOT_OFFERED':
      'Online payment is not offered at the moment. Pay by bank transfer, '
      'quoting the invoice number.',
  'SUBSCRIPTION_STATE_CONFLICT':
      'This invoice is no longer waiting for payment. The page has been '
      'loaded again.',
  'SUBSCRIPTION_NOT_FOUND': 'We could not find that subscription.',
  'REFUND_EXCEEDS_PAYMENT':
      'That is more than what is left to refund. The payments have been '
      'loaded again.',
  'NO_GATEWAY_PAYMENT':
      'There is no paid online payment for this subscription. Refund a bank '
      'transfer outside the platform: cancel with a refund due.',
};

String _s(Object? v) => v is String ? v : (v == null ? '' : '$v');
String? _ns(Object? v) => v is String && v.isNotEmpty ? v : null;
Map<String, dynamic> _m(Object? v) =>
    v is Map<String, dynamic> ? v : const <String, dynamic>{};

/// Someone named on a record; [id] is null after the account was deleted.
class PersonRef {
  const PersonRef({this.id, this.name = ''});

  factory PersonRef.fromJson(Map<String, dynamic> j) =>
      PersonRef(id: _ns(j['id']), name: _s(j['name']));

  final String? id;
  final String name;
}

/// The person or organisation a subscription is for.
class Subscriber {
  const Subscriber({this.kind = 'INDIVIDUAL', this.id = '', this.name = ''});

  factory Subscriber.fromJson(Map<String, dynamic> j) => Subscriber(
    kind: _ns(j['kind']) ?? 'INDIVIDUAL',
    id: _s(j['id']),
    name: _s(j['name']),
  );

  final String kind;
  final String id;
  final String name;

  bool get isOrganisation => kind == 'ORGANISATION';
}

/// The payment recorded against a subscription.
class SubscriptionPayment {
  const SubscriptionPayment({
    required this.reference,
    required this.amount,
    required this.receivedOn,
    this.note,
    this.recordedByName = '',
    this.recordedBy,
    this.provider,
  });

  factory SubscriptionPayment.fromJson(Map<String, dynamic> j) =>
      SubscriptionPayment(
        reference: _s(j['reference']),
        amount: _s(j['amount']),
        receivedOn: _s(j['received_on']),
        note: _ns(j['note']),
        recordedByName: _s(j['recorded_by_name']),
        recordedBy: _ns(j['recorded_by']),
        provider: _ns(j['provider']),
      );

  final String reference;
  final String amount;
  final String receivedOn;
  final String? note;
  final String recordedByName;

  /// `ADMIN` or `GATEWAY`.
  final String? recordedBy;
  final String? provider;

  bool get byGateway => recordedBy == 'GATEWAY';
}

/// A subscription: a plan someone asked for, which is also an invoice.
class Subscription {
  const Subscription({
    required this.id,
    this.invoiceNumber = '',
    this.planId = '',
    this.planName = '',
    this.period = '',
    this.status = '',
    this.subscriber = const Subscriber(),
    this.organisationId,
    this.requestedBy = const PersonRef(),
    this.marketCode = '',
    this.currencyCode = '',
    this.amount = '0.00',
    this.renewalOf,
    this.startsAt,
    this.endsAt,
    this.activatedAt,
    this.renewalOpensAt,
    this.payment,
    this.rejectedAt,
    this.rejectionReason,
    this.cancelledAt,
    this.cancelReason,
    this.cancelledBy,
    this.refundDue = false,
    this.refundNote,
    this.expiredAt,
    this.createdAt = '',
    this.updatedAt = '',
    this.onlinePaymentAvailable = false,
    this.founding = false,
    this.quantity = 1,
    this.category = '',
    this.unitLabel,
  });

  factory Subscription.fromJson(Map<String, dynamic> j) {
    final payment = j['payment'];
    return Subscription(
      id: _s(j['id']),
      invoiceNumber: _s(j['invoice_number']),
      planId: _s(j['plan_id']),
      planName: _s(j['plan_name']),
      period: _s(j['period']),
      status: _s(j['status']),
      subscriber: Subscriber.fromJson(_m(j['subscriber'])),
      organisationId: _ns(j['organisation_id']),
      requestedBy: PersonRef.fromJson(_m(j['requested_by'])),
      marketCode: _s(j['market_code']),
      currencyCode: _s(j['currency_code']),
      amount: _ns(j['amount']) ?? '0.00',
      renewalOf: _ns(j['renewal_of']),
      startsAt: _ns(j['starts_at']),
      endsAt: _ns(j['ends_at']),
      activatedAt: _ns(j['activated_at']),
      renewalOpensAt: _ns(j['renewal_opens_at']),
      payment: payment is Map<String, dynamic>
          ? SubscriptionPayment.fromJson(payment)
          : null,
      rejectedAt: _ns(j['rejected_at']),
      rejectionReason: _ns(j['rejection_reason']),
      cancelledAt: _ns(j['cancelled_at']),
      cancelReason: _ns(j['cancel_reason']),
      cancelledBy: _ns(j['cancelled_by']),
      refundDue: j['refund_due'] == true,
      refundNote: _ns(j['refund_note']),
      expiredAt: _ns(j['expired_at']),
      createdAt: _s(j['created_at']),
      updatedAt: _s(j['updated_at']),
      onlinePaymentAvailable: j['online_payment_available'] == true,
      founding: j['founding'] == true,
      quantity: (j['quantity'] as num?)?.toInt() ?? 1,
      category: _s(j['category']),
      unitLabel: _ns(j['unit_label']),
    );
  }

  final String id;
  final String invoiceNumber;
  final String planId;
  final String planName;

  /// Invoiced at the founding price (API 0.63.0).
  final bool founding;

  /// How many units were invoiced (API 0.70.0); 1 for a flat price.
  final int quantity;

  /// The plan's category, such as `LISTINGS` (API 0.70.0); empty when the
  /// API sent none.
  final String category;

  /// What a unit is, such as "property"; null for a flat price.
  final String? unitLabel;

  /// "3 (priced per property)"; null for a flat price.
  String? get quantityText =>
      unitLabel == null ? null : '$quantity (priced per $unitLabel)';

  /// The plan with its quantity: "Starter × 3"; the name alone for a flat
  /// price.
  String get planText => unitLabel == null ? planName : '$planName × $quantity';
  final String period;
  final String status;
  final Subscriber subscriber;
  final String? organisationId;
  final PersonRef requestedBy;
  final String marketCode;
  final String currencyCode;
  final String amount;
  final String? renewalOf;
  final String? startsAt;
  final String? endsAt;
  final String? activatedAt;
  final String? renewalOpensAt;
  final SubscriptionPayment? payment;
  final String? rejectedAt;
  final String? rejectionReason;
  final String? cancelledAt;
  final String? cancelReason;
  final String? cancelledBy;
  final bool refundDue;
  final String? refundNote;
  final String? expiredAt;
  final String createdAt;
  final String updatedAt;
  final bool onlinePaymentAvailable;

  /// The amount as "USD 30.00".
  String get amountText => moneyText(amount, currencyCode);

  /// "Quarterly"; a period this app does not know is its code in words.
  String get periodLabel => periodLabelOf(period);

  /// The status as shown: a paid renewal that has not started yet reads
  /// "Paid, starts later".
  (String, Tone) shownStatus([DateTime? now]) {
    if (status == 'ACTIVE') {
      final starts = DateTime.tryParse(startsAt ?? '');
      if (starts != null && starts.isAfter(now ?? DateTime.now())) {
        return ('Paid, starts later', Tone.info);
      }
    }
    return subscriptionStatuses[status] ?? (status, Tone.neutral);
  }
}

/// One entry of a subscription's history.
class SubscriptionEvent {
  const SubscriptionEvent({
    required this.id,
    required this.action,
    this.actorType = '',
    this.actorName = '',
    this.note = '',
    this.at = '',
  });

  factory SubscriptionEvent.fromJson(Map<String, dynamic> j) =>
      SubscriptionEvent(
        id: _s(j['id']),
        action: _s(j['action']),
        actorType: _s(j['actor_type']),
        actorName: _s(j['actor_name']),
        note: _s(j['note']),
        at: _s(j['at']),
      );

  final String id;
  final String action;
  final String actorType;
  final String actorName;
  final String note;
  final String at;

  String get label => eventLabels[action] ?? sentenceFromCode(action);
}

/// How many listings the subscriber has active against the plan's limit.
class SubscriptionUsage {
  const SubscriptionUsage({
    this.activeListings = 0,
    this.maxActiveListings,
    this.limitEnforced = false,
    this.packageCode,
  });

  factory SubscriptionUsage.fromJson(Map<String, dynamic> j) =>
      SubscriptionUsage(
        activeListings: (j['active_listings'] as num?)?.toInt() ?? 0,
        maxActiveListings: (j['max_active_listings'] as num?)?.toInt(),
        limitEnforced: j['limit_enforced'] == true,
        packageCode: _ns(j['package_code']),
      );

  final int activeListings;

  /// Null: no limit (or no plan).
  final int? maxActiveListings;
  final bool limitEnforced;
  final String? packageCode;
}

/// A subscription with its history and usage.
class SubscriptionDetail {
  const SubscriptionDetail({
    required this.subscription,
    this.events = const [],
    this.usage = const SubscriptionUsage(),
  });

  factory SubscriptionDetail.fromJson(Map<String, dynamic> j) =>
      SubscriptionDetail(
        subscription: Subscription.fromJson(_m(j['subscription'])),
        events: [
          for (final e in (j['events'] as List?) ?? const [])
            if (e is Map<String, dynamic>) SubscriptionEvent.fromJson(e),
        ],
        usage: SubscriptionUsage.fromJson(_m(j['usage'])),
      );

  final Subscription subscription;
  final List<SubscriptionEvent> events;
  final SubscriptionUsage usage;
}

/// A refund of an online payment.
class RefundView {
  const RefundView({
    required this.id,
    this.amount = '0.00',
    this.currencyCode = '',
    this.reason = '',
    this.status = '',
    this.providerRefundRef,
    this.requestedBy = const PersonRef(),
    this.createdAt = '',
    this.completedAt,
    this.failureReason,
  });

  factory RefundView.fromJson(Map<String, dynamic> j) => RefundView(
    id: _s(j['id']),
    amount: _ns(j['amount']) ?? '0.00',
    currencyCode: _s(j['currency_code']),
    reason: _s(j['reason']),
    status: _s(j['status']),
    providerRefundRef: _ns(j['provider_refund_ref']),
    requestedBy: PersonRef.fromJson(_m(j['requested_by'])),
    createdAt: _s(j['created_at']),
    completedAt: _ns(j['completed_at']),
    failureReason: _ns(j['failure_reason']),
  );

  final String id;
  final String amount;
  final String currencyCode;
  final String reason;
  final String status;
  final String? providerRefundRef;
  final PersonRef requestedBy;
  final String createdAt;
  final String? completedAt;
  final String? failureReason;

  (String, Tone) get shownStatus =>
      refundStatuses[status] ?? (sentenceFromCode(status), Tone.neutral);
}

/// An online checkout of a subscription invoice, as administrators see it.
class AdminPaymentView {
  const AdminPaymentView({
    required this.id,
    this.subscriptionId = '',
    this.invoiceNumber = '',
    this.provider = '',
    this.status = '',
    this.amount = '0.00',
    this.currencyCode = '',
    this.refundedAmount = '0.00',
    this.hostedUrl,
    this.expiresAt,
    this.createdAt = '',
    this.succeededAt,
    this.failedAt,
    this.expiredAt,
    this.refundedAt,
    this.subscriber = const Subscriber(),
    this.marketCode = '',
    this.providerRef,
    this.paymentRef,
    this.paidAmount,
    this.paidCurrencyCode,
    this.reviewReason,
    this.failureReason,
    this.openedBy,
    this.refunds = const [],
  });

  factory AdminPaymentView.fromJson(Map<String, dynamic> j) {
    final opened = j['opened_by'];
    return AdminPaymentView(
      id: _s(j['id']),
      subscriptionId: _s(j['subscription_id']),
      invoiceNumber: _s(j['invoice_number']),
      provider: _s(j['provider']),
      status: _s(j['status']),
      amount: _ns(j['amount']) ?? '0.00',
      currencyCode: _s(j['currency_code']),
      refundedAmount: _ns(j['refunded_amount']) ?? '0.00',
      hostedUrl: _ns(j['hosted_url']),
      expiresAt: _ns(j['expires_at']),
      createdAt: _s(j['created_at']),
      succeededAt: _ns(j['succeeded_at']),
      failedAt: _ns(j['failed_at']),
      expiredAt: _ns(j['expired_at']),
      refundedAt: _ns(j['refunded_at']),
      subscriber: Subscriber.fromJson(_m(j['subscriber'])),
      marketCode: _s(j['market_code']),
      providerRef: _ns(j['provider_ref']),
      paymentRef: _ns(j['payment_ref']),
      paidAmount: _ns(j['paid_amount']),
      paidCurrencyCode: _ns(j['paid_currency_code']),
      reviewReason: _ns(j['review_reason']),
      failureReason: _ns(j['failure_reason']),
      openedBy: opened is Map<String, dynamic>
          ? PersonRef.fromJson(opened)
          : null,
      refunds: [
        for (final r in (j['refunds'] as List?) ?? const [])
          if (r is Map<String, dynamic>) RefundView.fromJson(r),
      ],
    );
  }

  final String id;
  final String subscriptionId;
  final String invoiceNumber;
  final String provider;
  final String status;
  final String amount;
  final String currencyCode;
  final String refundedAmount;
  final String? hostedUrl;
  final String? expiresAt;
  final String createdAt;
  final String? succeededAt;
  final String? failedAt;
  final String? expiredAt;
  final String? refundedAt;
  final Subscriber subscriber;
  final String marketCode;
  final String? providerRef;
  final String? paymentRef;
  final String? paidAmount;
  final String? paidCurrencyCode;
  final String? reviewReason;
  final String? failureReason;
  final PersonRef? openedBy;
  final List<RefundView> refunds;

  /// The currency the money arrived in.
  String get refundCurrency => paidCurrencyCode ?? currencyCode;

  bool get hasRefunded =>
      (toMinor(refundedAmount) ?? BigInt.zero) > BigInt.zero;

  /// What is left to refund: paid (or invoiced) amount, less what was
  /// refunded and what is waiting for the provider. Exact.
  BigInt get refundableMinor {
    var left = toMinor(paidAmount ?? amount) ?? BigInt.zero;
    left -= toMinor(refundedAmount) ?? BigInt.zero;
    for (final r in refunds) {
      if (r.status == 'PENDING') left -= toMinor(r.amount) ?? BigInt.zero;
    }
    return left;
  }

  /// The status badge words and colour; a part refund adds how much.
  (String, Tone) get shownStatus {
    final known = paymentStatuses[status];
    if (known == null) return (sentenceFromCode(status), Tone.neutral);
    if (status == 'PARTIALLY_REFUNDED') {
      return (
        '${known.$1} (${moneyText(refundedAmount, currencyCode)})',
        known.$2,
      );
    }
    return known;
  }
}

/// The answer to a refund: the refund, the payment and the subscription.
class RefundResult {
  const RefundResult({
    required this.refund,
    required this.payment,
    required this.subscription,
  });

  factory RefundResult.fromJson(Map<String, dynamic> j) => RefundResult(
    refund: RefundView.fromJson(_m(j['refund'])),
    payment: AdminPaymentView.fromJson(_m(j['payment'])),
    subscription: Subscription.fromJson(_m(j['subscription'])),
  );

  final RefundView refund;
  final AdminPaymentView payment;
  final Subscription subscription;
}

/// A plan to filter by.
typedef PlanChoice = ({String id, String name, bool retired});

/// The administrator's subscription and online payment requests.
class SubscriptionsAdmin {
  SubscriptionsAdmin(this.api);

  final ApiClient api;

  static const pageSize = 20;

  /// `GET /v1/admin/subscriptions`.
  Future<Paged<Subscription>> list({
    String? status,
    String? planId,
    String? market,
    String? period,
    String? kind,
    String? q,
    int page = 1,
  }) async {
    final answer = await api.get(
      withQuery('/v1/admin/subscriptions', {
        'status': status,
        'plan_id': planId,
        'market': market,
        'period': period,
        'subscriber_kind': kind,
        'q': q,
        'page': page,
        'page_size': pageSize,
      }),
    );
    return Paged.fromJson(answer.body, Subscription.fromJson);
  }

  /// The plans to filter by, from `GET /v1/admin/subscription-plans`.
  Future<List<PlanChoice>> plans() async {
    final answer = await api.get('/v1/admin/subscription-plans');
    return [
      for (final p in (answer.body['plans'] as List?) ?? const [])
        if (p is Map<String, dynamic>)
          (
            id: _s(p['id']),
            name: _s(p['name']),
            retired: p['status'] == 'RETIRED',
          ),
    ];
  }

  String _path(String id) =>
      '/v1/admin/subscriptions/${Uri.encodeComponent(id)}';

  /// `GET /v1/admin/subscriptions/{id}`.
  Future<SubscriptionDetail> detail(String id) async =>
      SubscriptionDetail.fromJson((await api.get(_path(id))).body);

  /// Records the payment and activates the subscription.
  Future<SubscriptionDetail> approve(
    String id, {
    required String reference,
    required String amount,
    required String receivedOn,
    String note = '',
  }) async {
    final answer = await api.postJson('${_path(id)}/approve', {
      'payment_reference': reference,
      'amount': amount,
      'received_on': receivedOn,
      if (note.trim().isNotEmpty) 'note': note.trim(),
    });
    return SubscriptionDetail.fromJson(answer.body);
  }

  Map<String, dynamic> _endBody(String reason, bool refundDue, String note) => {
    'reason': reason,
    'refund_due': refundDue,
    if (refundDue && note.trim().isNotEmpty) 'refund_note': note.trim(),
  };

  /// Rejects a request waiting for payment.
  Future<SubscriptionDetail> reject(
    String id, {
    required String reason,
    bool refundDue = false,
    String refundNote = '',
  }) async => SubscriptionDetail.fromJson(
    (await api.postJson(
      '${_path(id)}/reject',
      _endBody(reason, refundDue, refundNote),
    )).body,
  );

  /// Cancels a subscription waiting for payment or in force.
  Future<SubscriptionDetail> cancel(
    String id, {
    required String reason,
    bool refundDue = false,
    String refundNote = '',
  }) async => SubscriptionDetail.fromJson(
    (await api.postJson(
      '${_path(id)}/cancel',
      _endBody(reason, refundDue, refundNote),
    )).body,
  );

  /// The subscription's online payments, newest first.
  Future<List<AdminPaymentView>> payments(String id) async {
    final answer = await api.get('${_path(id)}/payments');
    return [
      for (final p in (answer.body['payments'] as List?) ?? const [])
        if (p is Map<String, dynamic>) AdminPaymentView.fromJson(p),
    ];
  }

  /// Refunds an online payment through the provider. [key] is sent as
  /// `Idempotency-Key`, so a retry is not refunded twice.
  Future<RefundResult> refund(
    String id, {
    required String amount,
    required String reason,
    required String key,
  }) async {
    final answer = await api.postJson(
      '${_path(id)}/refund',
      {'amount': amount, 'reason': reason},
      headers: {'Idempotency-Key': key},
    );
    return RefundResult.fromJson(answer.body);
  }

  /// `GET /v1/admin/payments`.
  Future<Paged<AdminPaymentView>> listPayments({
    String? status,
    String? provider,
    String? q,
    int page = 1,
  }) async {
    final answer = await api.get(
      withQuery('/v1/admin/payments', {
        'status': status,
        'provider': provider,
        'q': q,
        'page': page,
        'page_size': pageSize,
      }),
    );
    return Paged.fromJson(answer.body, AdminPaymentView.fromJson);
  }
}
