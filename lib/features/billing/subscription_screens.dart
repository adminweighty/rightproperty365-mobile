import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/config.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../admin/billing/subscriptions_data.dart' show periodLabelOf;
import '../admin/kit/admin_format.dart' show formatDay, moneyText;
import 'subscription.dart';

/// Said wherever the app stops and the website takes over.
const paymentOnWebsiteNote =
    'Payment is on the website. Choosing a plan and paying open '
    'rightproperty365.com in your browser; nothing is paid in the app.';

/// Where plans are chosen and paid on the website.
Uri subscriptionOnWebsite() =>
    Uri.parse('${AppConfig.webBaseUrl}/account/subscription');

Future<void> _openWebsite(BuildContext context, Uri url) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await AppScope.of(context).openLink(url);
  if (!opened) {
    messenger.showSnackBar(
      SnackBar(content: Text('We could not open the website. Go to $url')),
    );
  }
}

(String, BadgeTone) _status(Subscription s) => switch (s.status) {
  'PENDING_PAYMENT' => ('Waiting for payment', BadgeTone.accent),
  'ACTIVE' => ('Active', BadgeTone.success),
  'EXPIRED' => ('Ended', BadgeTone.neutral),
  'REJECTED' => ('Not accepted', BadgeTone.neutral),
  'CANCELLED' => ('Cancelled', BadgeTone.neutral),
  _ => (s.status, BadgeTone.neutral),
};

/// "3 × property" for a plan priced per unit.
String? _quantity(Subscription s) =>
    s.unitLabel == null ? null : '${s.quantity} × ${s.unitLabel}';

typedef _Loaded = ({List<MySubscriber> subscribers, List<PackageUsage> usage});

