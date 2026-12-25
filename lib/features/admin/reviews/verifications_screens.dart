import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show countryName, titleFromCode;
import '../admin_links.dart' show openAdminUser;
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'verifications_data.dart';

/// The verifications queue: applications for listing, managing and agency
/// roles, by status, oldest submission first.
class AdminVerificationsScreen extends StatefulWidget {
  const AdminVerificationsScreen({super.key});

  @override
  State<AdminVerificationsScreen> createState() =>
      _AdminVerificationsScreenState();
}

class _AdminVerificationsScreenState extends State<AdminVerificationsScreen> {
  final _list = GlobalKey<PagedListState<OnboardingItem>>();
  String _status = 'SUBMITTED';
  String? _role;
  String? _roleDraft;
  String _query = '';
  int _clears = 0;
  Map<String, int>? _counts;
  List<OnboardingRequirement> _roles = const [];

  VerificationsAdmin get _repo => VerificationsAdmin(adminApi(context));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoles());
  }

  Future<void> _loadRoles() async {
    try {
      final roles = await _repo.requirements();
      if (mounted) setState(() => _roles = roles);
    } on ApiFailure {
      // The role filter is optional: the queue works without it.
    }
  }

  Future<Paged<OnboardingItem>> _load(int page) async {
    final result = await _repo.list(
      status: _status,
      role: _role,
      query: _query,
      page: page,
    );
    if (mounted) setState(() => _counts = result.counts);
    return result.page;
  }

  bool get _filtered => _role != null || _query.isNotEmpty;

  void _clear() => setState(() {
    _role = null;
    _roleDraft = null;
    _query = '';
    _clears++;
  });

  Future<void> _open(OnboardingItem item) async {
    await pushAdmin(context, AdminVerificationScreen(id: item.id));
    if (mounted) await _list.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final counts = _counts;
    return AdminPageFrame(
      title: 'Verifications',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Verifications',
          'Applications for listing, managing and agency roles. Oldest '
              'submission first.',
        ),
        ChipBar<String>(
          label: 'Applications by status',
          keyPrefix: 'verification-status',
          selected: _status,
          onSelected: (v) => setState(() => _status = v),
          choices: [
            for (final s in onboardingStatusOrder)
              (
                value: s,
                label:
                    '${onboardingStatusLabel(s)} '
                    '(${counts == null ? '–' : (counts[s] ?? 0)})',
              ),
          ],
        ),
        SearchableSelectField<String>(
          key: ValueKey('verification-role-$_clears'),
          label: 'Role',
          anyLabel: 'Any role',
          value: _roleDraft,
          options: [
            for (final r in _roles)
              SelectOption(r.role, r.label, keywords: r.role),
          ],
          onChanged: (v) => setState(() => _roleDraft = v),
        ),
        const SizedBox(height: Space.x3),
        SearchBox(
          key: ValueKey('verification-search-$_clears'),
          label: 'Search',
          hint: 'Applicant, email or business',
          fieldKey: const ValueKey('verification-search'),
          buttonLabel: 'Filter',
          onSearch: (q) => setState(() {
            _query = q;
            _role = _roleDraft;
          }),
        ),
        PagedList<OnboardingItem>(
          key: _list,
          filters: (_status, _role, _query),
          load: _load,
          itemBuilder: (context, item) => _row(item),
          loadingLabel: 'Loading applications',
          noun: ('application', 'applications'),
          pagesLabel: 'Application pages',
          empty: _filtered
              ? EmptyBlock(
                  'No applications match those filters',
                  actionLabel: 'Clear filters',
                  onAction: _clear,
                )
              : EmptyBlock(
                  onboardingEmptyText[_status] ?? 'No applications here.',
                ),
        ),
      ],
    );
  }

  Widget _row(OnboardingItem item) {
    final business =
        item.businessName ??
        (item.agency != null
            ? 'Joining ${item.agency!.name}'
            : 'No business or agency');
    return AdminRow(
      key: Key('verification-${item.id}'),
      title: item.applicantName,
      onTap: () => _open(item),
      badges: [
        ToneBadge(item.roleLabel, tone: Tone.primary),
        ToneBadge(
          onboardingStatusLabel(item.status, item.statusLabel),
          tone: onboardingStatusTone(item.status),
        ),
      ],
      lines: [
        MetaText(
          item.submittedAt != null
              ? 'Submitted ${formatWhen(item.submittedAt)}'
              : 'Updated ${formatWhen(item.updatedAt)}',
        ),
        Text(item.applicantEmail),
        Text(business),
        MetaText(plural(item.documentCount, 'document')),
      ],
    );
  }
}

