import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/code_boxes.dart';
import '../auth/presentation/auth_screens.dart' show FailureBox;
import 'admin_auth.dart';

/// The administrator's authenticator app (API 0.40.0): its status, and
/// setting one up. On a phone the QR code cannot be scanned by the same
/// phone, so the secret is shown to type in and the `otpauth://` link opens
/// the authenticator app directly. Recovery codes are shown once.
class AdminSecurityScreen extends StatefulWidget {
  const AdminSecurityScreen({super.key});

  @override
  State<AdminSecurityScreen> createState() => _AdminSecurityScreenState();
}

class _AdminSecurityScreenState extends State<AdminSecurityScreen> {
  Future<AdminMfaStatus>? _status;
  TotpSetup? _setup;
  List<String>? _recoveryCodes;
  final _code = TextEditingController();
  bool _busy = false;
  ApiFailure? _failure;

  AdminAuthRepository get _repo => AppScope.of(context).auth.admin!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _status ??= _repo.mfaStatus();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() step) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await step();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startSetup() => _run(() async {
    final setup = await _repo.setupTotp();
    if (mounted) setState(() => _setup = setup);
  });

  Future<void> _confirm() => _run(() async {
    final codes = await _repo.confirmTotp(_code.text);
    if (!mounted) return;
    setState(() => _recoveryCodes = codes);
  });

  void _finish() {
    AppScope.of(context).auth.enrolmentDone();
    GoRouter.maybeOf(context)?.go(Routes.admin);
  }

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    const gap = SizedBox(height: Space.x4);

    Widget body;
    if (_recoveryCodes case final codes?) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Save your recovery codes', style: text.titleLarge),
          const SizedBox(height: Space.x2),
          Text(
            'If you lose this phone, each code signs you in once instead of '
            'the authenticator. They are shown only now: keep them somewhere '
            'safe, away from this phone.',
            style: text.bodyMedium?.copyWith(color: c.muted),
          ),
          gap,
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.sunken,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Space.x4),
              child: SelectableText(
                codes.join('\n'),
                key: const Key('recovery-codes'),
                style: text.titleMedium?.copyWith(
                  fontFamily: 'monospace',
                  height: 1.6,
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.x2),
          OutlinedButton.icon(
            key: const Key('copy-recovery-codes'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: codes.join('\n')));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Recovery codes copied.')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copy the codes'),
          ),
          gap,
          FilledButton(
            key: const Key('recovery-saved'),
            onPressed: _finish,
            child: const Text('I saved them: open the portal'),
          ),
        ],
      );
    } else if (_setup case final setup?) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '1. Add RightProperty365 to your authenticator',
            style: text.titleMedium,
          ),
          const SizedBox(height: Space.x2),
          FilledButton.tonalIcon(
            key: const Key('open-authenticator'),
            onPressed: () =>
                AppScope.of(context).openLink(Uri.parse(setup.uri)),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open my authenticator app'),
          ),
          const SizedBox(height: Space.x3),
          Text(
            'Or type this key into it (time-based, ${setup.digits} digits):',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x2),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  setup.grouped,
                  key: const Key('totp-secret'),
                  style: text.titleMedium?.copyWith(fontFamily: 'monospace'),
                ),
              ),
              IconButton(
                tooltip: 'Copy the key',
                icon: const Icon(Icons.copy),
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: setup.secret)),
              ),
            ],
          ),
          gap,
          Text('2. Enter the code it shows', style: text.titleMedium),
          const SizedBox(height: Space.x2),
          CodeBoxes(
            key: const Key('totp-confirm-code'),
            controller: _code,
            length: setup.digits,
            label: 'Code from your authenticator app',
            onChanged: (_) => setState(() {}),
          ),
          gap,
          FilledButton(
            key: const Key('totp-confirm'),
            onPressed: _busy || _code.text.length < setup.digits
                ? null
                : _confirm,
            child: Text(_busy ? 'Checking…' : 'Confirm'),
          ),
        ],
      );
    } else {
      body = FutureBuilder<AdminMfaStatus>(
        future: _status,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return MessageView(
              icon: Icons.cloud_off_outlined,
              title: 'We could not load your security settings',
              body: 'Check your connection and try again.',
              actionLabel: 'Try again',
              onAction: () => setState(() => _status = _repo.mfaStatus()),
            );
          }
          final status = snapshot.data!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                key: const Key('mfa-status'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  status.enrolled
                      ? Icons.verified_user
                      : Icons.gpp_maybe_outlined,
                  color: status.enrolled ? c.success : c.warning,
                ),
                title: Text(
                  status.enrolled
                      ? 'Authenticator app set up'
                      : 'No authenticator app yet',
                ),
                subtitle: Text(
                  status.enrolled
                      ? '${status.recoveryCodesRemaining} recovery codes left.'
                      : status.required
                      ? 'This server requires one before you can use the portal.'
                      : 'Recommended: it protects the portal if your password leaks.',
                ),
              ),
              if (!status.enrolled) ...[
                gap,
                FilledButton(
                  key: const Key('totp-start'),
                  onPressed: _busy ? null : _startSetup,
                  child: const Text('Set up an authenticator app'),
                ),
              ],
            ],
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Sign-in security')),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          if (auth.enrolmentRequired && _recoveryCodes == null) ...[
            Text(
              'Set up an authenticator app before using the administrator '
              'portal. It takes a minute.',
              key: const Key('enrolment-required'),
              style: text.bodyLarge,
            ),
            gap,
          ],
          body,
          if (_failure != null) ...[gap, FailureBox(_failure!)],
          if (auth.enrolmentRequired) ...[
            const SizedBox(height: Space.x6),
            TextButton(
              key: const Key('admin-sign-out'),
              onPressed: () async {
                await auth.signOut();
                if (context.mounted) {
                  GoRouter.maybeOf(context)?.go(Routes.account);
                }
              },
              child: const Text('Sign out'),
            ),
          ],
        ],
      ),
    );
  }
}
