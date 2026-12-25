import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_links.dart';
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'invoices_data.dart';

String _today() {
  final now = DateTime.now();
  return isoDay(DateTime.utc(now.year, now.month, now.day));
}

DateTime _todayDate() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String? _reference(Object failure) =>
    failure is ApiFailure && failure.traceId != null
    ? 'Reference: ${failure.traceId}'
    : null;

bool _isZero(String amount) => toMinor(amount) == BigInt.zero;

/// The renewal invoices: by status, payer or number, and country.
class AdminInvoicesScreen extends StatefulWidget {
  const AdminInvoicesScreen({
    super.key,
    this.initialQuery = '',
    this.initialTab = 'open',
  });

  final String initialQuery;
  final String initialTab;

  @override
  State<AdminInvoicesScreen> createState() => _AdminInvoicesScreenState();
}

class _AdminInvoicesScreenState extends State<AdminInvoicesScreen> {
  final _list = GlobalKey<PagedListState<Invoice>>();
  late String _tab = invoiceTabs.any((t) => t.value == widget.initialTab)
      ? widget.initialTab
      : 'open';
  late String _query = widget.initialQuery.trim();
  String? _market;
  int _resets = 0;
  List<Country> _countries = const [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.subscriptionRead)) {
      adminCountries(adminApi(context)).then((list) {
        if (mounted) setState(() => _countries = list);
      });
    }
  }

  InvoiceTab get _current => invoiceTabs.firstWhere((t) => t.value == _tab);

  bool get _filtered => _query.isNotEmpty || _market != null;

  Future<void> _open(Invoice invoice) async {
    await openAdminInvoice(context, invoice.id);
    if (mounted) await _list.currentState?.reload();
  }

  Future<void> _new() async {
    await openAdminNewInvoice(context);
    if (mounted) await _list.currentState?.reload();
  }

  void _clear() => setState(() {
    _query = '';
    _market = null;
    _resets++;
  });

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.subscriptionRead)) {
      return const AdminPageFrame(
        title: 'Invoices',
        children: [
          RoleNoAccess(
            what: 'the invoices',
            roles: AdminRoles.subscriptionRead,
          ),
        ],
      );
    }
    final repo = InvoicesAdmin(adminApi(context));
    final tab = _current;
    return AdminPageFrame(
      title: 'Invoices',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Invoices',
          'Renewal invoices issued by the finance team. Issuing numbers the '
              'invoice, emails the payer and creates the renewal it pays; the '
              'renewal starts when the invoice is paid in full.',
        ),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            OutlinedButton(
              key: const Key('invoices-subscriptions'),
              onPressed: () => openAdminSubscriptions(context),
              child: const Text('Subscriptions'),
            ),
            if (adminMay(context, AdminRoles.subscriptionManage))
              FilledButton(
                key: const Key('invoices-new'),
                onPressed: _new,
                child: const Text('+ New renewal invoice'),
              ),
          ],
        ),
        const SizedBox(height: Space.x4),
        ChipBar<String>(
          label: 'Invoice status',
          keyPrefix: 'invoice-tab',
          choices: [
            for (final t in invoiceTabs) (value: t.value, label: t.label),
          ],
          selected: _tab,
          onSelected: (v) => setState(() => _tab = v),
        ),
        KeyedSubtree(
          key: ValueKey('invoice-filters-$_resets'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SearchBox(
                label: 'Invoice number or payer',
                hint: 'INV-ZW-2026-000001',
                initial: _query,
                fieldKey: const Key('invoice-search'),
                buttonLabel: 'Filter',
                onSearch: (q) => setState(() => _query = q),
              ),
              SearchableSelectField<String>(
                key: const Key('invoice-country'),
                label: 'Country',
                anyLabel: 'Every country',
                value: _market,
                options: countryOptions(_countries),
                onChanged: (v) => setState(() => _market = v),
              ),
            ],
          ),
        ),
        if (_filtered)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('invoice-clear'),
              onPressed: _clear,
              child: const Text('Clear filters'),
            ),
          ),
        const SizedBox(height: Space.x3),
        PagedList<Invoice>(
          key: _list,
          filters: (_tab, _query, _market),
          load: (page) => repo.list(
            page: page,
            status: tab.status,
            market: _market,
            query: _query,
          ),
          loadingLabel: 'Loading the invoices',
          noun: ('invoice', 'invoices'),
          empty: EmptyBlock(
            _filtered
                ? 'No invoices match those filters'
                : _tab == 'open'
                ? 'No unpaid invoices'
                : 'No invoices here',
          ),
          itemBuilder: (context, invoice) =>
              _InvoiceRow(invoice: invoice, onOpen: () => _open(invoice)),
        ),
      ],
    );
  }
}

