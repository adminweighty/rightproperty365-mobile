import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show countryName;
import '../admin_links.dart';
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'plans_data.dart' show planCategoryLabel;
import 'subscriptions_data.dart';

const _listIntro =
    'Plans professionals asked for. Each request is an invoice. A transfer is '
    'recorded here when it arrives, which activates the subscription; when '
    'online payment is on, a confirmed online payment activates it by itself.';

const _statusChoices = <ChipChoice<String?>>[
  (value: 'PENDING_PAYMENT', label: 'Awaiting payment'),
  (value: 'ACTIVE', label: 'Active'),
  (value: 'EXPIRED', label: 'Ended'),
  (value: 'REJECTED', label: 'Rejected'),
  (value: 'CANCELLED', label: 'Cancelled'),
  (value: null, label: 'All'),
];

/// A link in a label/value row, at least 48 points tall.
Widget _link(String label, VoidCallback onTap, Key key) => Align(
  alignment: Alignment.centerLeft,
  child: TextButton(
    key: key,
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(48, 48),
      alignment: Alignment.centerLeft,
    ),
    onPressed: onTap,
    child: Text(label, textAlign: TextAlign.left),
  ),
);

/// Every subscription request, filtered by status, plan, period, country,
/// kind of subscriber and a search.
class AdminSubscriptionsScreen extends StatefulWidget {
  const AdminSubscriptionsScreen({super.key});

  @override
  State<AdminSubscriptionsScreen> createState() =>
      _AdminSubscriptionsScreenState();
}