/// The account's subscriptions: what it holds, what waits for payment and
/// what it paid. A waiting request can be withdrawn and a running plan
/// renewed; a plan is chosen and paid on the website.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  Future<_Loaded>? _load;
  String? _busy;
  ({String message, bool ok})? _note;

  MySubscriptionsRepository get _repo => AppScope.of(context).subscriptions;

  Future<_Loaded> _read() async {
    final usage = _repo.package();
    return (subscribers: await _repo.mine(), usage: await usage);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  Future<void> _reload() async {
    final next = _read();
    setState(() {
      _load = next;
    });
    await next.then<void>((_) {}, onError: (_) {});
  }

  Future<void> _cancel(Subscription s) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw this request?'),
        content: Text(
          'Invoice ${s.invoiceNumber} for ${s.planName} will be cancelled. '
          'Nothing has been paid for it. You can ask again on the website.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('subscription-cancel-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _act(
      s.id,
      () => _repo.cancel(s.id),
      'The request was withdrawn. Nothing is owed for it.',
    );
  }

  Future<void> _renew(Subscription s) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ask for a renewal invoice?'),
        content: Text(
          'We will raise an invoice for another period of ${s.planName} '
          '(${periodLabelOf(s.period)}). The new period starts once the '
          'payment is recorded. $paymentOnWebsiteNote',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('subscription-renew-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ask for the invoice'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _act(
      s.id,
      () => _repo.renew(s.id),
      'Your renewal invoice has been raised. It is listed below as '
      'waiting for payment.',
    );
  }

  Future<void> _act(
    String id,
    Future<void> Function() action,
    String done,
  ) async {
    setState(() {
      _busy = id;
      _note = null;
    });
    try {
      await action();
      if (!mounted) return;
      _note = (message: done, ok: true);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      _note = (
        message: failure.isNetwork
            ? 'We could not reach the service. Check your connection and '
                  'try again.'
            : failure.message,
        ok: false,
      );
    }
    _busy = null;
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Subscription')),
      body: AsyncView<_Loaded>(
        future: _load!,
        onRetry: _reload,
        builder: (context, loaded) => RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              if (_note case final note?) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    note.message,
                    key: const Key('subscription-note'),
                    style: text.bodyLarge?.copyWith(
                      color: note.ok
                          ? null
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: Space.x3),
              ],
              for (final u in loaded.usage)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: BrandCard(
                    key: const Key('package-usage'),
                    child: Padding(
                      padding: const EdgeInsets.all(Space.x4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            u.packageName == null
                                ? 'Listing package (${u.marketName})'
                                : '${u.packageName} (${u.marketName})',
                            style: text.titleMedium,
                          ),
                          Text(u.usedText, style: text.bodyMedium),
                          if (u.message.isNotEmpty)
                            Text(
                              u.message,
                              style: text.bodySmall?.copyWith(
                                color: u.overLimit || u.atLimit
                                    ? Theme.of(context).colorScheme.error
                                    : c.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (loaded.subscribers.isEmpty)
                const MessageView(
                  key: Key('subscription-none'),
                  icon: Icons.workspace_premium_outlined,
                  title: 'No subscription',
                  body:
                      'This account has no plan and has not asked for one. '
                      'See the prices, then choose a plan on the website.',
                ),
              for (final s in loaded.subscribers) ...[
                if (loaded.subscribers.length > 1) ...[
                  SectionHeading(s.subscriber.name),
                  const SizedBox(height: Space.x2),
                ],
                ..._subscriber(s),
                const SizedBox(height: Space.x4),
              ],
              BrandCard(
                child: Padding(
                  padding: const EdgeInsets.all(Space.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        paymentOnWebsiteNote,
                        key: const Key('payment-on-website'),
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: Space.x3),
                      FilledButton.icon(
                        key: const Key('subscription-website'),
                        onPressed: () =>
                            _openWebsite(context, subscriptionOnWebsite()),
                        icon: const Icon(Icons.open_in_new),
                        label: const Text(
                          'Choose a plan or pay on the website',
                        ),
                      ),
                      const SizedBox(height: Space.x2),
                      OutlinedButton(
                        key: const Key('subscription-prices'),
                        onPressed: () => context.push(Routes.pricing),
                        child: const Text('See the prices'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _subscriber(MySubscriber s) {
    final text = Theme.of(context).textTheme;
    final usage = s.usage;
    return [
      if (s.empty)
        Text(
          'No plan yet, and none asked for.',
          key: Key('subscriber-empty-${s.subscriber.id}'),
          style: text.bodyMedium,
        ),
      if (s.current case final current?)
        _SubscriptionCard(
          key: Key('subscription-current-${current.subscription.id}'),
          heading: 'Your plan',
          item: current,
          extra: [
            if (usage.maxActiveListings case final max?)
              '${usage.activeListings} of $max active listings used'
            else if (usage.activeListings > 0)
              '${usage.activeListings} active listings',
          ],
          actions: [
            if (s.canRenew)
              FilledButton.tonal(
                key: Key('subscription-renew-${current.subscription.id}'),
                onPressed: _busy == null
                    ? () => _renew(current.subscription)
                    : null,
                child: Text(
                  _busy == current.subscription.id ? 'Working…' : 'Renew',
                ),
              ),
          ],
        ),
      if (s.upcoming case final upcoming?)
        _SubscriptionCard(
          key: Key('subscription-upcoming-${upcoming.subscription.id}'),
          heading: 'Paid renewal',
          item: upcoming,
        ),
      if (s.pending case final pending?)
        _waiting(pending, 'Waiting for payment'),
      if (s.extras.isNotEmpty) ...[
        const SizedBox(height: Space.x2),
        const SectionHeading('Other services'),
        const SizedBox(height: Space.x2),
        for (final e in s.extras)
          e.subscription.status == 'PENDING_PAYMENT'
              ? _waiting(e, planCategoryLabel(e.subscription.category))
              : _SubscriptionCard(
                  key: Key('subscription-extra-${e.subscription.id}'),
                  heading: planCategoryLabel(e.subscription.category),
                  item: e,
                ),
      ],
      if (s.history.isNotEmpty) ...[
        const SizedBox(height: Space.x2),
        const SectionHeading('Earlier'),
        const SizedBox(height: Space.x2),
        for (final h in s.history)
          _SubscriptionCard(
            key: Key('subscription-history-${h.subscription.id}'),
            item: h,
            compact: true,
          ),
      ],
    ];
  }

  Widget _waiting(MySubscription item, String heading) => _SubscriptionCard(
    key: Key('subscription-pending-${item.subscription.id}'),
    heading: heading,
    item: item,
    actions: [
      FilledButton.icon(
        key: Key('subscription-pay-${item.subscription.id}'),
        onPressed: () => _openWebsite(context, subscriptionOnWebsite()),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Pay on the website'),
      ),
      TextButton(
        key: Key('subscription-cancel-${item.subscription.id}'),
        onPressed: _busy == null ? () => _cancel(item.subscription) : null,
        child: Text(
          _busy == item.subscription.id ? 'Working…' : 'Withdraw the request',
        ),
      ),
    ],
  );
}

/// One subscription: the plan, its dates, what was invoiced and paid.
class _SubscriptionCard extends StatefulWidget {
  const _SubscriptionCard({
    super.key,
    required this.item,
    this.heading,
    this.extra = const [],
    this.actions = const [],
    this.compact = false,
  });

  final MySubscription item;
  final String? heading;
  final List<String> extra;
  final List<Widget> actions;
  final bool compact;

  @override
  State<_SubscriptionCard> createState() => _SubscriptionCardState();
}

class _SubscriptionCardState extends State<_SubscriptionCard> {
  Future<List<PaymentAttempt>>? _attempts;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Online attempts exist only where the server has a payment gateway.
    final s = widget.item.subscription;
    if (!widget.compact && s.onlinePaymentAvailable) {
      _attempts ??= AppScope.of(context).subscriptions.payments(s.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final s = widget.item.subscription;
    final (label, tone) = _status(s);
    final payment = s.payment;
    final lines = [
      [
        periodLabelOf(s.period),
        ?_quantity(s),
        moneyText(s.amount, s.currencyCode),
        if (s.founding) 'founding price',
      ].join(' · '),
      'Invoice ${s.invoiceNumber}',
      if (s.startsAt != null && s.endsAt != null)
        '${formatDay(s.startsAt)} to ${formatDay(s.endsAt)}'
      else if (s.endsAt != null)
        'Ends ${formatDay(s.endsAt)}',
      if (s.status == 'ACTIVE' && s.renewalOpensAt != null)
        'Renewal opens ${formatDay(s.renewalOpensAt)}',
      ...widget.extra,
      if (s.status == 'REJECTED' && s.rejectionReason != null)
        'Reason: ${s.rejectionReason}',
      if (s.status == 'CANCELLED' && s.cancelReason != null)
        'Reason: ${s.cancelReason}',
      if (s.refundDue)
        'A refund is due${s.refundNote == null ? '' : ': ${s.refundNote}'}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: BrandCard(
        child: Padding(
          padding: const EdgeInsets.all(Space.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.heading case final heading?)
                Text(heading, style: text.labelLarge?.copyWith(color: c.muted)),
              Wrap(
                spacing: Space.x2,
                runSpacing: Space.x1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(s.planName, style: text.titleMedium),
                  AppBadge(label, tone: tone),
                ],
              ),
              const SizedBox(height: Space.x1),
              for (final line in lines.take(widget.compact ? 3 : lines.length))
                Text(line, style: text.bodyMedium),
              if (!widget.compact && payment != null) ...[
                const SizedBox(height: Space.x2),
                Text('Payment', style: text.labelLarge),
                Text(
                  [
                    moneyText(payment.amount, s.currencyCode),
                    'received ${formatDay(payment.receivedOn)}',
                    'reference ${payment.reference}',
                    payment.byGateway ? 'paid online' : 'recorded by our team',
                  ].join(' · '),
                  key: Key('subscription-payment-${s.id}'),
                  style: text.bodyMedium,
                ),
              ],
              if (_attempts != null)
                FutureBuilder<List<PaymentAttempt>>(
                  future: _attempts,
                  builder: (context, snapshot) {
                    final attempts = snapshot.data ?? const [];
                    if (attempts.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: Space.x2),
                        Text('Online payments', style: text.labelLarge),
                        for (final a in attempts)
                          Text(
                            [
                              moneyText(a.amount, a.currencyCode),
                              a.statusLabel,
                              formatDay(a.createdAt),
                            ].join(' · '),
                            style: text.bodyMedium,
                          ),
                      ],
                    );
                  },
                ),
              if (!widget.compact &&
                  widget.item.paymentInstructions != null) ...[
                const SizedBox(height: Space.x2),
                Text('How to pay', style: text.labelLarge),
                Text(
                  widget.item.paymentInstructions!,
                  key: Key('subscription-instructions-${s.id}'),
                  style: text.bodyMedium,
                ),
              ],
              if (widget.actions.isNotEmpty) ...[
                const SizedBox(height: Space.x3),
                Wrap(
                  spacing: Space.x2,
                  runSpacing: Space.x2,
                  children: widget.actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "USD 24.00 quarterly" for each price, shortest period first.
List<String> planPriceLines(SubscriptionPlan plan) {
  final prices = [...plan.prices]
    ..sort((a, b) {
      final by = a.currency.compareTo(b.currency);
      return by != 0
          ? by
          : planPeriodRank(a.period).compareTo(planPeriodRank(b.period));
    });
  final per = plan.unitLabel == null ? '' : ' per ${plan.unitLabel}';
  return [
    for (final p in prices)
      '${moneyText(p.amount, p.currency)}$per, '
          '${planPeriodWord(p.period)}',
  ];
}

/// The price list: every plan on offer, grouped as the fees schedule is.
/// The account's own list when signed in (its currency, the plans its roles
/// may take), the public one otherwise.
class PricingScreen extends StatefulWidget {
  const PricingScreen({super.key});

  @override
  State<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends State<PricingScreen> {
  Future<({PriceList list, bool mine})>? _load;

  Future<({PriceList list, bool mine})> _read() async {
    final services = AppScope.of(context);
    if (services.auth.signedIn) {
      try {
        final mine = await services.subscriptions.plans();
        if (mine.plans.isNotEmpty) return (list: mine, mine: true);
      } on ApiFailure catch (failure) {
        // Offline is offline; anything else falls back to the public list.
        if (failure.isNetwork) rethrow;
      }
    }
    return (list: await services.subscriptions.pricing(), mine: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Prices')),
      body: AsyncView<({PriceList list, bool mine})>(
        future: _load!,
        onRetry: () => setState(() {
          _load = _read();
        }),
        builder: (context, loaded) {
          final list = loaded.list;
          if (list.plans.isEmpty) {
            return const MessageView(
              key: Key('pricing-empty'),
              icon: Icons.sell_outlined,
              title: 'No prices to show',
              body: 'The price list is being prepared. Please look again soon.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              Text(
                loaded.mine
                    ? 'The plans your account can take.'
                    : 'What RightProperty365 costs. Browsing and enquiring '
                          'are free.',
                style: text.bodyLarge?.copyWith(color: c.muted),
              ),
              const SizedBox(height: Space.x4),
              for (final group in list.byCategory) ...[
                SectionHeading(
                  planCategoryLabel(
                    group.category,
                    group.plans.first.categoryLabel,
                  ),
                ),
                const SizedBox(height: Space.x2),
                for (final plan in group.plans)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.x3),
                    child: BrandCard(
                      key: Key('pricing-plan-${plan.id}'),
                      child: Padding(
                        padding: const EdgeInsets.all(Space.x4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(plan.name, style: text.titleMedium),
                            for (final line in planPriceLines(plan))
                              Text(
                                line,
                                style: text.titleSmall?.copyWith(
                                  color: c.primaryInk,
                                ),
                              ),
                            if (plan.perUnit)
                              Text(plan.unitsText, style: text.bodySmall),
                            if (plan.offerEndsOn != null)
                              Text(
                                'Offer ends ${formatDay(plan.offerEndsOn)}',
                                style: text.bodySmall,
                              ),
                            if (plan.description.isNotEmpty) ...[
                              const SizedBox(height: Space.x2),
                              Text(plan.description, style: text.bodyMedium),
                            ],
                            for (final benefit in plan.benefits)
                              Padding(
                                padding: const EdgeInsets.only(top: Space.x1),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ExcludeSemantics(
                                      child: Icon(
                                        Icons.check,
                                        size: 18,
                                        color: c.primaryInk,
                                      ),
                                    ),
                                    const SizedBox(width: Space.x2),
                                    Expanded(
                                      child: Text(
                                        benefit,
                                        style: text.bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: Space.x3),
              ],
              if (list.paymentNote.isNotEmpty) ...[
                Text(list.paymentNote, style: text.bodySmall),
                const SizedBox(height: Space.x3),
              ],
              Text(
                paymentOnWebsiteNote,
                key: const Key('payment-on-website'),
                style: text.bodyMedium,
              ),
              const SizedBox(height: Space.x3),
              FilledButton.icon(
                key: const Key('pricing-website'),
                onPressed: () => _openWebsite(
                  context,
                  loaded.mine
                      ? subscriptionOnWebsite()
                      : Uri.parse('${AppConfig.webBaseUrl}/pricing'),
                ),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Choose a plan on the website'),
              ),
            ],
          );
        },
      ),
    );
  }
}
