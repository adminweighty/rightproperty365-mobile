import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/website_link.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/searchable_select.dart';
import '../admin/kit/admin_format.dart' show formatWhen;
import 'team_admin.dart';
import 'team_repository.dart';

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.status == 403
    ? 'Only the owner and managers of the organisation can do this.'
    : failure.fields.isNotEmpty
    ? failure.fields.values.join(' ')
    : failure.message;

/// The branches of an organisation and who is pinned to each.
class BranchesScreen extends StatefulWidget {
  const BranchesScreen({super.key, required this.organisationId});

  final String organisationId;

  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends State<BranchesScreen> {
  Future<void>? _load;
  BranchList _list = (branches: const [], pinned: const {});
  List<TeamMember> _members = const [];
  bool _busy = false;
  ({String message, bool ok})? _note;

  String get _org => widget.organisationId;

  Future<void> _read() async {
    final services = AppScope.of(context);
    final branches = services.teamAdmin.branches(_org);
    final team = await services.team.members(_org);
    _list = await branches;
    _members = team.members;
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await action();
      await _read();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: done, ok: true);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  Future<String?> _askName(String title, [String initial = '']) {
    final name = TextEditingController(text: initial);
    String? error;
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(title),
          content: TextField(
            key: const Key('branch-name'),
            controller: name,
            autofocus: true,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name',
              helperText: 'Such as Borrowdale or Head office.',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('branch-save'),
              onPressed: () => name.text.trim().isEmpty
                  ? setLocal(() => error = 'Name the branch.')
                  : Navigator.pop(context, name.text),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final active = [
      for (final b in _list.branches)
        if (b.active) b,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Branches')),
      body: AsyncView<void>(
        future: _load!,
        onRetry: () => setState(() {
          _load = _read();
        }),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            Text(
              'A member pinned to a branch sees only the work of that '
              'branch and work with no branch. Everyone else sees the '
              'whole organisation.',
              style: text.bodyMedium,
            ),
            if (_note case final note?) ...[
              const SizedBox(height: Space.x3),
              Semantics(
                liveRegion: true,
                child: Text(
                  note.message,
                  key: const Key('branches-note'),
                  style: text.bodyLarge?.copyWith(
                    color: note.ok ? null : Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: Space.x4),
            const SectionHeading('Branches'),
            const SizedBox(height: Space.x2),
            if (_list.branches.isEmpty)
              Text(
                'No branches yet.',
                key: const Key('branches-empty'),
                style: text.bodyMedium,
              ),
            for (final b in _list.branches)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x2),
                child: BrandCard(
                  key: Key('branch-${b.id}'),
                  child: Padding(
                    padding: const EdgeInsets.all(Space.x3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: Space.x2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(b.name, style: text.titleSmall),
                            if (!b.active) const AppBadge('Archived'),
                          ],
                        ),
                        Text(
                          '${_list.pinned.values.where((id) => id == b.id).length} '
                          'pinned',
                          style: text.bodySmall,
                        ),
                        Wrap(
                          spacing: Space.x1,
                          children: [
                            TextButton(
                              key: Key('branch-rename-${b.id}'),
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      final name = await _askName(
                                        'Rename ${b.name}',
                                        b.name,
                                      );
                                      if (name == null || !mounted) return;
                                      await _run(
                                        () => AppScope.of(context).teamAdmin
                                            .updateBranch(
                                              _org,
                                              b.id,
                                              name: name,
                                            ),
                                        'Renamed.',
                                      );
                                    },
                              child: const Text('Rename'),
                            ),
                            TextButton(
                              key: Key('branch-archive-${b.id}'),
                              onPressed: _busy
                                  ? null
                                  : () => _run(
                                      () => AppScope.of(context).teamAdmin
                                          .updateBranch(
                                            _org,
                                            b.id,
                                            active: !b.active,
                                          ),
                                      b.active
                                          ? '${b.name} is archived.'
                                          : '${b.name} is in use again.',
                                    ),
                              child: Text(b.active ? 'Archive' : 'Use again'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('branch-add'),
                onPressed: _busy
                    ? null
                    : () async {
                        final name = await _askName('New branch');
                        if (name == null || !mounted) return;
                        await _run(
                          () =>
                              AppScope.of(context).teamAdmin
                                  .createBranch(_org, name),
                          'Branch added.',
                        );
                      },
                icon: const Icon(Icons.add),
                label: const Text('Add a branch'),
              ),
            ),
            if (active.isNotEmpty || _list.pinned.isNotEmpty) ...[
              const SizedBox(height: Space.x5),
              const SectionHeading('Who works where'),
              const SizedBox(height: Space.x3),
              for (final m in _members)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: SearchableSelectField<String>(
                    key: ValueKey(
                      'branch-of-${m.userId}-${_list.pinned[m.userId]}',
                    ),
                    label: '${m.name} (${m.roleLabel})',
                    anyLabel: 'The whole organisation',
                    enabled: !_busy,
                    options: [
                      for (final b in _list.branches)
                        if (b.active || _list.pinned[m.userId] == b.id)
                          SelectOption(b.id, b.name),
                    ],
                    value: _list.pinned[m.userId],
                    onChanged: (branch) => _run(
                      () =>
                          AppScope.of(context).teamAdmin
                              .pin(_org, m.userId, branch),
                      branch == null
                          ? '${m.name} sees the whole organisation.'
                          : '${m.name} is pinned to '
                                '${_list.branches.firstWhere((b) => b.id == branch).name}.',
                    ),
                  ),
                ),
            ],
            const SizedBox(height: Space.x4),
            Text(
              'To tie a listing to a branch, open the listing on the website.',
              style: text.bodySmall,
            ),
            const WebsiteLink(
              'Open your listings on the website',
              '/agent/listings',
              key: Key('branch-listings-web'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Applications to join the organisation.
class JoinRequestsScreen extends StatefulWidget {
  const JoinRequestsScreen({super.key, required this.organisationId});

  final String organisationId;

  @override
  State<JoinRequestsScreen> createState() => _JoinRequestsScreenState();
}

class _JoinRequestsScreenState extends State<JoinRequestsScreen> {
  Future<List<JoinRequest>>? _load;
  bool _busy = false;
  ({String message, bool ok})? _note;

  String get _org => widget.organisationId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= AppScope.of(context).teamAdmin.joinRequests(_org);
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: done, ok: true);
        _load = AppScope.of(context).teamAdmin.joinRequests(_org);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  Future<void> _approve(JoinRequest j) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Let ${j.name} join?'),
        content: Text(
          '${j.name} joins as ${j.roleLabel} and is told by email.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('join-approve-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _run(
      () => AppScope.of(context).teamAdmin.approve(_org, j.id),
      '${j.name} is on the team.',
    );
  }

  Future<void> _decline(JoinRequest j) async {
    final reason = TextEditingController();
    String? error;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Decline ${j.name}?'),
          content: TextField(
            key: const Key('join-decline-reason'),
            controller: reason,
            maxLength: 500,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: 'Reason',
              helperText: 'Emailed to the applicant.',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('join-decline-confirm'),
              onPressed: () => reason.text.trim().length < 5
                  ? setLocal(
                      () => error = 'Give a reason of at least 5 characters.',
                    )
                  : Navigator.pop(context, true),
              child: const Text('Decline'),
            ),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    await _run(
      () => AppScope.of(context).teamAdmin.decline(_org, j.id, reason.text),
      'Declined. ${j.name} is told why by email.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Join requests')),
      body: AsyncView<List<JoinRequest>>(
        future: _load!,
        onRetry: () => setState(() {
          _load = AppScope.of(context).teamAdmin.joinRequests(_org);
        }),
        builder: (context, items) => ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            Text(
              'People who applied to join your organisation. Their '
              'documents are checked by our team; you decide whether they '
              'join.',
              style: text.bodyMedium,
            ),
            if (_note case final note?) ...[
              const SizedBox(height: Space.x3),
              Semantics(
                liveRegion: true,
                child: Text(
                  note.message,
                  key: const Key('join-note'),
                  style: text.bodyLarge?.copyWith(
                    color: note.ok ? null : Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: Space.x3),
            if (items.isEmpty)
              Text(
                'Nobody has applied to join.',
                key: const Key('join-empty'),
                style: text.bodyLarge,
              ),
            for (final j in items)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: BrandCard(
                  key: Key('join-${j.id}'),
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
                            Text(j.name, style: text.titleMedium),
                            AppBadge(
                              j.statusLabel.isEmpty ? j.status : j.statusLabel,
                              tone: j.status == 'APPROVED'
                                  ? BadgeTone.success
                                  : BadgeTone.neutral,
                            ),
                          ],
                        ),
                        Text(
                          [
                            j.roleLabel,
                            ?j.jobTitle,
                            j.emailMasked,
                            '${j.documents} '
                                '${j.documents == 1 ? 'document' : 'documents'}',
                            if (j.submittedAt != null)
                              'applied ${formatWhen(j.submittedAt)}',
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: text.bodyMedium,
                        ),
                        if (j.decisionReason != null)
                          Text(
                            'Reason: ${j.decisionReason}',
                            style: text.bodyMedium,
                          ),
                        if (j.canDecide)
                          Wrap(
                            spacing: Space.x2,
                            children: [
                              FilledButton.tonal(
                                key: Key('join-approve-${j.id}'),
                                onPressed: _busy ? null : () => _approve(j),
                                child: const Text('Approve'),
                              ),
                              TextButton(
                                key: Key('join-decline-${j.id}'),
                                onPressed: _busy ? null : () => _decline(j),
                                child: const Text('Decline'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Who changed what on the team: members, invitations, join requests.
class TeamAuditScreen extends StatefulWidget {
  const TeamAuditScreen({super.key, required this.organisationId});

  final String organisationId;

  @override
  State<TeamAuditScreen> createState() => _TeamAuditScreenState();
}

class _TeamAuditScreenState extends State<TeamAuditScreen> {
  Future<void>? _load;
  final _items = <TeamAuditEvent>[];
  int _page = 0;
  int _pages = 1;
  bool _more = false;

  Future<void> _next() async {
    final page = await AppScope.of(context).teamAdmin
        .audit(widget.organisationId, _page + 1);
    _items.addAll(page.items);
    _page = page.page;
    _pages = page.pages;
    if (mounted) setState(() => _more = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _next();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Activity log')),
      body: AsyncView<void>(
        future: _load!,
        onRetry: () => setState(() {
          _load = _next();
        }),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            Text(
              'Changes to the team, newest first. Nothing here can be '
              'edited or removed.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Space.x3),
            if (_items.isEmpty)
              Text(
                'Nothing has been recorded yet.',
                key: const Key('audit-empty'),
                style: text.bodyLarge,
              ),
            for (final e in _items)
              Padding(
                key: Key('audit-${e.id}'),
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.target.isEmpty ? e.action : '${e.action}: ${e.target}',
                      style: text.titleSmall,
                    ),
                    Text(
                      [
                        if (e.actor.isNotEmpty) 'by ${e.actor}',
                        formatWhen(e.at),
                      ].join(' · '),
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            if (_page < _pages)
              OutlinedButton(
                key: const Key('audit-more'),
                onPressed: _more
                    ? null
                    : () {
                        setState(() => _more = true);
                        _next().catchError((Object _) {
                          if (mounted) setState(() => _more = false);
                        });
                      },
                child: Text(_more ? 'Loading…' : 'Show more'),
              ),
          ],
        ),
      ),
    );
  }
}
