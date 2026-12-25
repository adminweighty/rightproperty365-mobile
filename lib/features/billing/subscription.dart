import '../../core/api/api_client.dart';
import '../admin/billing/plans_data.dart'
    show FoundingOffer, SubscriptionPlan, planCategoryLabels;
import '../admin/billing/subscriptions_data.dart'
    show Subscriber, Subscription, SubscriptionUsage;

export '../admin/billing/plans_data.dart'
    show
        FoundingOffer,
        PlanPrice,
        SubscriptionPlan,
        planCategoryLabel,
        planPeriodRank,
        planPeriodWord;
export '../admin/billing/subscriptions_data.dart'
    show Subscriber, Subscription, SubscriptionPayment, SubscriptionUsage;

/// The account's own subscriptions and the price list (API 0.25.0, 0.63.0,
/// 0.70.0). The app shows them, withdraws a request that waits for payment
/// and asks for a renewal invoice. Choosing a plan and paying are on the
/// website: nothing in the app takes money.

/// One of the person's subscriptions, with how to pay it while it waits.
class MySubscription {
  const MySubscription(this.subscription, {this.paymentInstructions});

  static MySubscription? fromJson(Object? json) => json is Map<String, dynamic>
      ? MySubscription(
          Subscription.fromJson(json),
          paymentInstructions: switch (json['payment_instructions']) {
            final String s when s.trim().isNotEmpty => s.trim(),
            _ => null,
          },
        )
      : null;

  final Subscription subscription;

  /// PENDING_PAYMENT only: the bank transfer details, in the API's words.
  final String? paymentInstructions;
}

/// What one subscriber (the person, or an organisation they own) holds.
class MySubscriber {
  const MySubscriber({
    required this.subscriber,
    required this.usage,
    this.current,
    this.upcoming,
    this.pending,
    this.canRenew = false,
    this.history = const [],
    this.extras = const [],
  });

  factory MySubscriber.fromJson(Map<String, dynamic> json) {
    List<MySubscription> list(Object? items) => [
      for (final item in items as List? ?? const [])
        ?MySubscription.fromJson(item),
    ];
    return MySubscriber(
      subscriber: Subscriber.fromJson(
        json['subscriber'] as Map<String, dynamic>? ?? const {},
      ),
      current: MySubscription.fromJson(json['current']),
      upcoming: MySubscription.fromJson(json['upcoming']),
      pending: MySubscription.fromJson(json['pending']),
      canRenew: json['can_renew'] == true,
      usage: SubscriptionUsage.fromJson(
        json['usage'] as Map<String, dynamic>? ?? const {},
      ),
      history: list(json['history']),
      extras: list(json['extras']),
    );
  }

  final Subscriber subscriber;

  /// The listings plan: the one running, a paid renewal that starts later,
  /// and a request that waits for payment.
  final MySubscription? current;
  final MySubscription? upcoming;
  final MySubscription? pending;
  final bool canRenew;
  final SubscriptionUsage usage;
  final List<MySubscription> history;

  /// Everything else the account holds or has asked for (API 0.70.0):
  /// hosting, directory, seeker, checks and add-ons.
  final List<MySubscription> extras;

  bool get empty =>
      current == null &&
      upcoming == null &&
      pending == null &&
      extras.isEmpty &&
      history.isEmpty;
}

/// One checkout attempt of an invoice, as the account sees it. Read only:
/// the app starts none.
class PaymentAttempt {
  const PaymentAttempt({
    required this.id,
    required this.status,
    required this.amount,
    required this.currencyCode,
    required this.provider,
    required this.createdAt,
  });

  factory PaymentAttempt.fromJson(Map<String, dynamic> json) => PaymentAttempt(
    id: '${json['id'] ?? ''}',
    status: '${json['status'] ?? ''}',
    amount: '${json['amount'] ?? '0.00'}',
    currencyCode: '${json['currency_code'] ?? ''}',
    provider: '${json['provider'] ?? ''}',
    createdAt: '${json['created_at'] ?? ''}',
  );

  final String id;
  final String status;
  final String amount;
  final String currencyCode;
  final String provider;
  final String createdAt;

  String get statusLabel => switch (status) {
    'OPEN' => 'Started, not finished',
    'SUCCEEDED' => 'Paid',
    'FAILED' => 'Failed',
    'EXPIRED' => 'Expired',
    'REVIEW' => 'Being checked',
    'PARTIALLY_REFUNDED' => 'Partly refunded',
    'REFUNDED' => 'Refunded',
    _ => status,
  };
}

/// The price list: the plans on offer, in the API's order.
class PriceList {
  const PriceList({
    required this.plans,
    required this.paymentNote,
    this.founding,
    this.currencyCode,
  });

  factory PriceList.fromJson(Map<String, dynamic> json) => PriceList(
    plans: [
      // The public list calls them packages; the account's list, plans.
      for (final p in (json['packages'] ?? json['plans']) as List? ?? const [])
        if (p is Map<String, dynamic>) SubscriptionPlan.fromJson(p),
    ],
    paymentNote: json['payment_note'] as String? ?? '',
    founding: json['founding'] is Map<String, dynamic>
        ? FoundingOffer.fromJson(json['founding'] as Map<String, dynamic>)
        : null,
    currencyCode: json['currency_code'] as String?,
  );

  final List<SubscriptionPlan> plans;
  final String paymentNote;
  final FoundingOffer? founding;

  /// The account's own list is in one currency; the public one is not.
  final String? currencyCode;