class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({required this.invoice, required this.onOpen});

  final Invoice invoice;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final strong = i.status == 'OVERDUE' || i.status == 'DRAFT';
    final owing = toMinor(i.balance) != toMinor(i.total);
    const open = Text('Open');
    return AdminRow(
      key: Key('invoice-${i.id}'),
      title: i.number ?? 'Draft',
      mono: i.number != null,
      onTap: onOpen,
      badges: [
        ToneBadge(i.statusLabel, tone: invoiceTone(i.status)),
        if (i.marketCode.isNotEmpty) ToneBadge(i.marketCode, tone: Tone.accent),
      ],
      lines: [
        Text(i.payer.name),
        MetaText(
          '${i.planName} · total ${i.money(i.total)}'
          '${owing ? ' · ${i.money(i.balance)} due' : ''}'
          ' · due ${formatDay(i.dueOn)}',
        ),
      ],
      trailing: strong
          ? FilledButton(
              key: Key('invoice-open-${i.id}'),
              onPressed: onOpen,
              child: open,
            )
          : OutlinedButton(
              key: Key('invoice-open-${i.id}'),
              onPressed: onOpen,
              child: open,
            ),
    );
  }
}

/// One renewal invoice: the document, what can be done with it now, and
/// its history.
class AdminInvoiceScreen extends StatefulWidget {
  const AdminInvoiceScreen({super.key, required this.id});

  final String id;

  @override
  State<AdminInvoiceScreen> createState() => _AdminInvoiceScreenState();
}

class _AdminInvoiceScreenState extends State<AdminInvoiceScreen> {
  AdminInvoice? _invoice;
  Object? _error;
  Outcome? _outcome;
  String? _busy;
  bool _started = false;

