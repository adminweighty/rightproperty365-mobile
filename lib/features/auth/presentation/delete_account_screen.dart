import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/website_link.dart';

import '../../../app/app_scope.dart';
import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../data/deletion_request.dart';
import 'auth_screens.dart' show FailureBox;

/// Account → Settings → Account Management.
class AccountManagementScreen extends StatelessWidget {
  const AccountManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Account Management')),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          ListTile(
            key: const Key('open-account-security'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.lock_outline),
            title: const Text('Password, email and devices'),
            subtitle: const Text(
              'Change your password or email, and sign out other devices',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.accountSecurity),
          ),
          ListTile(
            key: const Key('open-time-zone'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: const Text('Time zone'),
            subtitle: const Text('Which clock messages and history show in'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.timeZone),
          ),
          ListTile(
            key: const Key('open-data-export'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.download_outlined),
            title: const Text('Download your data'),
            subtitle: const Text(
              'A copy of what RightProperty365 holds about you',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.dataExport),
          ),
          const SizedBox(height: Space.x2),
          Text(
            'Your name is changed on the website for now.',
            style: text.bodyMedium,
          ),
          const WebsiteLink(
            'Change your name on the website',
            '/account',
            key: Key('account-name-web'),
          ),
          const SizedBox(height: Space.x6),
          ListTile(
            key: const Key('open-delete-account'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_forever_outlined, color: c.danger),
            title: Text('Delete Account', style: TextStyle(color: c.danger)),
            subtitle: const Text(
              'Permanently delete your RightProperty365 account',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.deleteAccount),
          ),
        ],
      ),
    );
  }
}

