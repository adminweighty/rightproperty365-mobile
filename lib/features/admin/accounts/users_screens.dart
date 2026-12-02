import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show countryName, titleFromCode;
import '../admin_links.dart';
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'users_data.dart';

const _statusChoices = [
  SelectOption<String>('ACTIVE', 'Active'),
  SelectOption<String>('SUSPENDED', 'Suspended'),
  SelectOption<String>('DELETED', 'Deleted'),
];

const UserFilters _noFilters = (q: '', role: null, status: null, market: null);

/// Everyone who has an account, newest first, with filters.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  UserFilters _filters = _noFilters;
  int _version = 0;
  List<Country> _countries = const [];
  AccountLabels _labels = const AccountLabels();
  bool _started = false;
  final _list = GlobalKey<PagedListState<AdminUserSummary>>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.userRead)) _loadChoices();
  }

  Future<void> _loadChoices() async {
    final api = adminApi(context);
    final countries = await adminCountries(api);
    final labels = await UsersAdmin(api).labels();
    if (!mounted) return;
    setState(() {
      _countries = countries;
      _labels = labels;
    });
  }

  bool get _filtered => _filters != _noFilters;

  void _set({String? q, String? role, String? status, String? market}) =>
      setState(() {
        _filters = (
          q: q ?? _filters.q,
          role: role == '' ? null : (role ?? _filters.role),
          status: status == '' ? null : (status ?? _filters.status),
          market: market == '' ? null : (market ?? _filters.market),
        );
      });

  void _clear() => setState(() {
    _filters = _noFilters;
    _version++;
  });

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.userRead)) {
      return const AdminPageFrame(
        title: 'Accounts',
        children: [
          RoleNoAccess(what: 'the accounts', roles: AdminRoles.userRead),
        ],
      );
    }
    final roleOptions = [
      for (final e in _labels.roles.entries)
        SelectOption(e.key, e.value, group: 'Account roles'),
      for (final e in platformRoleLabels.entries)
        SelectOption(e.key, e.value, group: 'Administrator roles'),
    ];
    return AdminPageFrame(
      title: 'Accounts',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Accounts',
          'Everyone who has an account, newest first. Administrators are '
              'listed too.',
        ),
        Semantics(
          container: true,
          label: 'Find accounts',
          child: Column(
            key: ValueKey('filters-$_version'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SearchBox(
                label: 'Name or email',
                maxLength: 200,
                onSearch: (q) => _set(q: q),
              ),
              SearchableSelectField<String>(
                key: const Key('user-role'),
                label: 'Role',
                anyLabel: 'Any role',
                options: roleOptions,
                value: _filters.role,
                onChanged: (v) => _set(role: v ?? ''),
              ),
              const SizedBox(height: Space.x3),
              SearchableSelectField<String>(
                key: const Key('user-status'),
                label: 'Status',
                anyLabel: 'Any status',
                options: _statusChoices,
                value: _filters.status,
                onChanged: (v) => _set(status: v ?? ''),
              ),
              const SizedBox(height: Space.x3),
              SearchableSelectField<String>(
                key: const Key('user-market'),
                label: 'Country',
                anyLabel: 'Every country',
                options: countryOptions(_countries),
                value: _filters.market,
                onChanged: (v) => _set(market: v ?? ''),
              ),
              const SizedBox(height: Space.x4),
            ],
          ),
        ),
        PagedList<AdminUserSummary>(
          key: _list,
          filters: _filters,
          load: (page) =>
              UsersAdmin(adminApi(context)).list(_filters, page: page),
          loadingLabel: 'Loading the accounts',
          noun: ('account', 'accounts'),
          pagesLabel: 'Accounts',
          empty: _filtered
              ? EmptyBlock(
                  'No accounts match those filters',
                  actionLabel: 'Clear filters',
                  onAction: _clear,
                )
              : const EmptyBlock('No accounts yet'),
          itemBuilder: (context, u) => _UserRow(
            user: u,
            labels: _labels,
            onOpen: () async {
              await openAdminUser(context, u.id);
              _list.currentState?.reload();
            },
          ),
        ),
      ],
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.labels,
    required this.onOpen,
  });

  final AdminUserSummary user;
  final AccountLabels labels;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusTone) = accountStatus(user.status);
    final countries = user.marketCodes.isEmpty
        ? 'No organisation'
        : user.marketCodes.map(countryName).join(', ');
    final signedIn = user.lastSignInAt == null
        ? 'Never signed in'
        : 'Last signed in ${formatWhen(user.lastSignInAt)}';
    return AdminRow(
      key: Key('user-${user.id}'),
      onTap: onOpen,
      title: user.name,
      badges: [
        ToneBadge(statusLabel, tone: statusTone),
        if (!user.emailVerified && user.status != 'DELETED')
          const ToneBadge('Email not confirmed', tone: Tone.warning),
        for (final r in user.platformRoles)
          ToneBadge(roleName(r), tone: Tone.accent),
        for (final r in user.accountRoles)
          ToneBadge(labels.role(r), tone: Tone.primary),
      ],
      lines: [
        Text(user.email),
        MetaText(
          '$countries · Joined ${formatDay(user.createdAt)} · $signedIn',
        ),
      ],
    );
  }
}