  InvoicesAdmin get _repo => InvoicesAdmin(adminApi(context));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.subscriptionRead)) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final invoice = await _repo.get(widget.id);
      if (mounted) setState(() => _invoice = invoice);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _show(AdminInvoice invoice, String? message) => setState(() {
    _invoice = invoice;
    _outcome = message == null ? null : done(message);
  });

  Future<void> _run(String action, Future<void> Function() work) async {
    setState(() {
      _busy = action;
      _outcome = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(
          () => _outcome = failed(invoiceErrorText(e), detail: _reference(e)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _issue(AdminInvoice i) => showReasonDialog(
    context,
    title: 'Issue this invoice?',
    body:
        'The invoice gets its number, can no longer be edited, and is '
        'emailed to ${i.payer.name} for ${i.money(i.total)}. The renewal it '
        'pays is created now and starts once the invoice is paid.',
    confirmLabel: 'Issue and email',
    busyLabel: 'Issuing…',
    onConfirm: (_) async {
      await _run('issue', () async {
        _show(await _repo.issue(i.id), 'Issued and emailed to the payer.');
      });
      return null;
    },
  );

  Future<void> _discard(AdminInvoice i) async {
    var gone = false;
    await showReasonDialog(
      context,
      title: 'Discard this draft?',
      body: 'The draft has no number, so nothing is lost from the numbering.',
      confirmLabel: 'Discard',
      busyLabel: 'Discarding…',
      danger: true,
      onConfirm: (_) async {
        await _run('discard', () async {
          await _repo.discard(i.id);
          gone = true;
        });
        return null;
      },
    );
    if (gone && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _resend(AdminInvoice i) => _run('resend', () async {
    _show(await _repo.resend(i.id), 'Emailed to the payer again.');
  });

  Future<void> _reissue(AdminInvoice i) => _run('reissue', () async {
    final draft = await _repo.reissue(i.id);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => AdminInvoiceScreen(id: draft.id)),
    );
  });

  Future<void> _reasoned(
    AdminInvoice i, {
    required String action,
    required String path,
    required String title,
    required String body,
    required String confirm,
    required bool danger,
  }) => showReasonDialog(
    context,
    title: title,
    body: body,
    confirmLabel: confirm,
    busyLabel: 'Saving…',
    danger: danger,
    reasonLabel: 'Reason',
    reasonHint: '3 to 1000 characters.',
    emptyReason: 'Give a reason (3 to 1000 characters).',
    shortReason: 'Give a reason (3 to 1000 characters).',
    longReason: 'Give a reason (3 to 1000 characters).',
    onConfirm: (input) async {
      setState(() {
        _busy = action;
        _outcome = null;
      });
      try {
        final next = await _repo.withReason(i.id, path, input.reason);
        if (mounted) _show(next, '${invoiceActionLabels[action]}: done.');
        return null;
      } on ApiFailure catch (f) {
        final field = f.fields['reason'];
        return field != null
            ? DialogProblem(field, field: 'reason')
            : DialogProblem(invoiceErrorText(f));
      } finally {
        if (mounted) setState(() => _busy = null);
      }
    },
  );

  Future<void> _print(AdminInvoice i) => AppScope.of(context)
      .openLink(Uri.parse('${AppConfig.webBaseUrl}/admin/invoices/${i.id}'));

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.subscriptionRead)) {
      return const AdminPageFrame(
        title: 'Invoice',
        children: [
          RoleNoAccess(
            what: 'the invoices',
            roles: AdminRoles.subscriptionRead,
          ),
        ],
      );
    }
    final i = _invoice;
    return AdminPageFrame(
      title: i == null ? 'Invoice' : (i.number ?? 'Draft invoice'),
      onRefresh: _load,
      children: [
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (i == null)
          const LoadingBlock('Loading the invoice')
        else
          ..._body(context, i),
      ],
    );
  }

  List<Widget> _body(BuildContext context, AdminInvoice i) {
    final text = Theme.of(context).textTheme;
    final busy = _busy != null;
    final outcome = _outcome;
    VoidCallback? when(String action, VoidCallback run) =>
        i.may(action) && !busy ? run : null;
    return [
      Semantics(
        header: true,
        child: Text(i.number ?? 'Draft invoice', style: text.headlineSmall),
      ),
      const SizedBox(height: Space.x1),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${i.payer.name} · '),
          TextButton(
            key: const Key('invoice-renews'),
            onPressed: () =>
                openAdminSubscription(context, i.renewsSubscriptionId),
            child: const Text('renews this subscription'),
          ),
          if (i.subscriptionId != null) ...[
            const Text(' · '),
            TextButton(
              key: const Key('invoice-pays'),
              onPressed: () =>
                  openAdminSubscription(context, i.subscriptionId!),
              child: const Text('pays the renewal'),
            ),
          ],
        ],
      ),
      if (outcome != null) ...[
        const SizedBox(height: Space.x2),
        Notice(
          outcome.message,
          key: const Key('invoice-outcome'),
          tone: outcome.tone,
          detail: outcome.detail,
        ),
      ],
      const SizedBox(height: Space.x3),
      if (i.actions.any(_barActions.contains)) ...[
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            if (i.may('issue'))
              FilledButton(
                key: const Key('invoice-action-issue'),
                onPressed: when('issue', () => _issue(i)),
                child: Text(invoiceActionLabels['issue']!),
              ),
            if (i.may('resend'))
              OutlinedButton(
                key: const Key('invoice-action-resend'),
                onPressed: when('resend', () => _resend(i)),
                child: Text(
                  _busy == 'resend'
                      ? 'Sending…'
                      : invoiceActionLabels['resend']!,
                ),
              ),
            if (i.may('reissue'))
              OutlinedButton(
                key: const Key('invoice-action-reissue'),
                onPressed: when('reissue', () => _reissue(i)),
                child: Text(invoiceActionLabels['reissue']!),
              ),
            if (i.may('void'))
              DangerButton(
                key: const Key('invoice-action-void'),
                label: invoiceActionLabels['void']!,
                onPressed: when(
                  'void',
                  () => _reasoned(
                    i,
                    action: 'void',
                    path: 'void',
                    title: 'Void this invoice?',
                    body:
                        'Nothing is due on a void invoice. Its renewal is '
                        'cancelled. The number is kept.',
                    confirm: 'Void invoice',
                    danger: true,
                  ),
                ),
              ),
            if (i.may('dispute'))
              DangerButton(
                key: const Key('invoice-action-dispute'),
                label: invoiceActionLabels['dispute']!,
                onPressed: when(
                  'dispute',
                  () => _reasoned(
                    i,
                    action: 'dispute',
                    path: 'dispute',
                    title: 'Mark this invoice disputed?',
                    body:
                        'Use this for a contested charge, a chargeback or a '
                        'refund under review.',
                    confirm: 'Mark disputed',
                    danger: true,
                  ),
                ),
              ),
            if (i.may('resolve_dispute'))
              OutlinedButton(
                key: const Key('invoice-action-resolve_dispute'),
                onPressed: when(
                  'resolve_dispute',
                  () => _reasoned(
                    i,
                    action: 'resolve_dispute',
                    path: 'resolve-dispute',
                    title: 'Resolve the dispute?',
                    body: 'The invoice goes back to the status it had before.',
                    confirm: 'Resolve',
                    danger: false,
                  ),
                ),
                child: Text(invoiceActionLabels['resolve_dispute']!),
              ),
            if (i.may('discard'))
              TextButton(
                key: const Key('invoice-action-discard'),
                onPressed: when('discard', () => _discard(i)),
                child: Text(invoiceActionLabels['discard']!),
              ),
          ],
        ),
        const SizedBox(height: Space.x4),
      ],
      _InvoiceDocument(invoice: i),
      AdminSection(
        title: 'Print',
        children: [
          const Text(
            'Print it on the website, where you are signed in as an '
            'administrator.',
          ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('invoice-print'),
              onPressed: () => _print(i),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open on the website'),
            ),
          ),
        ],
      ),
      if (i.may('edit'))
        _EditDraftCard(
          key: const Key('invoice-edit-card'),
          invoice: i,
          repo: _repo,
          onSaved: _show,
        ),
      if (i.may('record_payment'))
        _PaymentCard(
          key: const Key('invoice-payment-card'),
          invoice: i,
          repo: _repo,
          onSaved: _show,
        ),
      if (i.may('credit_note'))
        _CreditNoteCard(
          key: const Key('invoice-credit-card'),
          invoice: i,
          repo: _repo,
          onSaved: _show,
        ),
      _History(invoice: i),
    ];
  }
}

