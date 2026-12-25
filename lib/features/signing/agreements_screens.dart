import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/searchable_select.dart';
import '../admin/kit/admin_format.dart' show formatDay, formatWhen;
import '../listings/manage/listing_extras.dart' show dayWire;
import '../workspace/workspace.dart';
import 'agreements.dart';
import 'pdf_pages.dart';

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.message;

BadgeTone _tone(String status) => switch (status) {
  'COMPLETED' => BadgeTone.success,
  'OUT_FOR_SIGNATURE' => BadgeTone.accent,
  _ => BadgeTone.neutral,
};

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// The documents the person sent, or is preparing, for signature.
class AgreementsScreen extends StatefulWidget {
  const AgreementsScreen({super.key});

  @override
  State<AgreementsScreen> createState() => _AgreementsScreenState();
}

class _AgreementsScreenState extends State<AgreementsScreen> {
  String _view = 'WAITING_FOR_OTHERS';
  Future<({List<Agreement> items, int total})?>? _load;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= AppScope.of(context).agreements.list(_view);
  }

  void _reload() => setState(() {
    _load = AppScope.of(context).agreements.list(_view);
  });

  Future<void> _new() async {
    final services = AppScope.of(context);
    final router = GoRouter.of(context);
    final Workspace workspace;
    try {
      workspace = await services.workspace.load();
    } on ApiFailure {
      return;
    }
    if (!mounted) return;
    final created = await showDialog<Agreement>(
      context: context,
      builder: (context) => _NewAgreementDialog(workspace: workspace),
    );
    if (created == null || !mounted) return;
    await router.push(Routes.agreement(created.id));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Agreements')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('agreement-new'),
        onPressed: _new,
        icon: const Icon(Icons.add),
        label: const Text('New agreement'),
      ),
      body: AsyncView(
        future: _load!,
        onRetry: _reload,
        builder: (context, page) {
          if (page == null) {
            return const MessageView(
              key: Key('agreements-not-allowed'),
              icon: Icons.draw_outlined,
              title: 'Not for this account',
              body:
                  'Sending documents for signature is for agents, agencies '
                  'and approved owners. Documents sent to you are under '
                  'Documents to sign.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.x4,
              Space.x4,
              Space.x4,
              96,
            ),
            children: [
              Wrap(
                spacing: Space.x2,
                runSpacing: Space.x1,
                children: [
                  for (final v in agreementViews)
                    ChoiceChip(
                      key: Key('agreements-view-${v.wire}'),
                      label: Text(v.label),
                      selected: _view == v.wire,
                      onSelected: (_) {
                        _view = v.wire;
                        _reload();
                      },
                    ),
                ],
              ),
              const SizedBox(height: Space.x3),
              if (page.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x5),
                  child: Text(
                    'Nothing here.',
                    key: const Key('agreements-empty'),
                    style: text.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final a in page.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: BrandCard(
                    key: Key('agreement-${a.id}'),
                    onTap: () async {
                      await context.push(Routes.agreement(a.id));
                      if (mounted) _reload();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(Space.x4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: Space.x2,
                            runSpacing: Space.x1,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(a.name, style: text.titleMedium),
                              AppBadge(a.statusLabel, tone: _tone(a.status)),
                            ],
                          ),
                          Text(
                            [
                              a.reference,
                              '${a.recipients.length} '
                                  '${a.recipients.length == 1 ? 'person' : 'people'}',
                              if (a.expiresAt != null &&
                                  a.status != 'COMPLETED')
                                'expires ${formatDay(dayWire(a.expiresAt!.toLocal()))}',
                            ].join(' · '),
                            style: text.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _NewAgreementDialog extends StatefulWidget {
  const _NewAgreementDialog({required this.workspace});

  final Workspace workspace;

  @override
  State<_NewAgreementDialog> createState() => _NewAgreementDialogState();
}

class _NewAgreementDialogState extends State<_NewAgreementDialog> {
  static const _self = '__self__';
  final _name = TextEditingController();
  late final _choices = [
    for (final o in widget.workspace.organisations)
      if (o.canManageListings) SelectOption(o.id, o.name),
    if (widget.workspace.directOwner) const SelectOption(_self, 'Yourself'),
  ];
  late String? _for = _choices.length == 1 ? _choices.first.value : null;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      return setState(() => _error = 'Give the agreement a name.');
    }
    if (_choices.length > 1 && _for == null) {
      return setState(() => _error = 'Choose who is sending it.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      final created = await AppScope.of(context).agreements.create(
        name: _name.text,
        organisationId: _for == _self ? null : _for,
      );
      navigator.pop(created);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = failure.fields.values.firstOrNull ?? _plain(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New agreement'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('agreement-name'),
            controller: _name,
            maxLength: 200,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Name',
              helperText: 'For example "Offer to purchase, 12 Acacia Road".',
              helperMaxLines: 2,
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          if (_choices.length > 1)
            SearchableSelectField<String>(
              key: const Key('agreement-for'),
              label: 'Sent by',
              options: _choices,
              value: _for,
              onChanged: (v) => setState(() => _for = v),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('agreement-create'),
        onPressed: _busy ? null : _create,
        child: Text(_busy ? 'Creating…' : 'Create'),
      ),
    ],
  );
}

/// One agreement: while a draft, its document, the people and the fields,
/// then "Send"; once sent, who has signed, reminders and its history.
class AgreementScreen extends StatefulWidget {
  const AgreementScreen({super.key, required this.id});

  final String id;

  @override
  State<AgreementScreen> createState() => _AgreementScreenState();
}

class _AgreementScreenState extends State<AgreementScreen> {
  Future<void>? _load;
  late Agreement _a;
  List<AgreementEvent> _events = const [];
  final _name = TextEditingController();
  final _message = TextEditingController();
  DateTime? _expires;
  String _reminders = 'NONE';
  bool _busy = false;
  ({String message, bool ok})? _note;

  AgreementsRepository get _repo => AppScope.of(context).agreements;

  Future<void> _read() async {
    final repo = _repo;
    final events = repo
        .events(widget.id)
        .onError<ApiFailure>((_, _) => const []);
    _fill(await repo.get(widget.id));
    _events = await events;
  }

  void _fill(Agreement a) {
    _a = a;
    _name.text = a.name;
    _message.text = a.message;
    _expires = a.expiresAt?.toLocal();
    _reminders = a.reminderFrequency;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    _name.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<bool> _run(Future<Agreement> Function() action, String done) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final a = await action();
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _fill(a);
        _note = (message: done, ok: true);
      });
      return true;
    } on ApiFailure catch (failure) {
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _note = (
          message:
              failure.fields.isNotEmpty && failure.code == 'VALIDATION_FAILED'
              ? failure.fields.values.join(' ')
              : _plain(failure),
          ok: false,
        );
      });
      return false;
    }
  }

  Future<void> _saveDetails() {
    if (_name.text.trim().isEmpty) {
      setState(
        () => _note = (message: 'Give the agreement a name.', ok: false),
      );
      return Future.value();
    }
    return _run(
      () => _repo.update(
        widget.id,
        name: _name.text,
        message: _message.text,
        expiresAt: _expires == null
            ? null
            : DateTime(_expires!.year, _expires!.month, _expires!.day, 23, 59),
        reminderFrequency: _reminders,
      ),
      'Saved.',
    );
  }

  Future<void> _pickExpiry() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expires != null && _expires!.isAfter(today)
          ? _expires!
          : today.add(const Duration(days: 30)),
      firstDate: today.add(const Duration(days: 1)),
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Last day to sign',
    );
    if (picked != null && mounted) setState(() => _expires = picked);
  }

  Future<void> _upload() async {
    final file = await AppScope.of(context)
        .pickApplicationFile(camera: false, accept: const ['pdf']);
    if (file == null || !mounted) return;
    await _run(
      () => _repo.uploadDocument(widget.id, file),
      'Document uploaded. Now say where each person signs.',
    );
  }

  Future<void> _editRecipient([AgreementRecipient? existing]) async {
    final edited = await showDialog<AgreementRecipient>(
      context: context,
      builder: (context) => _RecipientDialog(
        existing: existing,
        nextOrder: _a.recipients.length + 1,
      ),
    );
    if (edited == null || !mounted) return;
    await _run(
      () => _repo.update(
        widget.id,
        recipients: [
          for (final r in _a.recipients)
            if (existing != null && r.id == existing.id) edited else r,
          if (existing == null) edited,
        ],
      ),
      existing == null ? '${edited.name} added.' : 'Saved.',
    );
  }

  Future<void> _removeRecipient(AgreementRecipient r) => _run(
    () => _repo.update(
      widget.id,
      recipients: [
        for (final x in _a.recipients)
          if (x.id != r.id) x,
      ],
    ),
    '${r.name} removed, with the fields placed for them.',
  );

  Future<void> _placeFields() async {
    final saved = await Navigator.of(context).push<Agreement>(
      MaterialPageRoute(builder: (_) => AgreementFieldsScreen(agreement: _a)),
    );
    if (saved != null && mounted) {
      setState(() {
        _fill(saved);
        _note = (message: 'Fields saved.', ok: true);
      });
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              key: const Key('agreement-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _send() async {
    final people = [for (final r in _a.recipients) '${r.name} (${r.email})']
        .join(', ');
    if (!await _confirm(
          'Send for signature?',
          'An email with a private signing link goes to $people. The '
              'document and its fields cannot be changed after sending.',
          'Send',
        ) ||
        !mounted) {
      return;
    }
    if (await _run(() => _repo.send(widget.id), 'Sent for signature.')) {
      _events = await _repo
          .events(widget.id)
          .onError<ApiFailure>((_, _) => const []);
      if (mounted) setState(() {});
    }
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this agreement?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Nobody can sign it any more. Signatures already given are '
              'not kept as a completed document.',
            ),
            TextField(
              key: const Key('agreement-cancel-reason'),
              controller: reason,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Reason (optional, shown to the recipients)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('agreement-cancel-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel agreement'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _run(
      () => _repo.cancel(widget.id, reason: reason.text),
      'The agreement is cancelled.',
    );
  }

  Future<void> _delete() async {
    if (!await _confirm(
          'Delete this draft?',
          'The draft and its document are deleted. This cannot be undone.',
          'Delete',
        ) ||
        !mounted) {
      return;
    }
    final router = GoRouter.of(context);
    try {
      await _repo.delete(widget.id);
      if (mounted) router.pop();
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() => _note = (message: _plain(failure), ok: false));
    }
  }

  Future<void> _replace(AgreementRecipient r) async {
    final email = TextEditingController();
    final name = TextEditingController(text: r.name);
    String? error;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Send to someone else instead of ${r.name}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('The link already sent stops working.'),
              TextField(
                key: const Key('replace-name'),
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                key: const Key('replace-email'),
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email address',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('replace-confirm'),
              onPressed: () => _email.hasMatch(email.text.trim())
                  ? Navigator.pop(context, true)
                  : setLocal(() => error = 'Type a full email address.'),
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    await _run(
      () => _repo.replace(widget.id, r.id!, email: email.text, name: name.text),
      'Sent to ${email.text.trim()}.',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Agreement')),
    body: AsyncView<void>(
      future: _load!,
      onRetry: () => setState(() {
        _load = _read();
      }),
      builder: (context, _) => _body(context),
    ),
  );

  Widget _body(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    final a = _a;
    final on = a.canEdit && !_busy;
    return ListView(
      padding: const EdgeInsets.all(Space.x4),
      children: [
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppBadge(
              a.statusLabel,
              key: const Key('agreement-status'),
              tone: _tone(a.status),
            ),
            Text(a.reference, style: text.bodySmall),
            if (a.organisationName != null)
              Text(a.organisationName!, style: text.bodySmall),
          ],
        ),
        if (!a.canEdit) ...[
          const SizedBox(height: Space.x2),
          Text(a.name, style: text.titleLarge),
          if (a.message.isNotEmpty) Text(a.message, style: text.bodyMedium),
          if (a.cancelReason != null)
            Text('Cancelled: ${a.cancelReason}', style: text.bodyMedium),
        ],
        if (_note case final note?) ...[
          const SizedBox(height: Space.x3),
          Semantics(
            liveRegion: true,
            child: Text(
              note.message,
              key: const Key('agreement-note'),
              style: text.bodyLarge?.copyWith(
                color: note.ok ? null : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        if (a.canEdit) ...[
          const SizedBox(height: Space.x4),
          const SectionHeading('1. The document'),
          const SizedBox(height: Space.x2),
          Text(
            a.hasDocument
                ? '${a.fileName} · ${a.pages.length} '
                      '${a.pages.length == 1 ? 'page' : 'pages'}'
                : 'A PDF, up to 20 MB and 50 pages, not password-protected.',
            key: const Key('agreement-document'),
            style: text.bodyMedium,
          ),
          if (a.source == 'LEASE')
            Text(
              'Made from a lease draft: change the lease to change it.',
              style: text.bodySmall?.copyWith(color: c.muted),
            )
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('agreement-upload'),
                onPressed: on ? _upload : null,
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(a.hasDocument ? 'Replace the PDF' : 'Upload a PDF'),
              ),
            ),
          if (a.hasDocument && a.fields.isNotEmpty && a.source != 'LEASE')
            Text(
              'Replacing the PDF removes the fields placed on it.',
              style: text.bodySmall?.copyWith(color: c.muted),
            ),
          const SizedBox(height: Space.x4),
          const SectionHeading('2. The people'),
          const SizedBox(height: Space.x2),
        ] else ...[
          const SizedBox(height: Space.x4),
          const SectionHeading('People'),
          const SizedBox(height: Space.x2),
        ],
        if (a.recipients.isEmpty) Text('Nobody yet.', style: text.bodyMedium),
        for (final r in a.recipients)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x2),
            child: BrandCard(
              key: Key('recipient-${r.id}'),
              child: Padding(
                padding: const EdgeInsets.all(Space.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: Space.x2,
                      runSpacing: Space.x1,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${r.order}. ${r.name}', style: text.titleSmall),
                        AppBadge(
                          a.canEdit ? r.roleLabel : r.statusLabel,
                          tone: r.status == 'SIGNED' || r.status == 'APPROVED'
                              ? BadgeTone.success
                              : BadgeTone.neutral,
                        ),
                      ],
                    ),
                    Text(r.email, style: text.bodyMedium),
                    if (a.canEdit && r.fillsIn)
                      Text(
                        '${a.fields.where((f) => f.recipientId == r.id).length} '
                        'fields placed',
                        style: text.bodySmall?.copyWith(color: c.muted),
                      ),
                    if (r.declineReason != null)
                      Text(
                        'Declined: ${r.declineReason}',
                        style: text.bodyMedium,
                      ),
                    Wrap(
                      spacing: Space.x1,
                      children: [
                        if (a.canEdit) ...[
                          TextButton(
                            key: Key('recipient-edit-${r.id}'),
                            onPressed: on ? () => _editRecipient(r) : null,
                            child: const Text('Change'),
                          ),
                          TextButton(
                            key: Key('recipient-remove-${r.id}'),
                            onPressed: on ? () => _removeRecipient(r) : null,
                            child: const Text('Remove'),
                          ),
                        ],
                        if (a.status == 'OUT_FOR_SIGNATURE' &&
                            r.status == 'ACTIVE') ...[
                          TextButton(
                            key: Key('recipient-remind-${r.id}'),
                            onPressed: _busy
                                ? null
                                : () => _run(
                                    () => _repo.remind(widget.id, r.id!),
                                    'Reminder sent to ${r.name}.',
                                  ),
                            child: const Text('Remind'),
                          ),
                          TextButton(
                            key: Key('recipient-replace-${r.id}'),
                            onPressed: _busy ? null : () => _replace(r),
                            child: const Text('Send to someone else'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (a.canEdit) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('recipient-add'),
              onPressed: on && a.recipients.length < maxAgreementRecipients
                  ? () => _editRecipient()
                  : null,
              icon: const Icon(Icons.person_add_alt_outlined),
              label: const Text('Add a person'),
            ),
          ),
          const SizedBox(height: Space.x4),
          const SectionHeading('3. Where they sign'),
          const SizedBox(height: Space.x2),
          Text(
            '${a.fields.length} '
            '${a.fields.length == 1 ? 'field' : 'fields'} placed.',
            key: const Key('agreement-fields-count'),
            style: text.bodyMedium,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('agreement-fields'),
              onPressed:
                  on && a.hasDocument && a.recipients.any((r) => r.fillsIn)
                  ? _placeFields
                  : null,
              icon: const Icon(Icons.edit_location_alt_outlined),
              label: const Text('Place the fields'),
            ),
          ),
          const SizedBox(height: Space.x4),
          const SectionHeading('4. Send'),
          const SizedBox(height: Space.x3),
          TextField(
            key: const Key('agreement-name-field'),
            controller: _name,
            enabled: on,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          TextField(
            key: const Key('agreement-message'),
            controller: _message,
            enabled: on,
            maxLength: 2000,
            minLines: 2,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Message to the recipients (optional)',
              alignLabelWithHint: true,
            ),
          ),
          OutlinedButton.icon(
            key: const Key('agreement-expiry'),
            onPressed: on ? _pickExpiry : null,
            icon: const Icon(Icons.event_outlined),
            label: Text(
              _expires == null
                  ? 'Last day to sign'
                  : 'Last day to sign: ${formatDay(dayWire(_expires!))}',
            ),
          ),
          const SizedBox(height: Space.x3),
          SearchableSelectField<String>(
            key: ValueKey('agreement-reminders-$_reminders'),
            label: 'Reminders',
            enabled: on,
            options: [
              for (final e in reminderLabels.entries)
                SelectOption(e.key, e.value),
            ],
            value: _reminders,
            onChanged: (v) => setState(() => _reminders = v ?? 'NONE'),
          ),
          const SizedBox(height: Space.x3),
          FilledButton.tonal(
            key: const Key('agreement-save'),
            onPressed: on ? _saveDetails : null,
            child: const Text('Save'),
          ),
          const SizedBox(height: Space.x3),
          for (final m in a.missing)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x1),
              child: Text('• $m', style: text.bodyMedium),
            ),
          FilledButton.icon(
            key: const Key('agreement-send'),
            onPressed: on && (a.canSend || a.missing.isEmpty) ? _send : null,
            icon: const Icon(Icons.send_outlined),
            label: const Text('Send for signature'),
          ),
        ],
        const SizedBox(height: Space.x4),
        if (a.hasDocument)
          OutlinedButton.icon(
            key: const Key('agreement-view'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PdfScreen(
                  title: a.name,
                  load: () => AppScope.of(context).agreements.pdf(a.id),
                ),
              ),
            ),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(
              a.status == 'COMPLETED'
                  ? 'See the signed document'
                  : 'See the document',
            ),
          ),
        if (a.canCancel) ...[
          const SizedBox(height: Space.x2),
          TextButton(
            key: const Key('agreement-cancel'),
            onPressed: _busy ? null : _cancel,
            child: const Text('Cancel this agreement'),
          ),
        ],
        if (a.canEdit) ...[
          const SizedBox(height: Space.x2),
          TextButton.icon(
            key: const Key('agreement-delete'),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete this draft'),
          ),
        ],
        if (_events.isNotEmpty) ...[
          const SizedBox(height: Space.x4),
          const SectionHeading('History'),
          const SizedBox(height: Space.x2),
          for (final e in _events)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x1),
              child: Text(
                [
                  agreementEventLabel(e.action),
                  if (e.actor.isNotEmpty) e.actor,
                  formatWhen(e.at),
                ].join(' · '),
                style: text.bodyMedium,
              ),
            ),
        ],
        const SizedBox(height: Space.x6),
      ],
    );
  }
}