class _AdminSubscriptionsScreenState extends State<AdminSubscriptionsScreen> {
  SubscriptionsAdmin? _repo;
  String? _status = 'PENDING_PAYMENT';
  String? _plan, _period, _market, _kind;
  String _q = '';
  String? _draftPlan, _draftPeriod, _draftMarket, _draftKind;
  final _search = TextEditingController();
  int _formVersion = 0;
  List<PlanChoice> _plans = const [];
  List<Country> _countries = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repo != null) return;
    final api = adminApi(context);
    _repo = SubscriptionsAdmin(api);
    if (!adminMay(context, AdminRoles.subscriptionRead)) return;
    _loadChoices(api);
  }

  Future<void> _loadChoices(ApiClient api) async {
    try {
      final plans = await _repo!.plans();
      if (mounted) setState(() => _plans = plans);
    } on ApiFailure {
      // Only "Any plan" then.
    }
    final countries = await adminCountries(api);
    if (mounted) setState(() => _countries = countries);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _filtered =>
      _plan != null ||
      _period != null ||
      _market != null ||
      _kind != null ||
      _q.isNotEmpty;

  void _apply() => setState(() {
    _plan = _draftPlan;
    _period = _draftPeriod;
    _market = _draftMarket;
    _kind = _draftKind;
    _q = _search.text.trim();
  });

  void _clear() => setState(() {
    _plan = _period = _market = _kind = null;
    _draftPlan = _draftPeriod = _draftMarket = _draftKind = null;
    _q = '';
    _search.clear();
    _formVersion++;
  });

  String _country(String code) {
    for (final c in _countries) {
      if (c.code == code) return c.name;
    }
    return code.isEmpty ? '' : countryName(code);
  }

  Widget _filters() => KeyedSubtree(
    key: ValueKey('subscription-filters-$_formVersion'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('subscription-search'),
          controller: _search,
          maxLength: 100,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _apply(),
          decoration: const InputDecoration(
            labelText: 'Invoice number or subscriber',
            hintText: 'RPS-2026-000123',
            counterText: '',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('subscription-plan'),
          label: 'Package',
          anyLabel: 'Any plan',
          value: _draftPlan,
          options: [
            for (final p in _plans)
              SelectOption(p.id, p.retired ? '${p.name} (retired)' : p.name),
          ],
          onChanged: (v) => _draftPlan = v,
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('subscription-period'),
          label: 'Period',
          anyLabel: 'Any period',
          value: _draftPeriod,
          options: [
            for (final p in periodLabels.entries) SelectOption(p.key, p.value),
          ],
          onChanged: (v) => _draftPeriod = v,
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('subscription-country'),
          label: 'Country',
          anyLabel: 'Every country',
          value: _draftMarket,
          options: countryOptions(_countries),
          onChanged: (v) => _draftMarket = v,
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('subscription-kind'),
          label: 'Subscriber',
          anyLabel: 'People and organisations',
          value: _draftKind,
          options: const [
            SelectOption('INDIVIDUAL', 'People'),
            SelectOption('ORGANISATION', 'Organisations'),
          ],
          onChanged: (v) => _draftKind = v,
        ),
        const SizedBox(height: Space.x3),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            FilledButton(
              key: const Key('subscription-filter'),
              onPressed: _apply,
              child: const Text('Filter'),
            ),
            if (_filtered)
              TextButton(
                key: const Key('subscription-clear'),
                onPressed: _clear,
                child: const Text('Clear filters'),
              ),
          ],
        ),
        const SizedBox(height: Space.x4),
      ],
    ),
  );

  Widget _row(BuildContext context, Subscription s) {
    final (label, tone) = s.shownStatus();
    final pending = s.status == 'PENDING_PAYMENT';
    void open() => openAdminSubscription(context, s.id);
    final range = s.startsAt != null && s.endsAt != null
        ? ' · ${formatDay(s.startsAt)} to ${formatDay(s.endsAt)}'
        : '';
    return AdminRow(
      key: Key('subscription-${s.id}'),
      title: s.invoiceNumber,
      mono: true,
      onTap: open,
      badges: [
        ToneBadge(label, tone: tone),
        if (s.marketCode.isNotEmpty) ToneBadge(s.marketCode, tone: Tone.accent),
        if (s.refundDue) const ToneBadge('Refund due', tone: Tone.danger),
        if (s.founding) const ToneBadge('Founding price', tone: Tone.primary),
      ],
      lines: [
        Text('${s.subscriber.name} ${kindText(s.subscriber.kind)}'),
        MetaText(
          [
            s.planText,
            s.periodLabel,
            s.amountText,
            _country(s.marketCode),
          ].where((t) => t.isNotEmpty).join(' · '),
        ),
        MetaText('Requested ${formatDay(s.createdAt)}$range'),
      ],
      trailing: pending
          ? FilledButton(
              key: Key('open-subscription-${s.id}'),
              onPressed: open,
              child: const Text('Open'),
            )
          : OutlinedButton(
              key: Key('open-subscription-${s.id}'),
              onPressed: open,
              child: const Text('Open'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.subscriptionRead)) {
      return const AdminPageFrame(
        title: 'Subscriptions',
        children: [
          RoleNoAccess(
            what: 'the subscriptions',
            roles: AdminRoles.subscriptionRead,
          ),
        ],
      );
    }
    final repo = _repo!;
    final filters = (_status, _plan, _period, _market, _kind, _q);
    return AdminPageFrame(
      title: 'Subscriptions',
      children: [
        const AdminIntro('Subscriptions', _listIntro),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            OutlinedButton(
              key: const Key('open-payments'),
              onPressed: () => openAdminPayments(context),
              child: const Text('Online payments'),
            ),
            OutlinedButton(
              key: const Key('open-plans'),
              onPressed: () => openAdminPlans(context),
              child: const Text('Plans'),
            ),
          ],
        ),
        const SizedBox(height: Space.x4),
        ChipBar<String?>(
          label: 'Subscription status',
          choices: _statusChoices,
          selected: _status,
          keyPrefix: 'subscription-status',
          onSelected: (v) => setState(() => _status = v),
        ),
        _filters(),
        PagedList<Subscription>(
          filters: filters,
          load: (page) => repo.list(
            status: _status,
            planId: _plan,
            market: _market,
            period: _period,
            kind: _kind,
            q: _q,
            page: page,
          ),
          itemBuilder: _row,
          loadingLabel: 'Loading the subscriptions',
          noun: ('subscription', 'subscriptions'),
          empty: EmptyBlock(
            _filtered
                ? 'No subscriptions match those filters'
                : _status == 'PENDING_PAYMENT'
                ? 'Nothing is waiting for payment'
                : 'No subscriptions here',
          ),
        ),
      ],
    );
  }
}

/// One subscription: its details, the payment, online payments, usage and
/// history, with the actions a finance administrator may take.
class AdminSubscriptionScreen extends StatefulWidget {
  const AdminSubscriptionScreen({super.key, required this.id});

  final String id;

  @override
  State<AdminSubscriptionScreen> createState() =>
      _AdminSubscriptionScreenState();
}