/// One application: who applied, what they gave, their files and history,
/// and the decision.
class AdminVerificationScreen extends StatefulWidget {
  const AdminVerificationScreen({super.key, required this.id});

  final String id;

  @override
  State<AdminVerificationScreen> createState() =>
      _AdminVerificationScreenState();
}

enum _Decision { approve, changes, reject }

class _AdminVerificationScreenState extends State<AdminVerificationScreen> {
  OnboardingApplication? _app;
  Object? _error;
  List<OnboardingRequirement> _requirements = const [];
  Outcome? _notice;
  List<String> _bullets = const [];
  _Decision? _action;
  final _text = TextEditingController();
  String? _fieldError;
  Outcome? _problem;
  bool _busy = false;
  Timer? _poll;
  int _polls = 0;

  VerificationsAdmin get _repo => VerificationsAdmin(adminApi(context));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _read();
      _loadRequirements();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadRequirements() async {
    try {
      final list = await _repo.requirements();
      if (mounted) setState(() => _requirements = list);
    } on ApiFailure {
      // Only used for words: the page works without it.
    }
  }

  Future<void> _read() async {
    setState(() => _error = null);
    try {
      final app = await _repo.read(widget.id);
      if (!mounted) return;
      setState(() => _app = app);
      _schedulePoll(app);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Reads again every 12 s, for up to 10 minutes, while a file is being
  /// checked for viruses.
  void _schedulePoll(OnboardingApplication app) {
    _poll?.cancel();
    if (!app.documents.any((d) => d.scan.isPending) || _polls >= 50) return;
    _poll = Timer(const Duration(seconds: 12), () {
      _polls++;
      if (mounted) _read();
    });
  }

  void _openWeb(String path) =>
      AppScope.of(context).openLink(Uri.parse('${AppConfig.webBaseUrl}$path'));

  String _outcomeText(OnboardingApplication app) {
    OnboardingRequirement? req;
    for (final r in _requirements) {
      if (r.role == app.role) req = r;
    }
    final directory = req?.directoryKind == null
        ? null
        : titleFromCode(req!.directoryKind!);
    final profile = directory == null
        ? ''
        : ' and a public profile under Professionals, in “$directory”, with '
              'a Verified badge';
    switch (app.outcome) {
      case 'ORGANISATION':
        final kind = req?.organisationKind == null
            ? 'organisation'
            : titleFromCode(req!.organisationKind!);
        final name = app.detailText('business_name');
        return 'a new organisation of the kind $kind'
            '${name.isEmpty ? '' : ' “$name”'}, with the applicant as its '
            'principal$profile. The role becomes active.';
      case 'AGENCY_MEMBER':
        return 'a membership for the applicant in '
            '${app.agency?.name ?? 'the agency they named'}$profile. The role '
            'becomes active.';
      default:
        return 'nothing new. The role becomes active on the applicant’s '
            'account.';
    }
  }

  void _start(_Decision action) => setState(() {
    _action = action;
    _text.clear();
    _fieldError = null;
    _problem = null;
  });

  Future<void> _decide() async {
    final action = _action;
    if (action == null) return;
    final text = _text.text.trim();
    if (action != _Decision.approve) {
      final length = text.runes.length;
      final problem = text.isEmpty
          ? 'Write the reason.'
          : length < 5
          ? 'Use at least 5 characters.'
          : length > 500
          ? 'Use 500 characters or fewer.'
          : null;
      if (problem != null) {
        setState(() => _fieldError = problem);
        return;
      }
    } else if (text.runes.length > 500) {
      setState(() => _fieldError = 'Use 500 characters or fewer.');
      return;
    }
    setState(() {
      _busy = true;
      _fieldError = null;
      _problem = null;
      _notice = null;
      _bullets = const [];
    });
    try {
      switch (action) {
        case _Decision.approve:
          final (app, created) = await _repo.approve(widget.id, text);
          if (!mounted) return;
          _done(app, 'Application approved.', [
            if (created.organisationId != null)
              'An organisation was created for the applicant.',
            if (created.membershipRole != null)
              'The applicant is now a member with the role '
                  '${roleName(created.membershipRole!)}.',
            created.profile != null
                ? 'A verified public profile was published. It can take about '
                      'a minute to appear under Professionals.'
                : 'No public profile was created for this role.',
          ]);
        case _Decision.reject:
          final app = await _repo.reject(widget.id, text);
          if (!mounted) return;
          _done(app, 'Application rejected. The applicant has been told why.');
        case _Decision.changes:
          final app = await _repo.requestChanges(widget.id, text);
          if (!mounted) return;
          _done(
            app,
            'Changes requested. The applicant has been told what to change.',
          );
      }
    } on ApiFailure catch (f) {
      if (!mounted) return;
      final field = f.fields['reason'] ?? f.fields['note'];
      if (f.status == 409) {
        setState(() {
          _busy = false;
          _action = null;
          _problem = failed(
            f.code == 'AGENCY_NOT_VERIFIED'
                ? agencyNotVerifiedText
                : decidedElsewhereText,
          );
        });
        await _read();
      } else {
        setState(() {
          _busy = false;
          if (field != null) {
            _fieldError = field;
          } else {
            _problem = failed(
              f.message,
              detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
            );
          }
        });
      }
    }
  }

  void _done(
    OnboardingApplication app,
    String message, [
    List<String> bullets = const [],
  ]) {
    setState(() {
      _busy = false;
      _app = app;
      _action = null;
      _notice = done(message);
      _bullets = bullets;
    });
    _toTop();
  }

  /// Shows the top of the page, where the result is.
  void _toTop() {
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final app = _app;
    final error = _error;
    return AdminPageFrame(
      title: 'Application',
      onRefresh: _read,
      children: [
        if (error is ApiFailure && error.status == 404)
          const EmptyBlock(
            'Application not found',
            body:
                'There is no application at this address, or it belongs to a '
                'market you do not administer.',
          )
        else if (error != null)
          LoadError(error, onRetry: _read)
        else if (app == null)
          const LoadingBlock('Loading the application')
        else
          ..._page(app),
      ],
    );
  }

  List<Widget> _page(OnboardingApplication app) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    final profile = app.profile;
    final market = app.marketCode;
    return [
      Semantics(
        header: true,
        child: Text(app.applicant.name, style: text.headlineSmall),
      ),
      const SizedBox(height: Space.x2),
      Wrap(
        spacing: Space.x1,
        runSpacing: Space.x1,
        children: [
          ToneBadge(app.roleLabel, tone: Tone.primary),
          ToneBadge(
            onboardingStatusLabel(app.status, app.statusLabel),
            tone: onboardingStatusTone(app.status),
          ),
        ],
      ),
      if (profile != null)
        LinkText(
          'View the public profile',
          key: const Key('verification-profile'),
          onTap: () => _openWeb('/directory/${profile.kind}/${profile.slug}'),
        ),
      const SizedBox(height: Space.x3),
      if (_notice != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            _notice!.message,
            tone: _notice!.tone,
            detail: _bullets.isEmpty
                ? null
                : [for (final b in _bullets) '• $b'].join('\n'),
          ),
        ),
      AdminSection(
        title: 'Applicant',
        children: [
          LabelValue(
            'Name',
            app.applicant.name,
            child: app.applicant.id.isEmpty
                ? null
                : LinkText(
                    app.applicant.name,
                    key: const Key('verification-applicant'),
                    onTap: () => openAdminUser(context, app.applicant.id),
                  ),
          ),
          LabelValue(
            'Email',
            '${app.applicant.email} · '
                '${app.applicant.emailVerified ? 'Confirmed' : 'Not confirmed'}',
          ),
          LabelValue('Account created', formatDay(app.applicant.createdAt)),
          LabelValue(
            'Country',
            market == null ? 'None yet' : countryName(market),
          ),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: 'Approving creates: ',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(text: _outcomeText(app)),
              ],
            ),
          ),
        ],
      ),
      AdminSection(
        title: 'Details',
        children: [
          for (final f in app.shownFields) _detail(app, f),
          if (app.shownFields.isEmpty) const Text('None given.'),
        ],
      ),
      _documents(app),
      AdminSection(
        title: 'History',
        children: [
          if (app.history.isEmpty)
            const Text(
              'Nothing has happened yet. The application has not been '
              'submitted.',
            ),
          for (final h in app.history)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${onboardingStatusLabel(h.to, h.toLabel)} '
                    '(was ${onboardingStatusLabel(h.from, h.fromLabel)})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  MetaText(
                    '${h.actorName.isEmpty ? 'An account that no longer exists' : h.actorName}'
                    ' · ${formatWhen(h.at)}',
                  ),
                  if (h.reason != null) Text(h.reason!),
                ],
              ),
            ),
        ],
      ),
      _decision(app, c),
    ];
  }

  Widget _detail(OnboardingApplication app, RequiredField f) {
    final spec = onboardingFieldSpec(f.name);
    var value = f.name == 'agency_slug' && app.agency != null
        ? app.agency!.name
        : app.detailText(f.name);
    if (f.name == 'country' && value.isNotEmpty) value = countryName(value);
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      key: Key('verification-field-${f.name}'),
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Space.x2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  spec.label,
                  style: text.labelMedium?.copyWith(color: c.muted),
                ),
                if (spec.private)
                  const ToneBadge('Private', tone: Tone.warning),
              ],
            ),
            const SizedBox(height: 2),
            value.isEmpty
                ? Text(
                    f.required ? 'Not given (required)' : 'Not given',
                    style: TextStyle(color: c.subtle),
                  )
                : Text(value, style: text.bodyLarge),
          ],
        ),
      ),
    );
  }

  Widget _documents(OnboardingApplication app) {
    final known = {for (final d in app.requiredDocuments) d.code};
    final extras = [
      for (final d in app.documents)
        if (!known.contains(d.typeCode)) d,
    ];
    return AdminSection(
      title: 'Documents',
      children: [
        const Text(
          'Files open on the website, where you are signed in as an '
          'administrator. Every time a file is opened it is recorded in the '
          'audit log.',
        ),
        const SizedBox(height: Space.x3),
        for (final type in app.requiredDocuments)
          _documentType(
            type,
            app.documents.where((d) => d.typeCode == type.code).toList(),
          ),
        for (final d in extras)
          _documentType(
            (
              code: d.typeCode,
              label: d.typeLabel,
              description: '',
              required: false,
              provided: true,
            ),
            [d],
          ),
        if (app.requiredDocuments.isEmpty && extras.isEmpty)
          const Text('No documents are asked for this role.'),
        if (app.documents.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(top: Space.x2),
            child: ListTile(
              key: const Key('verification-open-web'),
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open on the website'),
              subtitle: const Text(
                'Open the files on the website, where you are signed in as '
                'an administrator.',
              ),
              onTap: () => _openWeb('/admin/verifications/${app.id}'),
            ),
          ),
      ],
    );
  }

  Widget _documentType(RequiredDocument type, List<OnboardingDocument> files) {
    final (badge, tone) = files.isNotEmpty
        ? ('Attached', Tone.success)
        : type.required
        ? ('Missing (required)', Tone.danger)
        : ('Not attached', Tone.neutral);
    return Padding(
      key: Key('verification-doc-${type.code}'),
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${type.label}${type.required ? '' : ' (optional)'}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              ToneBadge(badge, tone: tone),
            ],
          ),
          if (type.description.isNotEmpty) MetaText(type.description),
          for (final f in files) ...[
            const SizedBox(height: Space.x1),
            Text(f.fileName),
            MetaText(
              '${fileSizeText(f.sizeBytes)} · uploaded '
              '${formatWhen(f.uploadedAt)}',
            ),
            if (f.scan.isPending) ...[
              const Padding(
                padding: EdgeInsets.only(top: Space.x1),
                child: ToneBadge(
                  'Being checked for viruses',
                  tone: Tone.warning,
                ),
              ),
              const MetaText(
                'It can be opened once the check is done, usually within a '
                'minute. This page updates by itself.',
              ),
            ],
            if (f.scan.isInfected) ...[
              const Padding(
                padding: EdgeInsets.only(top: Space.x1),
                child: ToneBadge(
                  'Removed: this file looked unsafe',
                  tone: Tone.danger,
                ),
              ),
              const MetaText(
                'It failed our virus check and was deleted, so it cannot be '
                'opened. A clean copy has to be uploaded again.',
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _decision(OnboardingApplication app, AppColors c) {
    final decided = app.decidedAt == null ? '' : formatDay(app.decidedAt);
    return AdminSection(
      title: 'Decision',
      children: [
        for (final f in app.fields)
          _check(onboardingFieldSpec(f.name).label, f.provided, f.required, c),
        for (final d in app.requiredDocuments)
          _check(d.label, d.provided, d.required, c),
        const SizedBox(height: Space.x2),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Notice(
              _problem!.message,
              tone: Tone.danger,
              detail: _problem!.detail,
            ),
          ),
        if (app.status == 'SUBMITTED') ...[
          if (app.missingRequired)
            const Padding(
              padding: EdgeInsets.only(bottom: Space.x3),
              child: Notice(
                'Something required is missing. Check before approving.',
                tone: Tone.warning,
              ),
            ),
          if (_action == null)
            Wrap(
              spacing: Space.x2,
              runSpacing: Space.x2,
              children: [
                FilledButton(
                  key: const Key('verification-approve'),
                  onPressed: () => _start(_Decision.approve),
                  child: const Text('Approve'),
                ),
                OutlinedButton(
                  key: const Key('verification-changes'),
                  onPressed: () => _start(_Decision.changes),
                  child: const Text('Request changes'),
                ),
                DangerButton(
                  key: const Key('verification-reject'),
                  label: 'Reject',
                  onPressed: () => _start(_Decision.reject),
                ),
              ],
            )
          else
            _confirmForm(app),
        ] else
          Text(switch (app.status) {
            'DRAFT' =>
              'The applicant has not submitted this yet, so there is nothing '
                  'to decide.',
            'CHANGES_REQUESTED' =>
              'Changes were requested. There is nothing to decide until the '
                  'applicant submits it again.',
            'APPROVED' => 'This application was approved on $decided.',
            'REJECTED' => 'This application was rejected on $decided.',
            _ => 'There is nothing to decide.',
          }),
        if (app.decisionReason != null && app.status != 'SUBMITTED') ...[
          const SizedBox(height: Space.x2),
          MetaText('Reason: ${app.decisionReason}'),
        ],
      ],
    );
  }

  Widget _check(String label, bool provided, bool required, AppColors c) {
    final (icon, colour, words) = provided
        ? (Icons.check_circle_outline, c.success, 'provided')
        : required
        ? (Icons.error_outline, c.danger, 'missing (required)')
        : (Icons.remove_circle_outline, c.muted, 'not provided (optional)');
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 18, color: colour)),
          const SizedBox(width: Space.x2),
          Expanded(child: Text('$label: $words')),
        ],
      ),
    );
  }

  Widget _confirmForm(OnboardingApplication app) {
    final action = _action!;
    final (heading, confirm, pending, explain) = switch (action) {
      _Decision.approve => (
        'Approve this application',
        'Confirm approval',
        'Approving…',
        'Approving creates ${_outcomeText(app)} The applicant is emailed. '
            'This cannot be undone from this screen.',
      ),
      _Decision.changes => (
        'Ask the applicant for changes',
        'Send request',
        'Sending…',
        'The applicant is emailed your reason and can edit and resubmit the '
            'application.',
      ),
      _Decision.reject => (
        'Reject this application',
        'Confirm rejection',
        'Rejecting…',
        'The applicant is emailed your reason. They can start a new '
            'application for the role.',
      ),
    };
    final approve = action == _Decision.approve;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(heading, style: Theme.of(context).textTheme.titleSmall),
        ),
        const SizedBox(height: Space.x1),
        Text(explain),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('verification-text'),
          controller: _text,
          enabled: !_busy,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: approve
                ? 'Note for the applicant (optional)'
                : 'Reason, shown to the applicant',
            helperText: approve
                ? null
                : 'At least 5 characters. Say exactly what is wrong or what '
                      'to change.',
            helperMaxLines: 3,
            errorText: _fieldError,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x2),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            action == _Decision.reject
                ? DangerButton(
                    key: const Key('verification-confirm'),
                    label: _busy ? pending : confirm,
                    onPressed: _busy ? null : _decide,
                  )
                : FilledButton(
                    key: const Key('verification-confirm'),
                    onPressed: _busy ? null : _decide,
                    child: Text(_busy ? pending : confirm),
                  ),
            TextButton(
              key: const Key('verification-cancel'),
              onPressed: _busy ? null : () => setState(() => _action = null),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ],
    );
  }
}