/// Deleting the account: what it does, the password again, and an explicit
/// confirmation (DELETE /v1/me).
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _password = TextEditingController();
  bool _understood = false;
  bool _busy = false;
  bool _hidden = true;
  ApiFailure? _failure;

  // The tracked request (API 0.73.0): for someone who cannot delete the
  // account themself, and the list of what is kept.
  final _note = TextEditingController();
  DeletionRequests? _requests;
  DeletionRequest? _request;
  List<String> _retained = const [];
  bool _asking = false;
  bool _requestBusy = false;
  String? _requestProblem;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requests != null) return;
    _requests = DeletionRequests(AppScope.of(context).api);
    _readRequest();
  }

  Future<void> _readRequest() async {
    try {
      final state = await _requests!.read();
      if (!mounted) return;
      setState(() {
        _request = state.request;
        _retained = state.retained;
      });
    } on ApiFailure {
      // An older server: the page stands as it was.
    }
  }

  Future<void> _ask() async {
    setState(() {
      _requestBusy = true;
      _requestProblem = null;
    });
    try {
      final request = await _requests!.ask(_note.text);
      if (!mounted) return;
      setState(() {
        _request = request;
        _asking = false;
        _failure = null;
        _note.clear();
      });
    } on ApiFailure catch (failure) {
      if (failure.code == 'DELETION_REQUEST_OPEN') {
        await _readRequest();
        if (mounted) setState(() => _asking = false);
      } else if (mounted) {
        setState(
          () => _requestProblem = switch (failure.code) {
            'ADMIN_ACCOUNT_CANNOT_SELF_DELETE' =>
              'An account with a platform role cannot be deleted here. Ask '
                  'a Super Administrator.',
            _ when failure.isNetwork =>
              'We could not reach the service. Check your connection and '
                  'try again.',
            _ => failure.fields['note'] ?? failure.message,
          },
        );
      }
    } finally {
      if (mounted) setState(() => _requestBusy = false);
    }
  }

  Future<void> _withdraw() async {
    setState(() {
      _requestBusy = true;
      _requestProblem = null;
    });
    try {
      await _requests!.withdraw();
    } on ApiFailure catch (failure) {
      // Gone or already moved on: what the server has now is shown.
      if (failure.status != 404 && failure.status != 409 && mounted) {
        setState(
          () => _requestProblem = failure.isNetwork
              ? 'We could not reach the service. Check your connection and '
                    'try again.'
              : failure.message,
        );
      }
    }
    await _readRequest();
    if (mounted) setState(() => _requestBusy = false);
  }

  @override
  void dispose() {
    _password.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    final services = AppScope.of(context);
    try {
      final done = await services.auth.deleteAccount(_password.text);
      final reference = done.reference;
      // Nothing about the account stays on this phone either.
      await services.activity.clearAll();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Your account is deleted'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'You have been signed out on every device. We sent a last '
                'email to the address the account had.',
              ),
              if (reference != null) ...[
                const SizedBox(height: Space.x3),
                const Text('Keep this reference. It is the record of it:'),
                SelectableText(
                  reference,
                  key: const Key('deleted-reference'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ],
          ),
          actions: [
            if (reference != null)
              TextButton(
                key: const Key('deleted-status-web'),
                onPressed: () => services.openLink(
                  websiteUri(deletionStatusPath(reference)),
                ),
                child: const Text('See what is kept'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (mounted) context.go(Routes.home);
    } on ApiFailure catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// For someone who cannot delete the account themself: the only owner
  /// of an organisation with members, or an account with no password.
  List<Widget> _requestPart(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final request = _request;
    final problem = _requestProblem;
    return [
      if (request != null)
        Container(
          key: const Key('deletion-request'),
          padding: const EdgeInsets.all(Space.x3),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your request to delete this account: '
                '${request.statusLabel}',
                style: text.titleMedium,
              ),
              SelectableText(request.reference, style: text.bodyLarge),
              if (request.status == 'REJECTED' &&
                  (request.rejectionReason ?? '').isNotEmpty)
                Text(request.rejectionReason!, style: text.bodyMedium),
              if (request.open)
                Text(
                  'Our team checks it is you and then deletes the account. '
                  'You can withdraw the request until then.',
                  style: text.bodyMedium,
                ),
              Wrap(
                spacing: Space.x2,
                children: [
                  WebsiteLink(
                    'Follow it on the website',
                    deletionStatusPath(request.reference),
                    key: const Key('deletion-request-web'),
                  ),
                  if (request.open)
                    TextButton(
                      key: const Key('deletion-request-withdraw'),
                      onPressed: _requestBusy ? null : _withdraw,
                      child: const Text('Withdraw the request'),
                    ),
                ],
              ),
            ],
          ),
        ),
      if (request == null || !request.open) ...[
        if (!_asking && _failure?.code != 'SOLE_OWNER')
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const Key('deletion-ask-open'),
              onPressed: () => setState(() => _asking = true),
              child: const Text('Cannot delete it yourself? Ask us to'),
            ),
          )
        else ...[
          Text('Ask us to delete my account', style: text.titleMedium),
          const SizedBox(height: Space.x1),
          Text(
            'For when you cannot delete it here: you are the only owner of '
            'an organisation that still has members, or the account has no '
            'password. Our team checks it is you first.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x2),
          TextField(
            key: const Key('deletion-ask-note'),
            controller: _note,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Anything we should know (optional)',
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: const Key('deletion-ask'),
              onPressed: _requestBusy ? null : _ask,
              child: Text(
                _requestBusy ? 'Sending…' : 'Ask us to delete my account',
              ),
            ),
          ),
        ],
      ],
      if (problem != null)
        Semantics(
          liveRegion: true,
          child: Text(
            problem,
            key: const Key('deletion-request-problem'),
            style: text.bodyMedium?.copyWith(color: c.danger),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final ready = _understood && _password.text.isNotEmpty && !_busy;

    Widget point(String value) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(child: Text('•  ')),
          Expanded(child: Text(value, style: text.bodyLarge)),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Delete Account')),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          Semantics(
            header: true,
            child: Text(
              'Deleting your account cannot be undone',
              style: text.headlineSmall,
            ),
          ),
          const SizedBox(height: Space.x3),
          Text('When you delete it:', style: text.titleMedium),
          const SizedBox(height: Space.x2),
          point(
            'Your name, email address and phone number are removed, and you can never sign in to it again.',
          ),
          point('You are signed out everywhere.'),
          point(
            'You leave every agency or organisation; your open enquiries and appointments go back to it.',
          ),
          point('Listings you own yourself are withdrawn.'),
          point(
            'Your pending and active subscriptions are cancelled. No refund is recorded here.',
          ),
          point('Your saved signature and stamp are deleted.'),
          const SizedBox(height: Space.x2),
          if (_retained.isEmpty)
            Text(
              'Kept, as the law and the other people involved require: signed agreements and '
              'leases, the audit trail, and enquiries you sent, which stay with the people you sent '
              'them to.',
              style: text.bodyMedium?.copyWith(color: c.muted),
            )
          else ...[
            Text('What is kept, and why:', style: text.titleMedium),
            const SizedBox(height: Space.x2),
            KeyedSubtree(
              key: const Key('delete-retained'),
              child: Column(children: [for (final r in _retained) point(r)]),
            ),
          ],
          TextButton.icon(
            key: const Key('delete-open-data-export'),
            onPressed: () => context.push(Routes.dataExport),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Download a copy of your data first'),
          ),
          const SizedBox(height: Space.x5),
          TextField(
            key: const Key('delete-password'),
            controller: _password,
            obscureText: _hidden,
            autofillHints: const [AutofillHints.password],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Your password',
              helperText: 'To prove it is you',
              errorText: _failure?.fields['password'],
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Show password' : 'Hide password',
                icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
            ),
          ),
          const SizedBox(height: Space.x2),
          CheckboxListTile(
            key: const Key('delete-understood'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _understood,
            onChanged: (v) => setState(() => _understood = v ?? false),
            title: const Text(
              'I understand my account will be deleted for good',
            ),
          ),
          if (_failure != null && _failure!.fields.isEmpty) ...[
            const SizedBox(height: Space.x2),
            FailureBox(_failure!),
          ],
          const SizedBox(height: Space.x4),
          FilledButton(
            key: const Key('delete-account'),
            style: FilledButton.styleFrom(
              backgroundColor: c.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: ready ? _delete : null,
            child: Text(_busy ? 'Deleting…' : 'Delete my account'),
          ),
          const SizedBox(height: Space.x5),
          ..._requestPart(context),
        ],
      ),
    );
  }
}