/// One account: details, actions, two-step sign-in, roles, listings,
/// organisations, packages, subscriptions and recent administrator actions.
class AdminUserScreen extends StatefulWidget {
  const AdminUserScreen({super.key, required this.userId});

  final String userId;

  @override
  State<AdminUserScreen> createState() => _AdminUserScreenState();
}

class _AdminUserScreenState extends State<AdminUserScreen> {
  AdminUserDetail? _detail;
  Object? _error;
  AccountLabels _labels = const AccountLabels();
  Outcome? _outcome;
  bool _started = false;

  UsersAdmin get _repo => UsersAdmin(adminApi(context));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!adminMay(context, AdminRoles.userRead)) return;
    if (!uuidPattern.hasMatch(widget.userId)) {
      _error = const ApiFailure(
        status: 404,
        code: 'USER_NOT_FOUND',
        message: 'We could not find that account.',
      );
      return;
    }
    _load();
    _repo.labels().then((l) {
      if (mounted) setState(() => _labels = l);
    });
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final detail = await _repo.detail(widget.userId);
      if (mounted) setState(() => _detail = detail);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _show(Outcome outcome) {
    if (mounted) setState(() => _outcome = outcome);
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.userRead)) {
      return const AdminPageFrame(
        title: 'Account',
        children: [
          RoleNoAccess(what: 'the accounts', roles: AdminRoles.userRead),
        ],
      );
    }
    final error = _error;
    final detail = _detail;
    if (error is ApiFailure && error.status == 404) {
      return AdminPageFrame(
        title: 'Account',
        children: [
          EmptyBlock(
            'We could not find that account',
            actionLabel: 'Back to accounts',
            onAction: () => Navigator.of(context).maybePop(),
          ),
        ],
      );
    }
    if (detail == null) {
      return AdminPageFrame(
        title: 'Account',
        children: [
          if (error != null)
            LoadError(error, onRetry: _load)
          else
            const LoadingBlock('Loading the account'),
        ],
      );
    }
    final u = detail.user;
    final self = adminUserOf(context)?.id == u.id;
    final superAdmin = adminMay(context, const [PlatformRole.superAdmin]);
    final (statusLabel, statusTone) = accountStatus(u.status);
    final outcome = _outcome;
    return AdminPageFrame(
      title: 'Account',
      onRefresh: _load,
      children: [
        Wrap(
          spacing: Space.x1,
          runSpacing: Space.x1,
          children: [
            ToneBadge(statusLabel, tone: statusTone),
            if (u.status != 'DELETED')
              u.emailVerified
                  ? const ToneBadge('Email confirmed', tone: Tone.success)
                  : const ToneBadge('Email not confirmed', tone: Tone.warning),
            if (self) const ToneBadge('Your account', tone: Tone.info),
          ],
        ),
        const SizedBox(height: Space.x2),
        Semantics(
          header: true,
          child: Text(u.name, style: Theme.of(context).textTheme.headlineSmall),
        ),
        Text(u.email),
        const SizedBox(height: Space.x4),
        if (outcome != null) ...[
          Notice(
            outcome.message,
            key: const Key('user-notice'),
            tone: outcome.tone,
            detail: outcome.detail,
          ),
          const SizedBox(height: Space.x4),
        ],
        AdminSection(
          title: 'Details',
          children: [
            LabelValue('Joined', formatWhen(u.createdAt)),
            LabelValue(
              'Last signed in',
              u.lastSignInAt == null ? 'Never' : formatWhen(u.lastSignInAt),
            ),
            if (u.suspendedAt != null)
              LabelValue('Suspended', formatWhen(u.suspendedAt)),
            if (u.suspensionReason?.isNotEmpty ?? false)
              LabelValue('Reason for suspension', u.suspensionReason!),
            if (u.deletedAt != null)
              LabelValue('Deleted', formatWhen(u.deletedAt)),
          ],
        ),
        if (adminMay(context, AdminRoles.userManage) && u.status != 'DELETED')
          _Actions(
            user: u,
            self: self,
            superAdmin: superAdmin,
            repo: _repo,
            onDetail: (d) {
              if (mounted) setState(() => _detail = d);
            },
            onOutcome: _show,
            reload: _load,
          ),
        if (superAdmin &&
            u.platformRoles.isNotEmpty &&
            !self &&
            u.status != 'DELETED')
          _MfaCard(user: u, repo: _repo, onOutcome: _show),
        _Roles(user: u, labels: _labels),
        _Listings(user: u),
        _Organisations(user: u, labels: _labels),
        if (adminMay(context, AdminRoles.package)) _Packages(user: u),
        _Subscriptions(subscriptions: detail.subscriptions),
        _Audit(events: detail.audit, userId: u.id),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.user,
    required this.self,
    required this.superAdmin,
    required this.repo,
    required this.onDetail,
    required this.onOutcome,
    required this.reload,
  });

  final AdminUser user;
  final bool self;
  final bool superAdmin;
  final UsersAdmin repo;
  final ValueChanged<AdminUserDetail> onDetail;
  final ValueChanged<Outcome> onOutcome;
  final Future<void> Function() reload;

  /// The problem to show in the dialog, or null when the failure was
  /// handled on the page (the dialog then closes).
  DialogProblem? _problem(ApiFailure f, String field, String label) {
    if (f.code == 'USER_STATE_CONFLICT') {
      onOutcome(
        warned(
          'The account has changed since this page loaded. It has been '
          'loaded again.',
        ),
      );
      reload();
      return null;
    }
    if (f.code == 'USER_NOT_FOUND') {
      onOutcome(warned('We could not find that account.'));
      reload();
      return null;
    }
    final fieldMessage = f.fields[field];
    if (fieldMessage != null) {
      return DialogProblem('$label $fieldMessage.', field: 'reason');
    }
    return DialogProblem(accountActionMessages[f.code] ?? f.message);
  }

  Future<void> _suspend(BuildContext context) => showReasonDialog(
    context,
    title: 'Suspend this account?',
    body:
        'Every session of ${user.name} ends at once and they cannot sign in. '
        'Nothing is unpublished: listings they own directly leave public '
        'search while the account is suspended, and come back when it is '
        'reactivated. Listings of an organisation stay public. The reason is '
        'emailed to them.',
    confirmLabel: 'Suspend the account',
    busyLabel: 'Suspending…',
    danger: true,
    reasonLabel: 'Reason',
    reasonHint: 'Emailed to the person and kept in the audit log.',
    emptyReason: 'Write the reason for the suspension.',
    onConfirm: (input) async {
      try {
        onDetail(await repo.suspend(user.id, input.reason));
        onOutcome(
          done(
            'The account is suspended. Its sessions have ended and the '
            'person has been emailed the reason.',
          ),
        );
        return null;
      } on ApiFailure catch (f) {
        return _problem(f, 'reason', 'Reason');
      }
    },
  );

  Future<void> _reactivate(BuildContext context) => showReasonDialog(
    context,
    title: 'Reactivate this account?',
    body:
        '${user.name} can sign in again, and their own published listings '
        'are public again.',
    confirmLabel: 'Reactivate the account',
    busyLabel: 'Reactivating…',
    reasonLabel: 'Note',
    reasonHint: 'Kept in the audit log.',
    reasonRequired: false,
    reasonMin: 0,
    onConfirm: (input) async {
      try {
        onDetail(await repo.reactivate(user.id, input.reason));
        onOutcome(
          done(
            'The account is active again. The person can sign in and has '
            'been emailed.',
          ),
        );
        return null;
      } on ApiFailure catch (f) {
        return _problem(f, 'note', 'Note');
      }
    },
  );

  Future<void> _delete(BuildContext context) => showReasonDialog(
    context,
    title: 'Delete this account?',
    body:
        'This cannot be undone. The account is anonymised and can never sign '
        'in again:',
    bullets: const [
      'the name and email address are replaced, and the phone number and '
          'password are removed;',
      'every session ends;',
      'they leave every organisation, and their open requests and '
          'appointments go back to it;',
      'listings they own directly are withdrawn, and they stop being the '
          'agent of others;',
      'their agent profile is hidden and their saved signature is deleted;',
      'their own subscriptions are cancelled, with no refund recorded.',
    ],
    after:
        'Kept as they are: audit records, signed agreements, leases, and the '
        'requests and enquiries they sent. A last email goes to the address '
        'the account had.',
    confirmLabel: 'Delete the account',
    busyLabel: 'Deleting…',
    danger: true,
    typeToConfirm: user.email,
    typeMismatch: "Type the account's email address exactly as shown.",
    reasonLabel: 'Reason',
    reasonHint: 'Kept in the audit log.',
    emptyReason: 'Write the reason for the deletion.',
    onConfirm: (input) async {
      try {
        final result = await repo.delete(user.id, input.reason);
        onOutcome(
          done(
            'The account was deleted and anonymised.',
            detail: result.summary,
          ),
        );
        reload();
        return null;
      } on ApiFailure catch (f) {
        if (f.code == 'SOLE_OWNER') {
          onOutcome(
            failed(
              'This account cannot be deleted yet',
              detail:
                  '${f.message} Make another member an owner of each '
                  'organisation, or remove its other members, then try '
                  'again. Nothing was changed.',
            ),
          );
          return null;
        }
        return _problem(f, 'reason', 'Reason');
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final protected = user.platformRoles.isNotEmpty && !superAdmin;
    return AdminSection(
      title: 'Actions',
      children: [
        if (self)
          const Text(
            'You cannot suspend, reactivate or delete your own account.',
          )
        else if (protected)
          const Text(
            'This account holds an administrator role. Only a Super '
            'Administrator can suspend, reactivate or delete it.',
          )
        else ...[
          const Text(
            'The person is emailed after each of these. Every action is kept '
            'in the audit log.',
          ),
          const SizedBox(height: Space.x3),
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              if (user.status == 'ACTIVE')
                OutlinedButton(
                  key: const Key('user-suspend'),
                  onPressed: () => _suspend(context),
                  child: const Text('Suspend the account'),
                ),
              if (user.status == 'SUSPENDED')
                FilledButton(
                  key: const Key('user-reactivate'),
                  onPressed: () => _reactivate(context),
                  child: const Text('Reactivate the account'),
                ),
              DangerButton(
                key: const Key('user-delete'),
                label: 'Delete the account',
                onPressed: () => _delete(context),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _MfaCard extends StatefulWidget {
  const _MfaCard({
    required this.user,
    required this.repo,
    required this.onOutcome,
  });

  final AdminUser user;
  final UsersAdmin repo;
  final ValueChanged<Outcome> onOutcome;

  @override
  State<_MfaCard> createState() => _MfaCardState();
}

class _MfaCardState extends State<_MfaCard> {
  UserMfaStatus? _status;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _status = null;
    });
    try {
      final status = await widget.repo.mfa(widget.user.id);
      if (mounted) setState(() => _status = status);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _reset() => showReasonDialog(
    context,
    title: 'Reset two-step sign-in for ${widget.user.name}?',
    body:
        'Their authenticator app and recovery codes stop working and every '
        'session of theirs ends now. At their next sign-in they set up an '
        'authenticator app again. This cannot be undone.',
    confirmLabel: 'Reset MFA',
    busyLabel: 'Resetting…',
    danger: true,
    reasonLabel: 'Reason',
    reasonHint: 'How you checked who asked. Kept in the audit log.',
    emptyReason: 'Write the reason for the reset.',
    onConfirm: (input) async {
      try {
        final status = await widget.repo.resetMfa(widget.user.id, input.reason);
        if (mounted) setState(() => _status = status);
        widget.onOutcome(
          done(
            'Two-step sign-in was reset. Every session of ${widget.user.name} '
            'has ended and they have been emailed. They set it up again at '
            'their next sign-in.',
          ),
        );
        return null;
      } on ApiFailure catch (f) {
        if (f.code == 'MFA_NOT_ENROLLED') {
          widget.onOutcome(
            warned(
              'There was nothing to reset: no authenticator app is set up '
              'for this account.',
            ),
          );
          _load();
          return null;
        }
        final field = f.fields['reason'];
        if (field != null) return DialogProblem(field, field: 'reason');
        return DialogProblem(f.message);
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final since = status?.createdAt == null
        ? ''
        : 'Since ${formatWhen(status!.createdAt)} · ';
    return AdminSection(
      key: const Key('user-mfa'),
      title: 'Two-step sign-in',
      children: [
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (status == null)
          const LoadingBlock('Loading two-step sign-in')
        else if (status.enrolled) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: ToneBadge('Authenticator app set up', tone: Tone.success),
          ),
          const SizedBox(height: Space.x2),
          Text('$since${status.recoveryCodesRemaining} recovery codes left'),
          const SizedBox(height: Space.x2),
          const Text(
            'Reset it only after checking who is asking, for example by a '
            'call to a number you already know. Their authenticator app and '
            'recovery codes stop working, every session of theirs ends, and '
            'they are emailed.',
          ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: DangerButton(
              key: const Key('user-mfa-reset'),
              label: 'Reset MFA',
              onPressed: _reset,
            ),
          ),
        ] else ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: ToneBadge('Not set up', tone: Tone.warning),
          ),
          const SizedBox(height: Space.x2),
          const Text('There is nothing to reset.'),
        ],
      ],
    );
  }
}

class _Roles extends StatelessWidget {
  const _Roles({required this.user, required this.labels});

  final AdminUser user;
  final AccountLabels labels;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AdminSection(
      title: 'Roles',
      children: [
        Text('Account roles', style: text.titleSmall),
        const SizedBox(height: Space.x2),
        if (user.accountRoles.isEmpty) const Text('No roles chosen.'),
        for (final r in user.accountRoles)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x2),
            child: Wrap(
              spacing: Space.x2,
              runSpacing: Space.x1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(labels.role(r.role)),
                ToneBadge(
                  titleFromCode(r.status),
                  tone: switch (r.status) {
                    'ACTIVE' => Tone.success,
                    'REJECTED' => Tone.danger,
                    _ => Tone.warning,
                  },
                ),
                if (r.onboarding case final onboarding?)
                  ToneBadge(
                    'Application: ${onboardingStatus(onboarding).$1}',
                    tone: onboardingStatus(onboarding).$2,
                  ),
              ],
            ),
          ),
        if (user.platformRoles.isNotEmpty) ...[
          const SizedBox(height: Space.x2),
          Text('Administrator roles', style: text.titleSmall),
          const SizedBox(height: Space.x2),
          for (final r in user.platformRoles)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x2),
              child: Wrap(
                spacing: Space.x2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(roleName(r.role)),
                  ToneBadge(r.market ?? 'All markets', tone: Tone.accent),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Listings extends StatelessWidget {
  const _Listings({required this.user});
  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final counts = [
      for (final e in user.listingCounts.entries)
        if (e.value > 0) e,
    ];
    return AdminSection(
      title: 'Listings',
      children: [
        Text('${user.listingsTotal}', style: text.displaySmall),
        const Text('owned directly or assigned as agent'),
        if (counts.isNotEmpty) ...[
          const SizedBox(height: Space.x3),
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              for (final e in counts)
                Container(
                  padding: const EdgeInsets.all(Space.x3),
                  decoration: BoxDecoration(
                    color: context.colors.sunken,
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(titleFromCode(e.key), style: text.labelMedium),
                        Text('${e.value}', style: text.titleLarge),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Organisations extends StatelessWidget {
  const _Organisations({required this.user, required this.labels});
  final AdminUser user;
  final AccountLabels labels;

  @override
  Widget build(BuildContext context) => AdminSection(
    title: 'Organisations',
    children: [
      if (user.memberships.isEmpty)
        const Text('Not a member of any organisation.'),
      for (final m in user.memberships)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m.organisationName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              MetaText('${labels.kind(m.organisationKind)} · ${m.marketCode}'),
              const SizedBox(height: Space.x1),
              Wrap(
                spacing: Space.x1,
                runSpacing: Space.x1,
                children: [
                  ToneBadge(
                    m.roleLabel.isNotEmpty
                        ? m.roleLabel
                        : titleFromCode(m.role),
                    tone: Tone.primary,
                  ),
                  ToneBadge(
                    titleFromCode(m.status),
                    tone: m.status == 'ACTIVE' ? Tone.success : Tone.neutral,
                  ),
                ],
              ),
            ],
          ),
        ),
    ],
  );
}

class _Packages extends StatelessWidget {
  const _Packages({required this.user});
  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final organisations = <String, Membership>{
      for (final m in user.memberships) m.organisationId: m,
    }.values.toList();
    Widget row(String label, String key, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: Space.x2),
          OutlinedButton(
            key: Key(key),
            onPressed: onTap,
            child: const Text('Package'),
          ),
        ],
      ),
    );
    return AdminSection(
      key: const Key('user-packages'),
      title: 'Listing packages',
      children: [
        const Text(
          'A package limits how many listings an account has live at once in '
          'a country. Open an account to see its usage, its history and to '
          'assign a package.',
        ),
        const SizedBox(height: Space.x3),
        if (!user.isDirectOwner && organisations.isEmpty)
          const Text(
            'This account does not list property, so no package applies to '
            'it.',
          ),
        if (user.isDirectOwner)
          row(
            'Their own listings (direct owner)',
            'package-user',
            () => openAdminAccountPackage(
              context,
              id: user.id,
              organisation: false,
            ),
          ),
        for (final m in organisations)
          row(
            '${m.organisationName} (${m.marketCode})',
            'package-org-${m.organisationId}',
            () => openAdminAccountPackage(
              context,
              id: m.organisationId,
              organisation: true,
            ),
          ),
      ],
    );
  }
}

class _Subscriptions extends StatelessWidget {
  const _Subscriptions({required this.subscriptions});
  final List<AdminUserSubscription> subscriptions;

  @override
  Widget build(BuildContext context) {
    final mayOpen = adminMay(context, AdminRoles.subscriptionRead);
    return AdminSection(
      title: 'Subscriptions',
      children: [
        if (subscriptions.isEmpty)
          const Text(
            'No subscriptions for this person or the organisations they own.',
          ),
        for (final s in subscriptions)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (mayOpen)
                  LinkText(
                    '${s.planName} · ${s.invoiceNumber}',
                    key: Key('user-subscription-${s.id}'),
                    onTap: () => openAdminSubscription(context, s.id),
                  )
                else
                  Text(
                    '${s.planName} · ${s.invoiceNumber}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                MetaText(s.summary),
                const SizedBox(height: Space.x1),
                _SubscriptionBadge(s),
              ],
            ),
          ),
      ],
    );
  }
}

class _SubscriptionBadge extends StatelessWidget {
  const _SubscriptionBadge(this.s);
  final AdminUserSubscription s;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = subscriptionStatus(s.status, startsAt: s.startsAt);
    return ToneBadge(label, tone: tone);
  }
}

class _Audit extends StatelessWidget {
  const _Audit({required this.events, required this.userId});
  final List<AuditEvent> events;
  final String userId;

  static const _linked = {'USER', 'SUBSCRIPTION', 'SUBSCRIPTION_PLAN'};

  void _openTarget(BuildContext context, AuditEvent e) {
    switch (e.targetType) {
      case 'USER':
        openAdminUser(context, e.targetId);
      case 'SUBSCRIPTION':
        openAdminSubscription(context, e.targetId);
      case 'SUBSCRIPTION_PLAN':
        openAdminPlan(context, e.targetId);
    }
  }

  @override
  Widget build(BuildContext context) => AdminSection(
    title: 'Recent administrator actions',
    children: [
      if (adminMay(context, AdminRoles.audit))
        LinkText(
          'Open in the audit log',
          key: const Key('user-audit-log'),
          onTap: () =>
              openAdminAudit(context, targetType: 'USER', targetId: userId),
        ),
      if (events.isEmpty)
        const Text('No administrator has acted on this account.'),
      for (final e in events)
        Padding(
          key: Key('audit-${e.id}'),
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Space.x2,
                runSpacing: Space.x1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    e.actionLabel,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  ToneBadge(e.targetBadge),
                ],
              ),
              MetaText(
                '${formatWhen(e.at)} · by '
                '${e.actorName.isEmpty ? 'the system' : e.actorName}',
              ),
              if (uuidPattern.hasMatch(e.targetId) &&
                  e.targetId != userId &&
                  _linked.contains(e.targetType))
                LinkText(
                  e.targetLabel.isEmpty ? e.targetId : e.targetLabel,
                  key: Key('audit-target-${e.id}'),
                  onTap: () => _openTarget(context, e),
                )
              else
                Text(e.targetLabel.isEmpty ? e.targetId : e.targetLabel),
              if (e.reason.isNotEmpty) Text('Reason: ${e.reason}'),
              if (e.before != null || e.after != null)
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    key: Key('audit-changes-${e.id}'),
                    tilePadding: EdgeInsets.zero,
                    title: const Text('What changed'),
                    children: [
                      if (e.before case final before?)
                        _Changes('Before', before),
                      if (e.after case final after?) _Changes('After', after),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

class _Changes extends StatelessWidget {
  const _Changes(this.title, this.values);
  final String title;
  final Map<String, dynamic> values;

  static String _value(Object? v) => switch (v) {
    null => '–',
    final Map<String, dynamic> m => jsonEncode(m),
    final List<dynamic> l => jsonEncode(l),
    _ => '$v',
  };

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(bottom: Space.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          for (final e in values.entries)
            Text('${titleFromCode(e.key.toUpperCase())}: ${_value(e.value)}'),
        ],
      ),
    ),
  );
}