const _barActions = {
  'issue',
  'resend',
  'reissue',
  'void',
  'dispute',
  'resolve_dispute',
  'discard',
};

class _AmountRow extends StatelessWidget {
  const _AmountRow(
    this.label,
    this.value, {
    super.key,
    this.strong = false,
    this.note,
  });

  final String label;
  final String value;
  final bool strong;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final style = strong
        ? Theme.of(context).textTheme.titleSmall
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x2),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: style),
                  if (note != null) MetaText(note!),
                ],
              ),
            ),
            const SizedBox(width: Space.x2),
            Flexible(
              child: Text(value, style: style, textAlign: TextAlign.end),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvoiceDocument extends StatelessWidget {
  const _InvoiceDocument({required this.invoice});

  final AdminInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final text = Theme.of(context).textTheme;
    final tax = i.tax;
    final footer = [
      '${i.planName}, ${i.period.toLowerCase()}.',
      if (i.terms.isNotEmpty) i.terms,
    ].join(' ');
    return AdminSection(
      key: const Key('invoice-document'),
      title: i.number != null
          ? 'Invoice ${i.number}'
          : 'Draft invoice (not numbered yet)',
      children: [
        const MetaText('RightProperty365'),
        const SizedBox(height: Space.x2),
        Wrap(
          spacing: Space.x1,
          runSpacing: Space.x1,
          children: [
            ToneBadge(i.statusLabel, tone: invoiceTone(i.status)),
            if (i.marketCode.isNotEmpty)
              ToneBadge(i.marketCode, tone: Tone.accent),
          ],
        ),
        const SizedBox(height: Space.x3),
        LabelValue('Billed to', i.payer.name),
        LabelValue(
          'Issued',
          i.issueOn == null ? 'Not yet' : formatDay(i.issueOn),
        ),
        LabelValue('Due', formatDay(i.dueOn)),
        LabelValue(
          'Service period',
          '${formatDay(i.serviceFrom)} to ${formatDay(i.serviceLastDay)}',
        ),
        const Divider(),
        for (final line in i.lines)
          Padding(
            key: Key('invoice-line-${line.id}'),
            padding: const EdgeInsets.symmetric(vertical: Space.x2),
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(line.description, style: text.bodyLarge),
                  MetaText(
                    'Qty ${line.quantity} · Unit ${i.money(line.unitAmount)}',
                  ),
                  Text(
                    'Amount ${i.money(line.amount)}',
                    textAlign: TextAlign.end,
                  ),
                ],
              ),
            ),
          ),
        const Divider(),
        _AmountRow('Subtotal', i.money(i.subtotal)),
        if (tax != null)
          _AmountRow(
            tax.label,
            i.money(tax.amount),
            note: tax.isSample ? 'Sample tax rate (test data)' : null,
          )
        else
          const _AmountRow('Tax', 'None for this country'),
        _AmountRow('Total', i.money(i.total), strong: true),
        if (!_isZero(i.amountPaid))
          _AmountRow('Paid', '−${i.money(i.amountPaid)}'),
        if (!_isZero(i.amountCredited))
          _AmountRow('Credited', '−${i.money(i.amountCredited)}'),
        _AmountRow('Balance due', i.money(i.balance), strong: true),
        const SizedBox(height: Space.x2),
        MetaText(footer),
        if (i.voidReason != null) ...[
          const SizedBox(height: Space.x2),
          Text('Voided: ${i.voidReason}'),
        ],
        if (i.status == 'DISPUTED' && i.disputeReason != null) ...[
          const SizedBox(height: Space.x2),
          Text('Under review: ${i.disputeReason}'),
        ],
        if (i.payments.isNotEmpty) ...[
          const SizedBox(height: Space.x4),
          Semantics(
            header: true,
            child: Text('Receipts', style: text.titleSmall),
          ),
          const SizedBox(height: Space.x2),
          for (final p in i.payments)
            _AmountRow(
              key: Key('invoice-receipt-${p.id}'),
              [
                p.receiptNumber,
                p.methodLabel,
                if (p.reference.isNotEmpty) p.reference,
                'received ${formatDay(p.receivedOn)}',
              ].join(' · '),
              i.money(p.amount),
            ),
        ],
        if (i.creditNotes.isNotEmpty) ...[
          const SizedBox(height: Space.x4),
          Semantics(
            header: true,
            child: Text('Credit notes', style: text.titleSmall),
          ),
          const SizedBox(height: Space.x2),
          for (final c in i.creditNotes)
            _AmountRow(
              key: Key('invoice-credit-${c.id}'),
              '${c.number} · ${c.reason}',
              i.money(c.amount),
            ),
        ],
      ],
    );
  }
}