class _RecipientDialog extends StatefulWidget {
  const _RecipientDialog({this.existing, required this.nextOrder});

  final AgreementRecipient? existing;
  final int nextOrder;

  @override
  State<_RecipientDialog> createState() => _RecipientDialogState();
}

class _RecipientDialogState extends State<_RecipientDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _mail = TextEditingController(text: widget.existing?.email);
  late final _order = TextEditingController(
    text: '${widget.existing?.order ?? widget.nextOrder}',
  );
  late String _role = widget.existing?.role ?? 'SIGNER';
  Map<String, String> _errors = const {};

  @override
  void dispose() {
    _name.dispose();
    _mail.dispose();
    _order.dispose();
    super.dispose();
  }

  void _done() {
    final order = int.tryParse(_order.text.trim());
    final errors = {
      if (_name.text.trim().isEmpty) 'name': 'Type their name.',
      if (!_email.hasMatch(_mail.text.trim()))
        'email': 'Type a full email address.',
      if (order == null || order < 1 || order > maxAgreementRecipients)
        'order': 'A number from 1 to $maxAgreementRecipients.',
    };
    if (errors.isNotEmpty) return setState(() => _errors = errors);
    Navigator.pop(
      context,
      AgreementRecipient(
        id: widget.existing?.id,
        name: _name.text,
        email: _mail.text,
        role: _role,
        order: order!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'Add a person' : 'Change'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('recipient-name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name',
              errorText: _errors['name'],
            ),
          ),
          TextField(
            key: const Key('recipient-email'),
            controller: _mail,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Email address',
              errorText: _errors['email'],
            ),
          ),
          const SizedBox(height: Space.x3),
          SearchableSelectField<String>(
            key: const Key('recipient-role'),
            label: 'What they do',
            options: [
              for (final e in recipientRoleLabels.entries)
                SelectOption(e.key, e.value),
            ],
            value: _role,
            onChanged: (v) => setState(() => _role = v ?? 'SIGNER'),
          ),
          TextField(
            key: const Key('recipient-order'),
            controller: _order,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Turn',
              helperText:
                  'People with the same number are asked at the same time.',
              helperMaxLines: 2,
              errorText: _errors['order'],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('recipient-save'),
        onPressed: _done,
        child: const Text('Save'),
      ),
    ],
  );
}

