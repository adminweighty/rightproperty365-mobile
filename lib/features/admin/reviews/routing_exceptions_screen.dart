import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'routing_exceptions_data.dart';

/// Requests nobody could receive: customer requests about a listing with
/// no one to send them to, passed on by hand and marked as dealt with.
class AdminRoutingExceptionsScreen extends StatefulWidget {
  const AdminRoutingExceptionsScreen({super.key});

  @override
  State<AdminRoutingExceptionsScreen> createState() =>
      _AdminRoutingExceptionsScreenState();
}

enum _Form { assign, resolve }

class _AdminRoutingExceptionsScreenState
    extends State<AdminRoutingExceptionsScreen> {
  final _list = GlobalKey<PagedListState<RoutingException>>();
  final _formKey = GlobalKey<FormState>();
  final _note = TextEditingController();
  String _state = 'OPEN';
  int _restarts = 0;
  int _lastPage = 1;
  int _lastTotal = 0;
  Outcome? _notice;

  String? _openId;
  _Form? _form;
  List<RoutingCandidate>? _candidates;
  ApiFailure? _candidateError;
  String? _organisation;
  String? _person;
  Map<String, String> _errors = {};
  Outcome? _problem;
  bool _busy = false;

  RoutingExceptionsAdmin get _repo => RoutingExceptionsAdmin(adminApi(context));

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<Paged<RoutingException>> _load(int page) async {
    final result = await _repo.list(state: _state, page: page);
    if (mounted) {
      setState(() {
        _lastPage = page;
        _lastTotal = result.total;
      });
    }
    return result;
  }

  void _close() => setState(() {
    _openId = null;
    _form = null;
    _errors = {};
    _problem = null;
  });

  Future<void> _start(RoutingException r, _Form form) async {
    setState(() {
      _openId = r.requestId;
      _form = form;
      _note.clear();
      _organisation = null;
      _person = null;
      _errors = {};
      _problem = null;
      _candidates = null;
      _candidateError = null;
    });
    if (form != _Form.assign) return;
    try {
      final list = await _repo.candidates(r.requestId);
      if (mounted && _openId == r.requestId) {
        setState(() => _candidates = list);
      }
    } on ApiFailure catch (f) {
      if (mounted && _openId == r.requestId) {
        setState(() => _candidateError = f);
      }
    }
  }

  Future<void> _refreshAfterConflict(RoutingException r) async {
    setState(() {
      _busy = false;
      _openId = null;
      _form = null;
      _notice = warned(
        'Another administrator already dealt with ${r.reference}. The list '
        'has been refreshed.',
      );
    });
    await _list.currentState?.reload();
  }

  void _failed(ApiFailure f, Set<String> fields) {
    final shown = {
      for (final e in f.fields.entries)
        if (fields.contains(e.key)) e.key: e.value,
    };
    setState(() {
      _busy = false;
      _errors = shown;
      if (shown.isEmpty) {
        _problem = failed(
          f.message,
          detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
        );
      }
    });
    _formKey.currentState?.validate();
  }

  Future<void> _send(RoutingException r) async {
    setState(() {
      _errors = {};
      _problem = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final org = _organisation!;
    RoutingCandidate? candidate;
    for (final c in _candidates ?? const <RoutingCandidate>[]) {
      if (c.organisationId == org) candidate = c;
    }
    String? memberName;
    for (final m in candidate?.members ?? const <CandidateMember>[]) {
      if (m.userId == _person) memberName = m.name;
    }
    setState(() => _busy = true);
    try {
      await _repo.assign(
        r.requestId,
        organisationId: org,
        userId: _person,
        note: _note.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _openId = null;
        _form = null;
        _notice = done(
          '${r.reference} was sent to '
          '${memberName ?? candidate?.name ?? 'the organisation'}. They have '
          'been notified.',
        );
      });
      await _list.currentState?.reload();
    } on ApiFailure catch (f) {
      if (!mounted) return;
      if (f.status == 409) return _refreshAfterConflict(r);
      _failed(f, const {'organisation_id', 'user_id', 'note'});
    }
  }

  Future<void> _resolve(RoutingException r) async {
    setState(() {
      _busy = true;
      _errors = {};
      _problem = null;
    });
    try {
      await _repo.resolve(r.requestId, _note.text.trim());
      if (!mounted) return;
      setState(() {
        _busy = false;
        _openId = null;
        _form = null;
        _notice = done('${r.reference} is marked as dealt with.');
      });
      await _list.currentState?.reload();
    } on ApiFailure catch (f) {
      if (!mounted) return;
      if (f.status == 409) return _refreshAfterConflict(r);
      _failed(f, const {'note'});
    }
  }

  void _openLink(Uri uri) => AppScope.of(context).openLink(uri);

  @override
  Widget build(BuildContext context) {
    final Widget empty;
    if (_lastTotal > 0) {
      empty = EmptyBlock(
        'There is no page $_lastPage of these requests',
        actionLabel: 'Go to page 1',
        onAction: () => setState(() => _restarts++),
      );
    } else if (_state == 'OPEN') {
      empty = const EmptyBlock(
        'Every request has a recipient',
        body: 'Nothing is waiting to be passed on.',
      );
    } else {
      empty = const EmptyBlock('No requests here');
    }
    return AdminPageFrame(
      title: 'Requests nobody could receive',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Requests nobody could receive',
          'Customer requests about a listing that had no one to send them '
              'to. Pass each one on by hand using the customer’s details, '
              'then mark it as dealt with. The longest waiting are first.',
        ),
        ChipBar<String>(
          label: 'Requests by state',
          keyPrefix: 'routing-state',
          selected: _state,
          onSelected: (v) => setState(() {
            _state = v;
            _lastTotal = 0;
            _openId = null;
          }),
          choices: routingStates,
        ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Notice(
              _notice!.message,
              tone: _notice!.tone,
              detail: _notice!.detail,
            ),
          ),
        PagedList<RoutingException>(
          key: _list,
          filters: (_state, _restarts),
          load: _load,
          itemBuilder: (context, r) => _row(r),
          loadingLabel: 'Loading requests',
          noun: ('request', 'requests'),
          pagesLabel: 'Request pages',
          empty: empty,
        ),
      ],
    );
  }

  Widget _row(RoutingException r) {
    final c = context.colors;
    final listing = r.listing;
    final stay = r.stayText;
    return KeyedSubtree(
      key: Key('routing-${r.requestId}'),
      child: AdminSection(
        title: listing == null
            ? '${r.contactName} about a listing with no public page'
            : '${r.contactName} about ${listing.title}',
        children: [
          Wrap(
            spacing: Space.x1,
            runSpacing: Space.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              r.open
                  ? ToneBadge(
                      r.statusLabel ?? 'Unable to route',
                      tone: Tone.warning,
                    )
                  : ToneBadge(
                      r.statusLabel ?? 'Dealt with',
                      tone: Tone.success,
                    ),
              ToneBadge(titleCaseCode(r.requestType), tone: Tone.info),
              Text(
                r.reference,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
              MetaText(formatWhen(r.createdAt)),
            ],
          ),
          if (listing != null)
            LinkText(
              'Open the listing',
              key: Key('routing-listing-${r.requestId}'),
              onTap: () => _openLink(
                Uri.parse('${AppConfig.webBaseUrl}/listings/${listing.slug}'),
              ),
            ),
          if (stay != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.x1),
              child: Text('Asks to stay $stay'),
            ),
          const SizedBox(height: Space.x2),
          Text(r.message),
          const SizedBox(height: Space.x1),
          LinkText(
            r.contactEmail,
            key: Key('routing-email-${r.requestId}'),
            onTap: () => _openLink(Uri(scheme: 'mailto', path: r.contactEmail)),
          ),
          if (r.contactPhone != null)
            LinkText(
              r.contactPhone!,
              key: Key('routing-phone-${r.requestId}'),
              onTap: () => _openLink(
                Uri(
                  scheme: 'tel',
                  path: r.contactPhone!.replaceAll(RegExp(r'\s'), ''),
                ),
              ),
            ),
          MetaText(
            'Prefers ${titleCaseCode(r.preferredContactMethod).toLowerCase()}',
            color: c.muted,
          ),
          const SizedBox(height: Space.x3),
          if (!r.open) ...[
            Text(
              'Dealt with${r.resolvedAt == null ? '' : ' ${formatWhen(r.resolvedAt)}'}.',
            ),
            if (r.resolutionNote != null) Text(r.resolutionNote!),
          ] else if (_openId == r.requestId && _form == _Form.assign)
            _assignForm(r)
          else if (_openId == r.requestId && _form == _Form.resolve)
            _resolveForm(r)
          else
            Wrap(
              spacing: Space.x2,
              runSpacing: Space.x2,
              children: [
                FilledButton(
                  key: Key('routing-assign-${r.requestId}'),
                  onPressed: () => _start(r, _Form.assign),
                  child: const Text('Send to an organisation'),
                ),
                OutlinedButton(
                  key: Key('routing-resolve-${r.requestId}'),
                  onPressed: () => _start(r, _Form.resolve),
                  child: const Text('Mark as dealt with'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _heading(String text) => Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _problemNotice() => _problem == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            _problem!.message,
            tone: Tone.danger,
            detail: _problem!.detail,
          ),
        );

  Widget _noteField(String label, String key) => TextField(
    key: Key(key),
    controller: _note,
    enabled: !_busy,
    minLines: 2,
    maxLines: 4,
    maxLength: 2000,
    decoration: InputDecoration(
      labelText: label,
      errorText: _errors['note'],
      errorMaxLines: 3,
    ),
  );

  Widget _assignForm(RoutingException r) {
    final candidates = _candidates;
    RoutingCandidate? chosen;
    for (final c in candidates ?? const <RoutingCandidate>[]) {
      if (c.organisationId == _organisation) chosen = c;
    }
    final cancel = TextButton(
      key: const Key('routing-cancel'),
      onPressed: _busy ? null : _close,
      child: const Text('Cancel'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Send ${r.reference} to an organisation'),
        const SizedBox(height: Space.x1),
        const Text(
          'Only organisations of the request\'s country with an active owner, '
          'manager or independent agent are listed. They get the request in their '
          'inbox and are notified; the customer is not emailed again.',
        ),
        const SizedBox(height: Space.x3),
        if (_candidateError != null) ...[
          Notice(_candidateError!.message, tone: Tone.danger),
          const SizedBox(height: Space.x2),
          Align(alignment: Alignment.centerLeft, child: cancel),
        ] else if (candidates == null)
          const LoadingBlock('Loading the organisations…')
        else if (candidates.isEmpty) ...[
          const Text('No organisation in this country can receive it.'),
          Align(alignment: Alignment.centerLeft, child: cancel),
        ] else
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableSelectField<String>(
                  key: const Key('routing-organisation'),
                  label: 'Organisation',
                  value: _organisation,
                  enabled: !_busy,
                  options: [
                    for (final c in candidates)
                      SelectOption(
                        c.organisationId,
                        '${c.name} · ${titleCaseCode(c.kind)}',
                      ),
                  ],
                  validator: (v) =>
                      _errors['organisation_id'] ??
                      (v == null ? 'Choose the organisation.' : null),
                  onChanged: (v) => setState(() {
                    _organisation = v;
                    _person = null;
                  }),
                ),
                if (chosen != null) ...[
                  const SizedBox(height: Space.x3),
                  SearchableSelectField<String>(
                    key: ValueKey('routing-person-${chosen.organisationId}'),
                    label: 'Person (optional)',
                    anyLabel: 'The organisation\'s inbox',
                    helperText:
                        'Leave empty to send it to the organisation\'s inbox.',
                    value: _person,
                    enabled: !_busy,
                    options: [
                      for (final m in chosen.members)
                        SelectOption(
                          m.userId,
                          '${m.name} · ${titleCaseCode(m.role)}',
                        ),
                    ],
                    validator: (_) => _errors['user_id'],
                    onChanged: (v) => setState(() => _person = v),
                  ),
                ],
                const SizedBox(height: Space.x3),
                _noteField(
                  'Note for other administrators (optional)',
                  'routing-note',
                ),
                const SizedBox(height: Space.x2),
                _problemNotice(),
                Wrap(
                  spacing: Space.x2,
                  runSpacing: Space.x2,
                  children: [
                    FilledButton(
                      key: const Key('routing-send'),
                      onPressed: _busy ? null : () => _send(r),
                      child: Text(_busy ? 'Sending…' : 'Send'),
                    ),
                    cancel,
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _resolveForm(RoutingException r) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading('Mark ${r.reference} as dealt with'),
      const SizedBox(height: Space.x1),
      const Text(
        'The request stays without a recipient; this only records that '
        'someone has passed it on or closed it.',
      ),
      const SizedBox(height: Space.x3),
      _noteField('What was done (optional)', 'routing-resolve-note'),
      const SizedBox(height: Space.x2),
      _problemNotice(),
      Wrap(
        spacing: Space.x2,
        runSpacing: Space.x2,
        children: [
          FilledButton(
            key: const Key('routing-resolve-confirm'),
            onPressed: _busy ? null : () => _resolve(r),
            child: Text(_busy ? 'Saving…' : 'Mark as dealt with'),
          ),
          TextButton(
            key: const Key('routing-keep-open'),
            onPressed: _busy ? null : _close,
            child: const Text('Keep it open'),
          ),
        ],
      ),
    ],
  );
}
