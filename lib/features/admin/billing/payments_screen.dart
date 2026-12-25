import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_links.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'subscriptions_data.dart';

/// Who may download the payments spreadsheet.
const _paymentExportRoles = [
  PlatformRole.superAdmin,
  PlatformRole.financeAdmin,
];

const _intro =
    "Every online checkout of a subscription invoice. Only the provider's "
    'signed confirmation activates a subscription. Payments that need review '
    'received money that did not match the invoice: they were not activated.';

const _statusChoices = <ChipChoice<String?>>[
  (value: null, label: 'All'),
  (value: 'REVIEW', label: 'Needs review'),
  (value: 'OPEN', label: 'Open'),
  (value: 'SUCCEEDED', label: 'Paid'),
  (value: 'FAILED', label: 'Failed'),
  (value: 'EXPIRED', label: 'Expired'),
  (value: 'PARTIALLY_REFUNDED', label: 'Partly refunded'),
  (value: 'REFUNDED', label: 'Refunded'),
];

/// Every online checkout of a subscription invoice. Refunds are made on the
/// subscription.
class AdminPaymentsScreen extends StatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  State<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends State<AdminPaymentsScreen> {
  String? _status;
  String? _provider;
  String? _draftProvider;
  String _q = '';
  final _search = TextEditingController();
  int _formVersion = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _filtered => _provider != null || _q.isNotEmpty;

  void _apply() => setState(() {
    _provider = _draftProvider;
    _q = _search.text.trim();
  });

  void _clear() => setState(() {
    _provider = _draftProvider = null;
    _q = '';
    _search.clear();
    _formVersion++;
  });

  Widget _row(BuildContext context, AdminPaymentView p) {
    final c = context.colors;
    final (label, tone) = p.shownStatus;
    void open() => openAdminSubscription(context, p.subscriptionId);
    final money = [
      moneyText(p.amount, p.currencyCode),
      if (p.paidAmount != null)
        'paid ${moneyText(p.paidAmount!, p.paidCurrencyCode ?? p.currencyCode)}',
      if (p.hasRefunded)
        'refunded ${moneyText(p.refundedAmount, p.refundCurrency)}',
      providerLabel(p.provider),
    ].join(' · ');
    final ref = p.paymentRef ?? p.providerRef;
    return AdminRow(
      key: Key('payment-row-${p.id}'),
      title: p.invoiceNumber,
      mono: true,
      onTap: open,
      badges: [
        ToneBadge(label, tone: tone),
        if (p.marketCode.isNotEmpty) ToneBadge(p.marketCode, tone: Tone.accent),
      ],
      lines: [
        Text('${p.subscriber.name} ${kindText(p.subscriber.kind)}'),
        MetaText(money),
        if (p.reviewReason != null)
          MetaText('Review: ${p.reviewReason}', color: c.warning),
        MetaText(
          'Started ${formatWhen(p.createdAt)}${ref == null ? '' : ' · $ref'}',
        ),
      ],
      trailing: p.status == 'REVIEW'
          ? FilledButton(
              key: Key('open-payment-${p.id}'),
              onPressed: open,
              child: const Text('Open'),
            )
          : OutlinedButton(
              key: Key('open-payment-${p.id}'),
              onPressed: open,
              child: const Text('Open'),
            ),
    );
  }

  Widget _empty() {
    if (_filtered) return const EmptyBlock('No payments match those filters');
    if (_status == 'REVIEW') return const EmptyBlock('Nothing needs review');
    return EmptyBlock(
      'No online payments here',
      body: _status == null
          ? 'Online payments appear here once online payment is on and a '
                'subscriber pays an invoice online.'
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.subscriptionRead)) {
      return const AdminPageFrame(
        title: 'Online payments',
        children: [
          RoleNoAccess(
            what: 'the online payments',
            roles: AdminRoles.subscriptionRead,
          ),
        ],
      );
    }
    final repo = SubscriptionsAdmin(adminApi(context));
    return AdminPageFrame(
      title: 'Online payments',
      children: [
        const AdminIntro('Online payments', _intro),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            key: const Key('open-subscriptions'),
            onPressed: () => openAdminSubscriptions(context),
            child: const Text('Subscriptions'),
          ),
        ),
        const SizedBox(height: Space.x4),
        if (adminMay(context, _paymentExportRoles))
          AdminSection(
            key: const Key('payments-csv-card'),
            title: 'Download as a spreadsheet',
            children: [
              const Text(
                'Online payments started in a range of days, newest first, '
                'as a spreadsheet (CSV). Download it on the website, where '
                'you are signed in as an administrator.',
              ),
              const SizedBox(height: Space.x3),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('payments-csv'),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open the website'),
                  onPressed: () => AppScope.of(context).openLink(
                    Uri.parse('${AppConfig.webBaseUrl}/admin/payments'),
                  ),
                ),
              ),
            ],
          ),
        ChipBar<String?>(
          label: 'Payment status',
          choices: _statusChoices,
          selected: _status,
          keyPrefix: 'payment-status',
          onSelected: (v) => setState(() => _status = v),
        ),
        KeyedSubtree(
          key: ValueKey('payment-filters-$_formVersion'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('payment-search'),
                controller: _search,
                maxLength: 100,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _apply(),
                decoration: const InputDecoration(
                  labelText: 'Invoice, subscriber or reference',
                  hintText: 'RPS-2026-000123',
                  counterText: '',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: Space.x3),
              SearchableSelectField<String>(
                key: const Key('payment-provider'),
                label: 'Provider',
                anyLabel: 'Any provider',
                value: _draftProvider,
                options: const [SelectOption('fake', 'Test gateway (fake)')],
                onChanged: (v) => _draftProvider = v,
              ),
              const SizedBox(height: Space.x3),
              Wrap(
                spacing: Space.x2,
                runSpacing: Space.x2,
                children: [
                  FilledButton(
                    key: const Key('payment-filter'),
                    onPressed: _apply,
                    child: const Text('Filter'),
                  ),
                  if (_filtered)
                    TextButton(
                      key: const Key('payment-clear'),
                      onPressed: _clear,
                      child: const Text('Clear filters'),
                    ),
                ],
              ),
              const SizedBox(height: Space.x4),
            ],
          ),
        ),
        PagedList<AdminPaymentView>(
          filters: (_status, _provider, _q),
          load: (page) => repo.listPayments(
            status: _status,
            provider: _provider,
            q: _q,
            page: page,
          ),
          itemBuilder: _row,
          loadingLabel: 'Loading the payments',
          noun: ('payment', 'payments'),
          empty: _empty(),
        ),
      ],
    );
  }
}
