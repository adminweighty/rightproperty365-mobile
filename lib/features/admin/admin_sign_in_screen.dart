import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/code_boxes.dart';
import '../../core/widgets/password_field.dart';
import '../auth/data/auth_models.dart';
import '../auth/presentation/auth_screens.dart' show FailureBox, emailPattern;
import 'admin_auth.dart';

enum _Step { password, code, mfa }

/// Administrator sign-in: the email and password, the emailed code, then a
/// code from the authenticator app (or a recovery code) when the
/// administrator has one. Opens the administrator portal, or the
/// authenticator set-up when the server requires one first.
class AdminSignInScreen extends StatefulWidget {
  const AdminSignInScreen({super.key});

  @override
  State<AdminSignInScreen> createState() => _AdminSignInScreenState();
}

class _AdminSignInScreenState extends State<AdminSignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _recovery = TextEditingController();

  _Step _step = _Step.password;
  SignInChallenge? _challenge;
  AdminMfaChallenge? _mfa;
  bool _useRecovery = false;
  bool _sending = false;
  ApiFailure? _failure;
  String? _ended;

  int _resendWait = 0;
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ended ??= AppScope.of(context).auth.takeEndedReason();
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final c in [_email, _password, _code, _recovery]) {
      c.dispose();
    }
    super.dispose();
  }

  void _waitToResend() {
    _tick?.cancel();
    setState(() => _resendWait = 30);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendWait--);
      if (_resendWait <= 0) t.cancel();
    });
  }

  Future<void> _run(Future<void> Function() step) async {
    if (_sending) return;
    if (!(_form.currentState?.validate() ?? true)) return;
    setState(() {
      _sending = true;
      _failure = null;
      _ended = null;
    });
    try {
      await step();
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      if (failure.code == 'CODE_EXPIRED' ||
          failure.code == 'CHALLENGE_EXPIRED') {
        // Start again from the password, saying why.
        _tick?.cancel();
        setState(() {
          _step = _Step.password;
          _password.clear();
          _code.clear();
          _recovery.clear();
        });
      } else {
        _code.clear();
      }
      setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _opened() {
    final auth = AppScope.of(context).auth;
    GoRouter.maybeOf(context)
        ?.go(auth.enrolmentRequired ? Routes.adminSecurity : Routes.admin);
  }

  Future<void> _submitPassword() => _run(() async {
    final challenge = await AppScope.of(context).auth
        .adminSignIn(_email.text, _password.text);
    if (!mounted) return;
    TextInput.finishAutofillContext();
    setState(() {
      _challenge = challenge;
      _step = _Step.code;
      _code.clear();
    });
    _waitToResend();
  });

  Future<void> _submitCode() => _run(() async {
    final mfa = await AppScope.of(context).auth
        .adminVerifyCode(_challenge!.id, _code.text);
    if (!mounted) return;
    if (mfa == null) return _opened();
    setState(() {
      _mfa = mfa;
      _step = _Step.mfa;
      _code.clear();
    });
  });

  Future<void> _submitMfa() => _run(() async {
    await AppScope.of(context).auth.adminVerifyMfa(
      _mfa!.id,
      code: _useRecovery ? null : _code.text,
      recoveryCode: _useRecovery ? _recovery.text : null,
    );
    if (mounted) _opened();
  });

  Future<void> _resend() => _run(() async {
    final challenge = await AppScope.of(context).auth
        .adminResend(_challenge!.id);
    if (!mounted) return;
    setState(() => _challenge = challenge);
    _waitToResend();
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    const gap = SizedBox(height: Space.x4);

    final List<Widget> fields = switch (_step) {
      _Step.password => [
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('admin-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Email address'),
                validator: (v) => emailPattern.hasMatch((v ?? '').trim())
                    ? null
                    : 'Enter a valid email address',
              ),
              gap,
              PasswordFormField(
                key: const Key('admin-password'),
                controller: _password,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submitPassword(),
                decoration: const InputDecoration(labelText: 'Password'),
                validator: (v) =>
                    (v ?? '').isEmpty ? 'Enter your password' : null,
              ),
            ],
          ),
        ),
      ],
      _Step.code => [
        Text(
          'We sent a ${_challenge!.codeLength}-digit code to '
          '${_challenge!.sentTo}. It works for 10 minutes.',
          style: text.bodyLarge?.copyWith(color: c.muted),
        ),
        gap,
        CodeBoxes(
          key: const Key('admin-code'),
          controller: _code,
          autofocus: true,
          label: 'Code from the email',
          onChanged: (v) {
            if (v.length == _challenge!.codeLength) _submitCode();
          },
          onSubmitted: (_) => _submitCode(),
          validator: (v) =>
              (v ?? '').length < 4 ? 'Enter the code we sent you.' : null,
        ),
        const SizedBox(height: Space.x2),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const Key('admin-resend'),
            onPressed: _resendWait > 0 || _sending ? null : _resend,
            child: Text(
              _resendWait > 0
                  ? 'Send a new code in $_resendWait s'
                  : 'Send a new code',
            ),
          ),
        ),
      ],
      _Step.mfa => [
        Text(
          _useRecovery
              ? 'Enter one of the recovery codes you saved when you set up '
                    'your authenticator. Each works once.'
              : 'Enter the ${_mfa!.codeLength}-digit code from your '
                    'authenticator app.',
          style: text.bodyLarge?.copyWith(color: c.muted),
        ),
        gap,
        if (_useRecovery)
          TextFormField(
            key: const Key('admin-recovery'),
            controller: _recovery,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Recovery code'),
            onFieldSubmitted: (_) => _submitMfa(),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Enter a recovery code.' : null,
          )
        else
          CodeBoxes(
            key: const Key('admin-totp'),
            controller: _code,
            autofocus: true,
            length: _mfa!.codeLength,
            label: 'Code from your authenticator app',
            onChanged: (v) {
              if (v.length == _mfa!.codeLength) _submitMfa();
            },
            onSubmitted: (_) => _submitMfa(),
            validator: (v) => (v ?? '').length < _mfa!.codeLength
                ? 'Enter the ${_mfa!.codeLength}-digit code.'
                : null,
          ),
        if (_mfa!.methods.contains('recovery_code'))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('admin-use-recovery'),
              onPressed: () => setState(() {
                _useRecovery = !_useRecovery;
                _failure = null;
              }),
              child: Text(
                _useRecovery
                    ? 'Use my authenticator app instead'
                    : 'Use a recovery code instead',
              ),
            ),
          ),
      ],
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Administrator sign-in')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            Semantics(
              header: true,
              child: Text(switch (_step) {
                _Step.password => 'Sign in to the administrator portal',
                _Step.code => 'Check your email',
                _Step.mfa => 'Confirm it is you',
              }, style: text.headlineSmall),
            ),
            const SizedBox(height: Space.x2),
            if (_step == _Step.password)
              Text(
                'For Platform Administrators. Every sign-in is emailed to you.',
                style: text.bodyMedium?.copyWith(color: c.muted),
              ),
            if (_ended != null) ...[
              const SizedBox(height: Space.x3),
              Text(
                _ended!,
                key: const Key('admin-ended'),
                style: text.bodyMedium?.copyWith(color: c.warning),
              ),
            ],
            gap,
            ...fields,
            if (_failure != null) ...[gap, FailureBox(_failure!)],
            const SizedBox(height: Space.x5),
            FilledButton(
              key: const Key('admin-submit'),
              onPressed: _sending
                  ? null
                  : switch (_step) {
                      _Step.password => _submitPassword,
                      _Step.code => _submitCode,
                      _Step.mfa => _submitMfa,
                    },
              child: Text(
                _sending
                    ? 'Checking…'
                    : _step == _Step.password
                    ? 'Continue'
                    : 'Verify and sign in',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