/// Places the fields on the pages: choose a person and a kind of field, then
/// tap the page where it goes. A field can be dragged, or moved and resized
/// with the buttons.
class AgreementFieldsScreen extends StatefulWidget {
  const AgreementFieldsScreen({super.key, required this.agreement});

  final Agreement agreement;

  @override
  State<AgreementFieldsScreen> createState() => _AgreementFieldsScreenState();
}

class _AgreementFieldsScreenState extends State<AgreementFieldsScreen> {
  Future<OpenPdf>? _pdf;
  late final _fields = [...widget.agreement.fields];
  late final _people = [
    for (final r in widget.agreement.recipients)
      if (r.fillsIn) r,
  ];
  late String _person = _people.first.id!;
  FieldType _type = FieldType.signature;
  int? _selected;
  bool _saving = false;
  String? _problem;

  static const _colours = [
    Color(0xFF3949AB),
    Color(0xFF00897B),
    Color(0xFFD81B60),
    Color(0xFFF4511E),
    Color(0xFF6D4C41),
  ];

  Color _colourOf(String recipientId) =>
      _colours[_people.indexWhere((r) => r.id == recipientId).clamp(0, 99) %
          _colours.length];

  AgreementRecipient get _who => _people.firstWhere((r) => r.id == _person);

  List<FieldType> get _types => [
    for (final t in FieldType.values)
      if (!t.signerOnly || _who.role == 'SIGNER') t,
  ];