typedef _Saved = void Function(AdminInvoice invoice, String? message);

/// Shared by the three forms: busy state, field errors and a card error.
mixin _FormCard<W extends StatefulWidget> on State<W> {
  bool busy = false;
  Map<String, String> fields = const {};
  String? error;

  Future<void> submit(Future<void> Function() work) async {
    setState(() {
      busy = true;
      fields = const {};
      error = null;
    });
    try {
      await work();
      if (mounted) setState(() => busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        if (e is ApiFailure && e.fields.isNotEmpty) {
          fields = e.fields;
        } else {
          error = invoiceErrorText(e);
        }
      });
    }
  }

  String? fieldIn(String key, String label) =>
      fields[key] == null ? null : fieldText(label, fields[key]!);

  List<Widget> errorAndButton(Key key, String label, String busyLabel) => [
    if (error != null) ...[
      const SizedBox(height: Space.x2),
      Notice(error!, tone: Tone.danger),
    ],
    const SizedBox(height: Space.x3),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton(
        key: key,
        onPressed: busy ? null : save,
        child: Text(busy ? busyLabel : label),
      ),
    ),
  ];

  Future<void> save();
}

class _EditDraftCard extends StatefulWidget {
  const _EditDraftCard({
    super.key,
    required this.invoice,
    required this.repo,
    required this.onSaved,
  });