class _AdminSubscriptionScreenState extends State<AdminSubscriptionScreen> {
  SubscriptionsAdmin? _repo;
  SubscriptionDetail? _detail;
  Object? _error;
  bool _notFound = false;
  List<AdminPaymentView>? _payments;
  Object? _paymentsError;
  Outcome? _outcome;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repo != null) return;
    _repo = SubscriptionsAdmin(adminApi(context));
    if (adminMay(context, AdminRoles.subscriptionRead)) _load();
  }

  Future<void> _load({Outcome? outcome}) async {
    setState(() {
      _error = null;
      _outcome = outcome;
    });
    _loadPayments();
    try {
      final detail = await _repo!.detail(widget.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _notFound = false;
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        if (f.status == 404) {
          _notFound = true;
        } else {
          _error = f;
        }
      });
    }
  }

  Future<void> _loadPayments() async {
    setState(() {
      _payments = null;
      _paymentsError = null;
    });
    try {
      final list = await _repo!.payments(widget.id);
      if (mounted) setState(() => _payments = list);
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        if (f.status == 404) {
          _payments = const [];
        } else {
          _paymentsError = f;
        }
      });
    }
  }

  void _replaced(SubscriptionDetail detail, Outcome outcome) => setState(() {
    _detail = detail;
    _outcome = outcome;
  });

  Future<void> _end({required bool reject}) async {
    final s = _detail!.subscription;
    const shortReason =
        'Write a reason of at least 3 characters. The requester is emailed it.';
    await showReasonDialog(
      context,
      title: reject ? 'Reject this request?' : 'Cancel this subscription?',
      body: reject
          ? 'The subscription will not start. The requester is emailed your '
                'reason.'
          : 'It ends now. The requester is emailed your reason.',
      confirmLabel: reject ? 'Yes, reject it' : 'Yes, cancel it',
      busyLabel: reject ? 'Rejecting…' : 'Cancelling…',
      cancelLabel: 'Go back',
      danger: true,
      reasonLabel: 'Reason',
      reasonHint: '3 to 1000 characters.',
      emptyReason: shortReason,
      shortReason: shortReason,
      longReason: 'Use 1000 characters or fewer.',
      tickLabel: reject
          ? 'A payment was received, so a refund is due'
          : 'A refund is due',
      tickHint: reject
          ? 'Under the Refund Policy, a payment for a service we do not '
                'activate is refunded. No money moves here.'
          : 'Tick this when a pro-rata refund of the unused period is due '
                'under the Refund Policy, for example when we withdraw it for '
                'a reason other than a breach of the Terms. No money moves '
                'here.',
      noteLabel: 'Refund note',
      onConfirm: (input) async {
        try {
          final call = reject ? _repo!.reject : _repo!.cancel;
          final detail = await call(
            s.id,
            reason: input.reason,
            refundDue: input.ticked,
            refundNote: input.note,
          );
          if (mounted) {
            _replaced(
              detail,
              done(
                reject
                    ? 'The request was rejected. The requester has been '
                          'emailed.'
                    : 'The subscription was cancelled. The requester has '
                          'been emailed.',
              ),
            );
          }
          return null;
        } on ApiFailure catch (f) {
          if (f.status == 409) {
            if (mounted) _load(outcome: warned(_conflictText(f)));
            return null;
          }
          final reason = f.fields['reason'];
          if (reason != null) {
            return DialogProblem(fieldText('Reason', reason), field: 'reason');
          }
          final note = f.fields['refund_note'];
          return DialogProblem(
            note != null ? fieldText('Refund note', note) : actionText(f),
          );
        }
      },
    );
  }

  /// The newest payment that can still be refunded: paid first, else one
  /// under review.
  AdminPaymentView? _refundTarget(List<AdminPaymentView> payments) {
    for (final p in payments) {
      if ((p.status == 'SUCCEEDED' || p.status == 'PARTIALLY_REFUNDED') &&
          p.refundableMinor > BigInt.zero) {
        return p;
      }
    }
    for (final p in payments) {
      if (p.status == 'REVIEW' && p.refundableMinor > BigInt.zero) return p;
    }
    return null;
  }

  Future<void> _refund(AdminPaymentView payment) async {
    final id = _detail!.subscription.id;
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RefundDialog(
        payment: payment,
        onConfirm: (amount, reason, key) async {
          try {
            final result = await _repo!.refund(
              id,
              amount: amount,
              reason: reason,
              key: key,
            );
            final money = moneyText(
              result.refund.amount,
              result.refund.currencyCode.isEmpty
                  ? payment.refundCurrency
                  : result.refund.currencyCode,
            );
            final message = result.refund.status == 'PENDING'
                ? 'A refund of $money was sent to the payment provider. It '
                      'confirms it by itself.'
                : result.subscription.status == 'CANCELLED'
                ? '$money was refunded in full. The subscription is cancelled '
                      'and the subscriber has been emailed.'
                : '$money was refunded.';
            if (mounted) _load(outcome: done(message));
            return null;
          } on ApiFailure catch (f) {
            if (f.code == 'REFUND_EXCEEDS_PAYMENT' ||
                f.code == 'NO_GATEWAY_PAYMENT') {
              if (mounted) _load(outcome: warned(refundMessages[f.code]!));
              return null;
            }
            final amountField = f.fields['amount'];
            if (amountField != null) {
              return DialogProblem(
                fieldText('Amount', amountField),
                field: 'amount',
              );
            }
            final reasonField = f.fields['reason'];
            if (reasonField != null) {
              return DialogProblem(
                fieldText('Reason', reasonField),
                field: 'reason',
              );
            }
            return DialogProblem(refundMessages[f.code] ?? f.message);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.subscriptionRead)) {
      return const AdminPageFrame(
        title: 'Subscription',
        children: [
          RoleNoAccess(
            what: 'the subscriptions',
            roles: AdminRoles.subscriptionRead,
          ),
        ],
      );
    }
    final detail = _detail;
    return AdminPageFrame(
      title: 'Subscription',
      onRefresh: detail == null ? null : () => _load(),
      children: [
        if (_notFound)
          EmptyBlock(
            'We could not find that subscription',
            actionLabel: 'Back to subscriptions',
            onAction: () => Navigator.of(context).maybePop(),
          )
        else if (_error != null)
          LoadError(_error!, onRetry: () => _load())
        else if (detail == null)
          const LoadingBlock('Loading the subscription')
        else
          ..._content(context, detail),
      ],
    );
  }

  List<Widget> _content(BuildContext context, SubscriptionDetail detail) {
    final s = detail.subscription;
    final text = Theme.of(context).textTheme;
    final manage = adminMay(context, AdminRoles.subscriptionManage);
    final (label, tone) = s.shownStatus();
    final outcome = _outcome;
    final pending = s.status == 'PENDING_PAYMENT';
    final active = s.status == 'ACTIVE';
    return [
      Wrap(
        spacing: Space.x1,
        runSpacing: Space.x1,
        children: [
          ToneBadge(label, tone: tone),
          if (s.marketCode.isNotEmpty)
            ToneBadge(s.marketCode, tone: Tone.accent),
          if (s.refundDue) const ToneBadge('Refund due', tone: Tone.danger),
          if (s.renewalOf != null) const ToneBadge('Renewal', tone: Tone.info),
        ],
      ),
      const SizedBox(height: Space.x2),
      Semantics(
        header: true,
        child: Text('Invoice ${s.invoiceNumber}', style: text.headlineSmall),
      ),
      const SizedBox(height: Space.x1),
      MetaText('${s.planName} for ${s.subscriber.name} · ${s.amountText}'),
      const SizedBox(height: Space.x4),
      if (outcome != null) ...[
        Notice(
          outcome.message,
          key: const Key('subscription-outcome'),
          tone: outcome.tone,
          detail: outcome.detail,
        ),
        const SizedBox(height: Space.x4),
      ],
      if (manage && pending)
        _RecordPaymentCard(
          key: ValueKey('record-${s.id}-${s.updatedAt}'),
          subscription: s,
          repo: _repo!,
          onRecorded: (d) => _replaced(
            d,
            done(
              'The payment was recorded and the subscription is active. The '
              'requester has been emailed.',
            ),
          ),
          onConflict: (f) => _load(outcome: warned(_conflictText(f))),
        ),
      _details(context, s),
      if (s.payment != null) _paymentRecorded(s),
      _onlinePayments(context, s),
      _usage(context, detail.usage),
      _history(detail.events),
      if (manage && (active || s.status == 'EXPIRED'))
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              OutlinedButton(
                key: const Key('renewal-invoice'),
                onPressed: () =>
                    openAdminNewInvoice(context, subscriptionId: s.id),
                child: const Text('Create renewal invoice'),
              ),
              OutlinedButton(
                key: const Key('subscriber-invoices'),
                onPressed: () => openAdminInvoices(
                  context,
                  query: s.subscriber.name,
                  tab: 'all',
                ),
                child: const Text('Invoices of this subscriber'),
              ),
            ],
          ),
        ),
      if (manage && (pending || active))
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            if (pending)
              DangerButton(
                key: const Key('reject'),
                label: 'Reject the request',
                onPressed: () => _end(reject: true),
              ),
            if (pending)
              OutlinedButton(
                key: const Key('cancel'),
                onPressed: () => _end(reject: false),
                child: const Text('Cancel the subscription'),
              )
            else
              DangerButton(
                key: const Key('cancel'),
                label: 'Cancel the subscription',
                onPressed: () => _end(reject: false),
              ),
          ],
        ),
    ];
  }

  Widget _details(BuildContext context, Subscription s) {
    final mayOpenUsers = adminMay(context, AdminRoles.userRead);
    final kind = kindText(s.subscriber.kind);
    final requesterId = s.requestedBy.id;
    final by = cancelledByText[s.cancelledBy];
    final cancelled =
        '${formatWhen(s.cancelledAt)}${by == null ? '' : ' by $by'}';
    return AdminSection(
      key: const Key('subscription-details'),
      title: 'Details',
      children: [
        LabelValue(
          'Subscriber',
          '${s.subscriber.name} $kind',
          child: !s.subscriber.isOrganisation && mayOpenUsers
              ? Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.x1,
                  children: [
                    _link(
                      s.subscriber.name,
                      () => openAdminUser(context, s.subscriber.id),
                      const Key('open-subscriber'),
                    ),
                    Text(kind),
                  ],
                )
              : null,
        ),
        LabelValue(
          'Requested by',
          s.requestedBy.name,
          child: requesterId != null && mayOpenUsers
              ? _link(
                  s.requestedBy.name,
                  () => openAdminUser(context, requesterId),
                  const Key('open-requester'),
                )
              : null,
        ),
        LabelValue(
          'Package',
          s.planName,
          child: s.planId.isEmpty
              ? null
              : _link(
                  s.planName,
                  () => openAdminPlan(context, s.planId),
                  const Key('open-plan'),
                ),
        ),
        LabelValue(
          'Period',
          periodLengths[s.period] == null
              ? s.periodLabel
              : '${s.periodLabel} (${periodLengths[s.period]})',
        ),
        if (s.category.isNotEmpty)
          LabelValue('Category', planCategoryLabel(s.category)),
        if (s.quantityText != null) LabelValue('Quantity', s.quantityText!),
        LabelValue(
          'Amount',
          s.founding ? '${s.amountText} (founding price)' : s.amountText,
        ),
        LabelValue('Invoice reference', s.invoiceNumber),
        LabelValue(
          'Country and currency',
          '${s.marketCode} · ${s.currencyCode}',
        ),
        LabelValue('Requested', formatWhen(s.createdAt)),
        if (s.activatedAt != null)
          LabelValue('Activated', formatWhen(s.activatedAt)),
        if (s.startsAt != null) LabelValue('Starts', formatDay(s.startsAt)),
        if (s.endsAt != null) LabelValue('Ends', formatDay(s.endsAt)),
        if (s.renewalOpensAt != null)
          LabelValue('Renewal opens', formatDay(s.renewalOpensAt)),
        if (s.expiredAt != null) LabelValue('Ended', formatWhen(s.expiredAt)),
        if (s.renewalOf != null)
          LabelValue(
            'Renews',
            'The previous subscription',
            child: _link(
              'The previous subscription',
              () => openAdminSubscription(context, s.renewalOf!),
              const Key('open-previous'),
            ),
          ),
        if (s.rejectedAt != null)
          LabelValue(
            'Rejected',
            [formatWhen(s.rejectedAt), ?s.rejectionReason].join('\n'),
          ),
        if (s.cancelledAt != null)
          LabelValue('Cancelled', [cancelled, ?s.cancelReason].join('\n')),
        if (s.refundDue || s.refundNote != null)
          LabelValue(
            'Refund',
            [
              s.refundDue
                  ? 'A refund is due. No money moves here: pay it outside the '
                        'platform.'
                  : 'No refund is due.',
              ?s.refundNote,
            ].join('\n'),
          ),
      ],
    );
  }

  Widget _paymentRecorded(Subscription s) {
    final p = s.payment!;
    return AdminSection(
      key: const Key('payment-recorded'),
      title: 'Payment recorded',
      children: [
        LabelValue('Reference', p.reference),
        LabelValue('Amount', moneyText(p.amount, s.currencyCode)),
        LabelValue('Received on', formatDay(p.receivedOn)),
        if (p.note != null) LabelValue('Note', p.note!),
        LabelValue(
          'Recorded by',
          p.byGateway
              ? "${p.recordedByName}\nConfirmed by the payment provider's "
                    'signed notice.'
              : p.recordedByName,
        ),
      ],
    );
  }

  Widget _onlinePayments(BuildContext context, Subscription s) {
    final payments = _payments;
    final error = _paymentsError;
    if (error != null) {
      return AdminSection(
        key: const Key('online-payments'),
        title: 'Online payments',
        children: [LoadError(error, onRetry: _loadPayments)],
      );
    }
    if (payments == null) {
      final expected = s.payment?.byGateway == true || s.onlinePaymentAvailable;
      return expected
          ? const LoadingBlock('Loading the online payments')
          : const SizedBox.shrink();
    }
    if (payments.isEmpty) return const SizedBox.shrink();
    final mayRefund = adminMay(context, AdminRoles.paymentRefund);
    final target = mayRefund ? _refundTarget(payments) : null;
    return AdminSection(
      key: const Key('online-payments'),
      title: 'Online payments',
      children: [
        const MetaText(
          "Every checkout of this invoice, newest first. Only the provider's "
          'signed confirmation activates a subscription.',
        ),
        const SizedBox(height: Space.x3),
        for (final p in payments) PaymentCard(payment: p),
        if (mayRefund)
          target != null
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    key: const Key('refund'),
                    onPressed: () => _refund(target),
                    child: const Text('Refund'),
                  ),
                )
              : const Text(
                  'Nothing is left to refund online. A bank transfer is '
                  'refunded outside the platform: cancel with a refund due.',
                ),
      ],
    );
  }

  Widget _usage(BuildContext context, SubscriptionUsage u) {
    final text = Theme.of(context).textTheme;
    return AdminSection(
      key: const Key('usage'),
      title: 'Usage',
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: Space.x2,
          children: [
            Text('${u.activeListings}', style: text.headlineMedium),
            Text(
              u.maxActiveListings == null
                  ? 'active listings (no limit)'
                  : 'of ${u.maxActiveListings} active listings',
            ),
          ],
        ),
        if (!u.limitEnforced) ...[
          const SizedBox(height: Space.x2),
          const MetaText('The limit is shown only. It is not enforced yet.'),
        ] else if (u.packageCode != null) ...[
          const SizedBox(height: Space.x2),
          MetaText(
            'The limit is enforced by the listing package ${u.packageCode}.',
          ),
        ],
      ],
    );
  }

  Widget _history(List<SubscriptionEvent> events) => AdminSection(
    key: const Key('history'),
    title: 'History',
    children: [
      if (events.isEmpty) const MetaText('Nothing recorded yet.'),
      for (final e in events)
        Padding(
          key: Key('event-${e.id}'),
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              MetaText(
                [
                  e.actorName,
                  formatWhen(e.at),
                ].where((t) => t.isNotEmpty).join(' · '),
              ),
              if (e.note.isNotEmpty) Text(e.note),
            ],
          ),
        ),
    ],
  );
}