  Size _page(int number) => number <= widget.agreement.pages.length
      ? widget.agreement.pages[number - 1]
      : const Size(595, 842);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pdf ??= () async {
      final services = AppScope.of(context);
      return services.pdf.open(
        await services.agreements.pdf(widget.agreement.id),
      );
    }();
  }

  @override
  void dispose() {
    _pdf?.then((pdf) => pdf.close(), onError: (_) {});
    super.dispose();
  }

  void _placeAt(int page, Offset points) {
    final size = _page(page);
    setState(() {
      _fields.add(
        AgreementField(
          recipientId: _person,
          type: _type,
          page: page,
          x: 0,
          y: 0,
          w: _type.width,
          h: _type.height,
        ).placed(
          size,
          x: points.dx - _type.width / 2,
          y: points.dy - _type.height / 2,
        ),
      );
      _selected = _fields.length - 1;
      _problem = null;
    });
  }

  void _change(int index, AgreementField Function(AgreementField, Size) f) {
    final field = _fields[index];
    setState(() => _fields[index] = f(field, _page(field.page)));
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _problem = null;
    });
    final navigator = Navigator.of(context);
    try {
      final saved = await AppScope.of(context).agreements
          .putFields(widget.agreement.id, _fields);
      navigator.pop(saved);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem = _plain(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final selected = _selected == null ? null : _fields[_selected!];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Place the fields'),
        actions: [
          TextButton(
            key: const Key('fields-save'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.x4,
              Space.x3,
              Space.x4,
              Space.x2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableSelectField<String>(
                  key: const Key('fields-person'),
                  label: 'Field for',
                  options: [
                    for (final r in _people)
                      SelectOption(r.id!, '${r.name} (${r.roleLabel})'),
                  ],
                  value: _person,
                  onChanged: (v) => setState(() {
                    _person = v ?? _person;
                    if (!_types.contains(_type)) _type = FieldType.name;
                  }),
                ),
                const SizedBox(height: Space.x2),
                Wrap(
                  spacing: Space.x2,
                  children: [
                    for (final t in _types)
                      ChoiceChip(
                        key: Key('fields-type-${t.wire}'),
                        label: Text(t.label),
                        selected: _type == t,
                        onSelected: (_) => setState(() => _type = t),
                      ),
                  ],
                ),
                Text(
                  'Tap the page where the ${_type.label.toLowerCase()} goes.',
                  style: text.bodySmall,
                ),
                if (_problem != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _problem!,
                      key: const Key('fields-problem'),
                      style: text.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (selected != null)
            _SelectedBar(
              field: selected,
              who: _people
                  .where((r) => r.id == selected.recipientId)
                  .firstOrNull
                  ?.name,
              onNudge: (dx, dy) => _change(
                _selected!,
                (f, page) => f.placed(page, x: f.x + dx, y: f.y + dy),
              ),
              onResize: (by) => _change(
                _selected!,
                (f, page) => f.placed(page, w: f.w * by, h: f.h * by),
              ),
              onRemove: () => setState(() {
                _fields.removeAt(_selected!);
                _selected = null;
              }),
            ),
          Expanded(
            child: FutureBuilder<OpenPdf>(
              future: _pdf,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const MessageView(
                    icon: Icons.error_outline,
                    title: 'We could not open the document',
                    body: 'Go back and try again.',
                  );
                }
                final pdf = snapshot.data;
                if (pdf == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(Space.x3),
                  child: PdfPageColumn(
                    pdf: pdf,
                    label: widget.agreement.name,
                    overlay: (page, scale) => [
                      Positioned.fill(
                        child: Semantics(
                          button: true,
                          label:
                              'Page $page: place a '
                              '${_type.label.toLowerCase()} field here',
                          child: GestureDetector(
                            key: Key('fields-page-$page'),
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) =>
                                _placeAt(page, d.localPosition / scale),
                          ),
                        ),
                      ),
                      for (final (i, f) in _fields.indexed)
                        if (f.page == page)
                          Positioned(
                            left: f.x * scale,
                            top: f.y * scale,
                            width: f.w * scale,
                            height: f.h * scale,
                            child: Semantics(
                              button: true,
                              selected: _selected == i,
                              label:
                                  '${f.type.label} for '
                                  '${_people.where((r) => r.id == f.recipientId).firstOrNull?.name ?? 'a recipient'}',
                              child: GestureDetector(
                                key: Key('field-$i'),
                                onTap: () => setState(() => _selected = i),
                                onPanStart: (_) =>
                                    setState(() => _selected = i),
                                onPanUpdate: (d) => _change(
                                  i,
                                  (f, size) => f.placed(
                                    size,
                                    x: f.x + d.delta.dx / scale,
                                    y: f.y + d.delta.dy / scale,
                                  ),
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _colourOf(f.recipientId)
                                        .withValues(alpha: 0.18),
                                    border: Border.all(
                                      color: _colourOf(f.recipientId),
                                      width: _selected == i ? 2.5 : 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: FittedBox(
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Text(
                                        f.type.label,
                                        style: text.labelSmall,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The selected field: who it is for, and buttons to move, resize and
/// remove it without dragging.
class _SelectedBar extends StatelessWidget {
  const _SelectedBar({
    required this.field,
    required this.who,
    required this.onNudge,
    required this.onResize,
    required this.onRemove,
  });

  final AgreementField field;
  final String? who;
  final void Function(double dx, double dy) onNudge;
  final void Function(double by) onResize;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    Widget button(String key, String tip, IconData icon, VoidCallback go) =>
        IconButton(
          key: Key('field-$key'),
          tooltip: tip,
          onPressed: go,
          icon: Icon(icon),
        );
    return ColoredBox(
      color: context.colors.sunken,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.x3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${field.type.label}${who == null ? '' : ' for $who'}, '
              'page ${field.page}',
              key: const Key('field-selected'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Wrap(
              children: [
                button(
                  'left',
                  'Move left',
                  Icons.arrow_back,
                  () => onNudge(-10, 0),
                ),
                button(
                  'right',
                  'Move right',
                  Icons.arrow_forward,
                  () => onNudge(10, 0),
                ),
                button(
                  'up',
                  'Move up',
                  Icons.arrow_upward,
                  () => onNudge(0, -10),
                ),
                button(
                  'down',
                  'Move down',
                  Icons.arrow_downward,
                  () => onNudge(0, 10),
                ),
                button(
                  'bigger',
                  'Make bigger',
                  Icons.add,
                  () => onResize(1.15),
                ),
                button(
                  'smaller',
                  'Make smaller',
                  Icons.remove,
                  () => onResize(1 / 1.15),
                ),
                button(
                  'remove',
                  'Remove this field',
                  Icons.delete_outline,
                  onRemove,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