  final AdminInvoice invoice;
  final InvoicesAdmin repo;
  final _Saved onSaved;

  @override
  State<_EditDraftCard> createState() => _EditDraftCardState();
}

class _EditDraftCardState extends State<_EditDraftCard>
    with _FormCard<_EditDraftCard> {
  late String _period = widget.invoice.period;
  late String _dueOn = widget.invoice.dueOn;
  late final _terms = TextEditingController(text: widget.invoice.terms);

  @override
  void dispose() {
    _terms.dispose();
    super.dispose();
  }

  @override
  Future<void> save() => submit(() async {
    final next = await widget.repo.edit(
      widget.invoice.id,
      period: _period,
      dueOn: _dueOn,
      terms: _terms.text,
    );
    widget.onSaved(next, 'Draft saved.');
  });

  @override
  Widget build(BuildContext context) => AdminSection(
    title: 'Edit the draft',
    children: [
      SearchableSelectField<String>(
        key: const Key('invoice-edit-period'),
        label: 'Period',
        value: _period,
        enabled: !busy,
        options: [
          for (final e in invoicePeriodLabels.entries)
            SelectOption(e.key, e.value),
        ],
        onChanged: (v) => setState(() => _period = v ?? _period),
      ),
      if (fields['period'] != null) _FieldError(fields['period']!),
      const SizedBox(height: Space.x3),
      DayField(
        key: const Key('invoice-edit-due'),
        label: 'Due date',
        value: _dueOn,
        first: _todayDate(),
        enabled: !busy,
        error: fields['due_on'],
        onChanged: (v) => setState(() => _dueOn = v ?? _dueOn),
      ),
      const SizedBox(height: Space.x3),
      TextField(
        key: const Key('invoice-edit-terms'),
        controller: _terms,
        enabled: !busy,
        maxLength: 2000,
        minLines: 2,
        maxLines: 6,
        decoration: InputDecoration(
          labelText: 'Terms',
          helperText: 'Shown on the invoice. At most 2000 characters.',
          helperMaxLines: 3,
          errorText: fields['terms'],
          errorMaxLines: 3,
        ),
      ),
      ...errorAndButton(
        const Key('invoice-edit-save'),
        'Save the draft',
        'Saving…',
      ),
    ],
  );
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.x1, left: Space.x3),
    child: Text(
      message,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class _PaymentCard extends StatefulWidget {
  const _PaymentCard({
    super.key,
    required this.invoice,
    required this.repo,
    required this.onSaved,
  });

  final AdminInvoice invoice;
  final InvoicesAdmin repo;
  final _Saved onSaved;

  @override
  State<_PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends State<_PaymentCard>
    with _FormCard<_PaymentCard> {
  late final _amount = TextEditingController(text: widget.invoice.balance);
  final _reference = TextEditingController();
  String _method = offlinePaymentMethods.first;
  String _receivedOn = _today();

  @override
  void didUpdateWidget(_PaymentCard old) {
    super.didUpdateWidget(old);
    if (old.invoice.balance != widget.invoice.balance) {
      _amount.text = widget.invoice.balance;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  @override
  Future<void> save() => submit(() async {
    final next = await widget.repo.recordPayment(
      widget.invoice.id,
      amount: _amount.text.trim(),
      method: _method,
      reference: _reference.text.trim(),
      receivedOn: _receivedOn,
    );
    _reference.clear();
    widget.onSaved(
      next,
      next.status == 'PAID'
          ? 'Payment recorded. The invoice is paid and the renewal is active.'
          : 'Part payment recorded.',
    );
  });

  @override
  Widget build(BuildContext context) {
    final i = widget.invoice;
    return AdminSection(
      title: 'Record a payment',
      children: [
        const Text(
          'Record money received offline. The payment that clears the '
          'balance activates the renewal.',
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('payment-amount'),
          controller: _amount,
          enabled: !busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Amount (${i.currencyCode})',
            helperText: 'Due: ${i.money(i.balance)}',
            errorText: fieldIn('amount', 'Amount'),
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('payment-method'),
          label: 'Method',
          value: _method,
          enabled: !busy,
          options: [
            for (final m in offlinePaymentMethods)
              SelectOption(m, paymentMethodLabels[m]!),
          ],
          onChanged: (v) => setState(() => _method = v ?? _method),
        ),
        if (fields['method'] != null) _FieldError(fieldIn('method', 'Method')!),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('payment-reference'),
          controller: _reference,
          enabled: !busy,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: 'Reference',
            helperText: 'The bank reference or receipt number.',
            helperMaxLines: 3,
            errorText: fieldIn('reference', 'Reference'),
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        DayField(
          key: const Key('payment-received'),
          label: 'Received on',
          value: _receivedOn,
          last: _todayDate(),
          enabled: !busy,
          error: fieldIn('received_on', 'Received on'),
          onChanged: (v) => setState(() => _receivedOn = v ?? _receivedOn),
        ),
        ...errorAndButton(
          const Key('payment-save'),
          'Record payment',
          'Recording…',
        ),
      ],
    );
  }
}

class _CreditNoteCard extends StatefulWidget {
  const _CreditNoteCard({
    super.key,
    required this.invoice,
    required this.repo,
    required this.onSaved,
  });

  final AdminInvoice invoice;
  final InvoicesAdmin repo;
  final _Saved onSaved;

  @override
  State<_CreditNoteCard> createState() => _CreditNoteCardState();
}

class _CreditNoteCardState extends State<_CreditNoteCard>
    with _FormCard<_CreditNoteCard> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Future<void> save() => submit(() async {
    final next = await widget.repo.creditNote(
      widget.invoice.id,
      amount: _amount.text.trim(),
      reason: _reason.text.trim(),
    );
    _amount.clear();
    _reason.clear();
    widget.onSaved(next, 'Credit note issued.');
  });

  @override
  Widget build(BuildContext context) {
    final i = widget.invoice;
    return AdminSection(
      title: 'Credit note',
      children: [
        const Text(
          'Lowers what is due. Crediting everything that is due on an unpaid '
          'invoice voids it.',
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('credit-amount'),
          controller: _amount,
          enabled: !busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Amount (${i.currencyCode})',
            helperText: 'At most ${i.money(i.balance)}',
            errorText: fieldIn('amount', 'Amount'),
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('credit-reason'),
          controller: _reason,
          enabled: !busy,
          maxLength: 1000,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: 'Reason',
            helperText: '3 to 1000 characters. Shown on the credit note.',
            helperMaxLines: 3,
            errorText: fieldIn('reason', 'Reason'),
            errorMaxLines: 3,
          ),
        ),
        ...errorAndButton(
          const Key('credit-save'),
          'Issue credit note',
          'Issuing…',
        ),
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.invoice});

  final AdminInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final sent = i.sendCount == 0
        ? ''
        : ' · emailed ${i.sendCount == 1 ? 'once' : '${i.sendCount} times'}';
    return AdminSection(
      key: const Key('invoice-history'),
      title: 'History',
      children: [
        Text(
          'Created by '
          '${i.createdByName.isEmpty ? 'the finance team' : i.createdByName}'
          '$sent',
        ),
        for (final (n, e) in i.events.indexed)
          Padding(
            key: Key('invoice-event-$n'),
            padding: const EdgeInsets.only(top: Space.x3),
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.label, style: Theme.of(context).textTheme.titleSmall),
                  if (e.note.isNotEmpty) Text(e.note),
                  MetaText('${e.actor}, ${formatWhen(e.at)}'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Drafts a renewal invoice for the next period of a subscription.
class AdminNewInvoiceScreen extends StatefulWidget {
  const AdminNewInvoiceScreen({super.key, this.subscriptionId});

  final String? subscriptionId;

  @override
  State<AdminNewInvoiceScreen> createState() => _AdminNewInvoiceScreenState();
}

class _AdminNewInvoiceScreenState extends State<AdminNewInvoiceScreen> {
  final _form = GlobalKey<FormState>();
  List<RenewableSubscription>? _subscriptions;
  Object? _loadError;
  late String? _subscription = widget.subscriptionId;
  String? _period;
  String? _dueOn;
  bool _busy = false;
  Map<String, String> _fields = const {};
  Outcome? _outcome;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.subscriptionManage)) _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final list = await InvoicesAdmin(adminApi(context)).renewable();
      if (mounted) setState(() => _subscriptions = list);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  Future<void> _create() async {
    setState(() {
      _fields = const {};
      _outcome = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final draft = await InvoicesAdmin(adminApi(context)).create(
        renewsSubscriptionId: _subscription!,
        period: _period,
        dueOn: _dueOn,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AdminInvoiceScreen(id: draft.id),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e is ApiFailure && e.fields.isNotEmpty) {
          _fields = e.fields;
        } else {
          _outcome = failed(invoiceErrorText(e), detail: _reference(e));
        }
      });
      if (_fields.isNotEmpty) _form.currentState!.validate();
    }
  }

  List<SelectOption<String>> _options(List<RenewableSubscription> list) {
    final preset = widget.subscriptionId;
    return [
      if (preset != null && !list.any((s) => s.id == preset))
        SelectOption(preset, 'The subscription you came from'),
      for (final s in list)
        SelectOption(
          s.id,
          '${s.label} (${s.detail})',
          group: s.status == 'ACTIVE' ? 'Active' : 'Ended',
          keywords: '${s.invoiceNumber} ${s.marketCode}',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.subscriptionManage)) {
      return const AdminPageFrame(
        title: 'New renewal invoice',
        children: [
          RoleNoAccess(
            what: 'creating invoices',
            roles: AdminRoles.subscriptionManage,
          ),
        ],
      );
    }
    final list = _subscriptions;
    final outcome = _outcome;
    return AdminPageFrame(
      title: 'New renewal invoice',
      children: [
        const AdminIntro(
          'New renewal invoice',
          'Draft an invoice for the next period of a subscription. The draft '
              "uses the plan's price and the country's tax rule, if there is "
              'one. Nothing is sent until you issue it.',
        ),
        if (outcome != null) ...[
          Notice(
            outcome.message,
            key: const Key('new-invoice-outcome'),
            tone: outcome.tone,
            detail: outcome.detail,
          ),
          const SizedBox(height: Space.x3),
        ],
        if (_loadError != null)
          LoadError(_loadError!, onRetry: _load)
        else if (list == null)
          const LoadingBlock('Loading the subscriptions')
        else
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableSelectField<String>(
                  key: const Key('new-invoice-subscription'),
                  label: 'Subscription to renew',
                  helperText: 'Active, or ended in the last 90 days.',
                  anyLabel: 'Choose a subscription',
                  value: _subscription,
                  enabled: !_busy,
                  options: _options(list),
                  onChanged: (v) => setState(() => _subscription = v),
                  validator: (v) =>
                      _fields['renews_subscription_id'] ??
                      (v == null ? 'Choose the subscription to renew.' : null),
                ),
                const SizedBox(height: Space.x3),
                SearchableSelectField<String>(
                  key: const Key('new-invoice-period'),
                  label: 'Period',
                  helperText:
                      "The same as the subscription's unless you choose.",
                  anyLabel: 'Same as now',
                  value: _period,
                  enabled: !_busy,
                  options: [
                    for (final e in invoicePeriodLabels.entries)
                      SelectOption(e.key, e.value),
                  ],
                  onChanged: (v) => setState(() => _period = v),
                  validator: (_) => _fields['period'],
                ),
                const SizedBox(height: Space.x3),
                DayField(
                  key: const Key('new-invoice-due'),
                  label: 'Due date',
                  value: _dueOn,
                  first: _todayDate(),
                  clearable: true,
                  enabled: !_busy,
                  helper: '14 days from today unless you choose.',
                  error: _fields['due_on'],
                  onChanged: (v) => setState(() => _dueOn = v),
                ),
                const SizedBox(height: Space.x4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: const Key('new-invoice-create'),
                    onPressed: _busy ? null : _create,
                    child: Text(_busy ? 'Creating…' : 'Create draft'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