String _conflictText(ApiFailure f) =>
    actionMessage[f.code] ?? actionMessage['SUBSCRIPTION_STATE_CONFLICT']!;

/// The "Record payment and activate" card.
class _RecordPaymentCard extends StatefulWidget {
  const _RecordPaymentCard({
    super.key,
    required this.subscription,
    required this.repo,
    required this.onRecorded,
    required this.onConflict,
  });

  final Subscription subscription;
  final SubscriptionsAdmin repo;
  final ValueChanged<SubscriptionDetail> onRecorded;
  final ValueChanged<ApiFailure> onConflict;

  @override
  State<_RecordPaymentCard> createState() => _RecordPaymentCardState();
}

class _RecordPaymentCardState extends State<_RecordPaymentCard> {
  final _reference = TextEditingController();
  late final _amount = TextEditingController(text: widget.subscription.amount);
  final _note = TextEditingController();
  String? _day = _today;
  Map<String, String> _errors = const {};
  ({String message, String? detail})? _alert;
  bool _busy = false;

  static String get _today {
    final now = DateTime.now();
    return isoDay(DateTime.utc(now.year, now.month, now.day));
  }

  @override
  void dispose() {
    _reference.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String get _invoice => widget.subscription.amountText;

  Map<String, String> _check() {
    final errors = <String, String>{};
    final reference = _reference.text.trim();
    if (reference.isEmpty) {
      errors['payment_reference'] =
          'Enter the bank reference or receipt number.';
    } else if (reference.runes.length > 100) {
      errors['payment_reference'] = 'Use 100 characters or fewer.';
    }
    final amount = _amount.text.trim();
    final minor = RegExp(r'^[0-9]+(\.[0-9]{1,2})?$').hasMatch(amount)
        ? toMinor(amount)
        : null;
    if (minor == null || minor <= BigInt.zero) {
      errors['amount'] = 'Enter the amount received, for example 30.00.';
    } else if (minor < (toMinor(widget.subscription.amount) ?? BigInt.zero)) {
      errors['amount'] = 'The amount must be at least $_invoice.';
    }
    final day = _day;
    if (day == null || parseDay(day) == null) {
      errors['received_on'] = 'Enter the day the payment arrived.';
    } else if (day.compareTo(_today) > 0) {
      errors['received_on'] = 'The date cannot be in the future.';
    }
    if (_note.text.trim().runes.length > 1000) {
      errors['note'] = 'Use 1000 characters or fewer.';
    }
    return errors;
  }

  Future<void> _submit() async {
    final errors = _check();
    setState(() {
      _errors = errors;
      _alert = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final detail = await widget.repo.approve(
        widget.subscription.id,
        reference: _reference.text.trim(),
        amount: _amount.text.trim(),
        receivedOn: _day!,
        note: _note.text,
      );
      if (mounted) setState(() => _busy = false);
      widget.onRecorded(detail);
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (f.status == 409 || f.code == 'SUBSCRIPTION_STATE_CONFLICT') {
        widget.onConflict(f);
        return;
      }
      if (f.code == 'PAYMENT_AMOUNT_TOO_LOW') {
        setState(
          () => _errors = {'amount': 'The amount must be at least $_invoice.'},
        );
        return;
      }
      const labels = {
        'payment_reference': 'Payment reference',
        'amount': 'Amount',
        'received_on': 'Date received',
        'note': 'Note',
      };
      final fieldErrors = {
        for (final e in f.fields.entries)
          if (labels[e.key] != null) e.key: fieldText(labels[e.key]!, e.value),
      };
      setState(() {
        if (fieldErrors.isNotEmpty) {
          _errors = fieldErrors;
        } else {
          _alert = (
            message: actionText(f),
            detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subscription;
    final now = DateTime.now();
    final alert = _alert;
    final renewal = s.renewalOf != null
        ? ' (or when the current paid period ends, for this renewal)'
        : '';
    return AdminSection(
      key: const Key('record-payment-card'),
      title: 'Record payment and activate',
      children: [
        Text(
          'Do this once the money is in our account. The subscription starts '
          'now$renewal and lasts ${periodLengths[s.period] ?? s.periodLabel}. '
          'The requester is emailed. If more than the invoice was paid, the '
          'amount received is recorded and the difference is refunded as the '
          'Refund Policy says.',
        ),
        const SizedBox(height: Space.x4),
        TextField(
          key: const Key('payment-reference'),
          controller: _reference,
          enabled: !_busy,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: 'Payment reference',
            helperText: 'The bank reference or receipt number.',
            helperMaxLines: 3,
            errorText: _errors['payment_reference'],
            errorMaxLines: 3,
            counterText: '',
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('payment-amount'),
          controller: _amount,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Amount received (${s.currencyCode})',
            helperText: 'The invoice is for $_invoice',
            helperMaxLines: 3,
            errorText: _errors['amount'],
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        DayField(
          key: const Key('payment-date'),
          label: 'Date received',
          value: _day,
          enabled: !_busy,
          last: DateTime(now.year, now.month, now.day),
          error: _errors['received_on'],
          onChanged: (v) => setState(() => _day = v),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('payment-note'),
          controller: _note,
          enabled: !_busy,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: 'Note',
            errorText: _errors['note'],
            errorMaxLines: 3,
          ),
        ),
        if (alert != null) ...[
          const SizedBox(height: Space.x3),
          Notice(alert.message, tone: Tone.danger, detail: alert.detail),
        ],
        const SizedBox(height: Space.x4),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('record-payment'),
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Recording…' : 'Record payment and activate'),
          ),
        ),
      ],
    );
  }
}

/// One online payment of a subscription, with its refunds.
class PaymentCard extends StatelessWidget {
  const PaymentCard({super.key, required this.payment});

  final AdminPaymentView payment;

  @override
  Widget build(BuildContext context) {
    final p = payment;
    final c = context.colors;
    final (label, tone) = p.shownStatus;
    final paidCurrency = p.paidCurrencyCode ?? p.currencyCode;
    final paidDiffers =
        p.paidAmount != null &&
        (toMinor(p.paidAmount!) != toMinor(p.amount) ||
            paidCurrency != p.currencyCode);
    final opener = p.openedBy?.name ?? '';
    return Container(
      key: Key('payment-${p.id}'),
      margin: const EdgeInsets.only(bottom: Space.x3),
      padding: const EdgeInsets.all(Space.x3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ToneBadge(label, tone: tone),
          const SizedBox(height: Space.x2),
          Text(
            moneyText(p.amount, p.currencyCode),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (paidDiffers)
            MetaText('Paid ${moneyText(p.paidAmount!, paidCurrency)}'),
          if (p.hasRefunded)
            MetaText(
              'Refunded ${moneyText(p.refundedAmount, p.refundCurrency)}',
            ),
          MetaText(providerLabel(p.provider)),
          MetaText(
            'Started ${formatWhen(p.createdAt)}'
            '${opener.isEmpty ? '' : ' by $opener'}',
          ),
          if (p.paymentRef != null) MetaText('Payment ref: ${p.paymentRef}'),
          if (p.providerRef != null) MetaText('Checkout ref: ${p.providerRef}'),
          if (p.succeededAt != null)
            MetaText('Paid ${formatWhen(p.succeededAt)}'),
          if (p.reviewReason != null)
            MetaText('Review: ${p.reviewReason}', color: c.warning),
          if (p.failureReason != null)
            MetaText(p.failureReason!, color: c.danger),
          for (final r in p.refunds) _refund(r, c),
        ],
      ),
    );
  }

  Widget _refund(RefundView r, AppColors c) {
    final (label, tone) = r.shownStatus;
    return Padding(
      key: Key('refund-${r.id}'),
      padding: const EdgeInsets.only(top: Space.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Refund ${moneyText(r.amount, r.currencyCode)}'),
              ToneBadge(label, tone: tone),
            ],
          ),
          MetaText(
            [
              r.requestedBy.name,
              formatWhen(r.createdAt),
            ].where((t) => t.isNotEmpty).join(' · '),
          ),
          if (r.reason.isNotEmpty) MetaText(r.reason),
          if (r.failureReason != null)
            MetaText(r.failureReason!, color: c.danger),
        ],
      ),
    );
  }
}

/// The refund dialog. It keeps one `Idempotency-Key` while the amount and
/// reason stay as they are, so a retry is not refunded twice; opening the
/// dialog or editing either makes a new key.
class RefundDialog extends StatefulWidget {
  const RefundDialog({
    super.key,
    required this.payment,
    required this.onConfirm,
  });

  final AdminPaymentView payment;

  /// Sends the refund (normalised amount, trimmed reason, key). Null closes
  /// the dialog; a problem keeps it open.
  final Future<DialogProblem?> Function(
    String amount,
    String reason,
    String key,
  )
  onConfirm;

  @override
  State<RefundDialog> createState() => _RefundDialogState();
}

class _RefundDialogState extends State<RefundDialog> {
  late final BigInt _max = widget.payment.refundableMinor;
  late final _amount = TextEditingController(text: fromMinor(_max));
  final _reason = TextEditingController();
  String _key = newIdempotencyKey();
  late String _seenAmount = _amount.text;
  String _seenReason = '';
  Map<String, String> _errors = const {};
  String? _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _amount.addListener(_edited);
    _reason.addListener(_edited);
  }

  void _edited() {
    if (_amount.text == _seenAmount && _reason.text == _seenReason) return;
    _seenAmount = _amount.text;
    _seenReason = _reason.text;
    setState(() => _key = newIdempotencyKey());
  }

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  String get _currency => widget.payment.refundCurrency;
  String get _maxText => moneyText(fromMinor(_max), _currency);
  bool get _review => widget.payment.status == 'REVIEW';

  String get _clean => _amount.text.replaceAll(RegExp(r'\s'), '');

  BigInt? get _entered =>
      RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(_clean) ? toMinor(_clean) : null;

  Map<String, String> _check() {
    final errors = <String, String>{};
    final minor = _entered;
    if (_clean.isEmpty) {
      errors['amount'] = 'Enter the amount to refund.';
    } else if (_clean.contains(',')) {
      errors['amount'] =
          'Enter the amount without commas, with a full stop for the '
          'decimals, for example 30.00.';
    } else if (minor == null) {
      errors['amount'] =
          'Enter an amount with at most two decimals, for example 30.00.';
    } else if (minor <= BigInt.zero) {
      errors['amount'] = 'Enter an amount above zero.';
    } else if (minor > _max) {
      errors['amount'] = 'The most that can be refunded is $_maxText.';
    }
    final reason = _reason.text.trim();
    if (reason.runes.length < 3) {
      errors['reason'] = 'Write a reason of at least 3 characters.';
    } else if (reason.runes.length > 1000) {
      errors['reason'] = 'Use 1000 characters or fewer.';
    }
    return errors;
  }

  Future<void> _confirm() async {
    final errors = _check();
    setState(() {
      _errors = errors;
      _problem = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _busy = true);
    final problem = await widget.onConfirm(
      fromMinor(_entered!),
      _reason.text.trim(),
      _key,
    );
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      if (problem.field != null) {
        _errors = {problem.field!: problem.message};
      } else {
        _problem = problem.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final full = _entered == _max;
    final after = _review
        ? 'This payment is under review, so the subscription is not changed.'
        : full
        ? 'A full refund cancels the subscription now: access ends at once and '
              'the subscriber is emailed.'
        : 'After a partial refund the subscription stays active until it '
              'ends. To end it early as well, cancel it.';
    return AlertDialog(
      scrollable: true,
      title: Text(
        _review ? 'Refund the payment under review?' : 'Refund this payment?',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The money goes back through the payment provider. At most '
            '$_maxText can be refunded. $after',
          ),
          const SizedBox(height: Space.x4),
          TextField(
            key: const Key('refund-amount'),
            controller: _amount,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount ($_currency)',
              helperText: 'Two decimals at most, for example 30.00.',
              helperMaxLines: 3,
              errorText: _errors['amount'],
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: Space.x3),
          TextField(
            key: const Key('refund-reason'),
            controller: _reason,
            enabled: !_busy,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: 'Reason',
              helperText: '3 to 1000 characters. Kept in the audit log.',
              helperMaxLines: 3,
              errorText: _errors['reason'],
              errorMaxLines: 3,
            ),
          ),
          if (_busy) ...[
            const SizedBox(height: Space.x3),
            const Notice('Asking the payment provider…', tone: Tone.info),
          ],
          if (_problem != null) ...[
            const SizedBox(height: Space.x3),
            Notice(_problem!, tone: Tone.danger),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const Key('refund-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Go back'),
        ),
        FilledButton(
          key: const Key('refund-confirm'),
          onPressed: _busy ? null : _confirm,
          child: Text(
            _busy
                ? 'Refunding…'
                : full
                ? 'Yes, refund $_maxText in full'
                : 'Yes, refund it',
          ),
        ),
      ],
    );
  }
}