  /// The plans under each category, categories in the schedule's order and
  /// only those that have a plan. An unknown category comes last.
  List<({String category, List<SubscriptionPlan> plans})> get byCategory {
    final order = planCategoryLabels.keys.toList();
    final groups = <String, List<SubscriptionPlan>>{};
    for (final plan in plans) {
      groups.putIfAbsent(plan.category, () => []).add(plan);
    }
    int rank(String c) => order.contains(c) ? order.indexOf(c) : order.length;
    final keys = groups.keys.toList()
      ..sort((a, b) {
        final by = rank(a).compareTo(rank(b));
        return by != 0 ? by : a.compareTo(b);
      });
    return [for (final k in keys) (category: k, plans: groups[k]!)];
  }
}

/// The listing package and quota of a direct owner in one market
/// (`GET /v1/me/package`, API 0.37.0).
class PackageUsage {
  const PackageUsage({
    required this.marketName,
    required this.message,
    required this.used,
    this.packageName,
    this.limit,
    this.atLimit = false,
    this.overLimit = false,
  });

  factory PackageUsage.fromJson(Map<String, dynamic> json) => PackageUsage(
    marketName:
        (json['market'] as Map?)?['name'] as String? ??
        '${(json['market'] as Map?)?['code'] ?? ''}',
    packageName: (json['package'] as Map?)?['name'] as String?,
    limit: (json['limit'] as num?)?.toInt(),
    used: (json['used'] as num?)?.toInt() ?? 0,
    atLimit: json['at_limit'] == true,
    overLimit: json['over_limit'] == true,
    message: json['message'] as String? ?? '',
  );

  final String marketName;
  final String? packageName;

  /// null: no limit.
  final int? limit;
  final int used;
  final bool atLimit;
  final bool overLimit;

  /// The API's own sentence about the quota.
  final String message;

  String get usedText =>
      limit == null ? '$used listings, no limit' : '$used of $limit listings';
}

class MySubscriptionsRepository {
  MySubscriptionsRepository(this._api);

  final ApiClient _api;

  static String _one(String id) =>
      '/v1/me/subscriptions/${Uri.encodeComponent(id)}';

  /// The person and each organisation they own, with what each holds.
  Future<List<MySubscriber>> mine() async {
    final body = (await _api.get('/v1/me/subscriptions')).body;
    return [
      for (final s in body['subscribers'] as List? ?? const [])
        if (s is Map<String, dynamic>) MySubscriber.fromJson(s),
    ];
  }

  /// The plans this account may take, in its currency.
  Future<PriceList> plans() async =>
      PriceList.fromJson((await _api.get('/v1/me/subscription-plans')).body);

  /// The public price list. Needs no account.
  Future<PriceList> pricing() async =>
      PriceList.fromJson((await _api.get('/v1/pricing')).body);

  /// A direct owner's listing package, market by market. Empty for anybody
  /// else (the API answers 403) and when it cannot be read: the page is
  /// about the subscriptions, and this is an extra line on it.
  Future<List<PackageUsage>> package() async {
    try {
      final body = (await _api.get('/v1/me/package')).body;
      return [
        for (final m in body['markets'] as List? ?? const [])
          if (m is Map<String, dynamic>) PackageUsage.fromJson(m),
      ];
    } on ApiFailure {
      return const [];
    }
  }

  /// The online payment attempts of one invoice, newest first. Empty when
  /// there are none or they cannot be read.
  Future<List<PaymentAttempt>> payments(String subscriptionId) async {
    try {
      final body = (await _api.get('${_one(subscriptionId)}/payments')).body;
      return [
        for (final p in body['payments'] as List? ?? const [])
          if (p is Map<String, dynamic>) PaymentAttempt.fromJson(p),
      ];
    } on ApiFailure {
      return const [];
    }
  }

  /// Withdraws a request that waits for payment.
  Future<void> cancel(String subscriptionId) async {
    try {
      await _api.post('${_one(subscriptionId)}/cancel');
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  /// Asks for the next period's invoice (from 30 days before the end).
  /// Nothing is paid: the invoice is settled as the payment note says.
  Future<MySubscription?> renew(String subscriptionId) async {
    try {
      final body = (await _api.postJson(
        '${_one(subscriptionId)}/renew',
        const {},
      )).body;
      return MySubscription.fromJson(body['subscription']);
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  static ApiFailure _explained(ApiFailure failure) {
    if (failure.isNetwork) return failure;
    final message = switch (failure.code) {
      'RENEWAL_NOT_OPEN' =>
        'It is too early to renew. Renewal opens 30 days before the end.',
      'SUBSCRIPTION_PENDING_EXISTS' =>
        'There is already a request waiting for payment. Pay it or '
            'withdraw it first.',
      'SUBSCRIPTION_STATE_CONFLICT' =>
        'This has changed since the page was loaded. It has been '
            'refreshed.',
      'SUBSCRIPTION_NOT_FOUND' =>
        'We could not find that subscription. The page has been refreshed.',
      'PLAN_NOT_AVAILABLE' || 'PRICE_NOT_AVAILABLE' || 'PLAN_RETIRED' =>
        'This plan is no longer offered. Choose another on the website.',
      'PLAN_OFFER_ENDED' =>
        'This offer has ended. Choose another plan on the website.',
      'NOT_ORGANISATION_OWNER' =>
        'Only the owner of the organisation can change its subscription.',
      _ => null,
    };
    return message == null ? failure : failure.withMessage(message);
  }
}
