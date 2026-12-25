import 'package:flutter/foundation.dart';

import '../../core/api/api_client.dart';
import '../../core/viewer_time.dart';
import '../admin/admin_auth.dart';
import 'data/auth_models.dart';
import 'data/auth_repository.dart';
import 'data/token_store.dart';

/// Holds the signed-in user and keeps the API client's bearer token in step
/// with secure storage. Screens listen to it.
class AuthController extends ChangeNotifier {
  AuthController({
    required this._repository,
    required this._tokens,
    required this._api,
    this.admin,
  }) {
    _api.onUnauthorized = (_) => _sessionRefused();
  }

  /// Administrator sign-in; null where the app offers none.
  final AdminAuthRepository? admin;

  bool _isAdmin = false;

  /// The session is an administrator's (the administrator portal).
  bool get isAdmin => _isAdmin && _user != null;

  /// ADMIN_MFA_REQUIRED and no authenticator yet: only enrolment is open.
  bool _enrolmentRequired = false;
  bool get enrolmentRequired => isAdmin && _enrolmentRequired;

  /// Why the last session ended without the person signing out, to say so
  /// on the sign-in screen; cleared when read.
  String? _endedBecause;
  String? takeEndedReason() {
    final reason = _endedBecause;
    _endedBecause = null;
    return reason;
  }

  final AuthRepository _repository;
  final TokenStore _tokens;
  final ApiClient _api;

  User? _user;
  User? get user => _user;

  /// Screens hear of every change; times follow the person's setting, and
  /// go back to market time when they sign out.
  @override
  void notifyListeners() {
    ViewerTime.use(_user?.timeZone);
    super.notifyListeners();
  }

  bool get signedIn => _user != null;

  AuthRepository get repository => _repository;

  /// This phone's push token, sent with the logout so the API stops push to
  /// it along with the session (FR-045).
  Future<String?> Function()? deviceTokenForSignOut;

  /// Restores a saved session at launch. A token the API no longer accepts is
  /// forgotten; if the API cannot be reached the token is kept for next time.
  Future<void> restore() async {
    final String? token;
    try {
      token = await _tokens.read();
    } on Exception {
      return; // Secure storage unavailable: start signed out.
    }
    if (token == null) return;

    _api.bearerToken = token;
    String? scope;
    try {
      scope = await _tokens.readScope();
    } on Exception {
      scope = null;
    }
    try {
      if (scope == 'admin' && admin != null) {
        _user = await admin!.me();
        _isAdmin = true;
      } else {
        _user = await _repository.me();
      }
      notifyListeners();
    } on ApiFailure catch (failure) {
      _api.bearerToken = null;
      if (failure.status == 401) await _tokens.clear();
    }
  }

  /// Signing in, step 1. Returns the challenge when the API has emailed a
  /// code, which the person then enters for [verifyCode]; returns null when
  /// the person is already signed in. Throws [ApiFailure] with a message fit
  /// to show.
  Future<SignInChallenge?> signIn(String email, String password) async {
    switch (await _repository.login(email, password)) {
      case CodeRequired(:final challenge):
        return challenge;
      case SignedIn(:final session):
        await _store(session);
        return null;
    }
  }

  /// Signing in, step 2: the emailed code. Signed in (null), or, for an
  /// account with two-step sign-in on, what to answer with [verifyMfa].
  /// Throws [ApiFailure].
  Future<SecondFactorRequired?> verifyCode(
    String challengeId,
    String code,
  ) async {
    try {
      await _start(_repository.verifySignInCode(challengeId, code));
      return null;
    } on SecondFactorRequired catch (next) {
      return next;
    }
  }

  /// Signing in, step 3: the authenticator's code or a recovery code.
  /// Throws [ApiFailure].
  Future<void> verifyMfa(
    String challengeId, {
    String? code,
    String? recoveryCode,
  }) => _start(
    _repository.verifySignInMfa(
      challengeId,
      code: code,
      recoveryCode: recoveryCode,
    ),
  );

  /// Emails a new sign-in code. Throws [ApiFailure]; a 429 carries
  /// [ApiFailure.retryAfter].
  Future<SignInChallenge> resendCode(String challengeId) =>
      _repository.resendSignInCode(challengeId);

  /// Confirms an email address with the token from the email, which also
  /// signs the person in. Throws [ApiFailure].
  Future<void> confirmEmail(String token) =>
      _start(_repository.verifyEmail(token));

  Future<void> _start(Future<({User user, String token})> opening) async =>
      _store(await opening);

  Future<void> _store(
    ({User user, String token}) session, {
    bool asAdmin = false,
    bool enrolment = false,
  }) async {
    await _tokens.write(session.token);
    await _tokens.writeScope(asAdmin ? 'admin' : null);
    _api.bearerToken = session.token;
    _user = session.user;
    _isAdmin = asAdmin;
    _enrolmentRequired = enrolment;
    notifyListeners();
  }

  // ---- Administrators --------------------------------------------------------------

  /// Administrator sign-in, step 1. Throws [ApiFailure].
  Future<SignInChallenge> adminSignIn(String email, String password) =>
      admin!.login(email, password);

  /// Step 2, the emailed code: signed in (null) or the second factor to
  /// ask for. Throws [ApiFailure].
  Future<AdminMfaChallenge?> adminVerifyCode(
    String challengeId,
    String code,
  ) async {
    switch (await admin!.verifyCode(challengeId, code)) {
      case AdminNeedsMfa(:final challenge):
        return challenge;
      case AdminSignedIn(:final session):
        await _storeAdmin(session);
        return null;
    }
  }

  /// Step 3, the authenticator or a recovery code. Throws [ApiFailure].
  Future<void> adminVerifyMfa(
    String challengeId, {
    String? code,
    String? recoveryCode,
  }) async => _storeAdmin(
    await admin!.verifyMfa(challengeId, code: code, recoveryCode: recoveryCode),
  );

  Future<SignInChallenge> adminResend(String challengeId) =>
      admin!.resend(challengeId);

  Future<void> _storeAdmin(AdminSession session) => _store(
    (user: session.user, token: session.token),
    asAdmin: true,
    enrolment: session.enrolmentRequired,
  );

  /// The authenticator is confirmed: the whole portal opens.
  void enrolmentDone() {
    if (!_enrolmentRequired) return;
    _enrolmentRequired = false;
    notifyListeners();
  }

  /// A request was answered 401: the server ended the administrator's
  /// session (it expired or was revoked), so the app signs out and says
  /// why; a customer's own screens handle a 401 as before.
  void _sessionRefused() {
    if (!isAdmin) return;
    _endedBecause = 'Your administrator session has ended. Sign in again.';
    _forget();
  }

  /// Sets a new password. The API revokes every session of the account, so
  /// this device is signed out too and the person signs in again.
  Future<void> resetPassword(String token, String password) async {
    await _repository.confirmPasswordReset(token, password);
    await _forget();
  }

  /// Deletes the account. On success the API has already ended every
  /// session, so the token is only forgotten here. Throws [ApiFailure].
  Future<AccountDeletion> deleteAccount(String password) async {
    final result = await _repository.deleteAccount(password);
    await _forget();
    return result;
  }

  /// Always signs out locally, even if the server cannot be told.
  Future<void> signOut() async {
    try {
      String? deviceToken;
      try {
        deviceToken = await deviceTokenForSignOut?.call();
      } on Object {
        deviceToken = null;
      }
      await _repository.logout(deviceToken: deviceToken);
    } on ApiFailure {
      // The session expires on its own; the local token is removed below.
    }
    await _forget();
  }

  /// The account changed elsewhere (a confirmed email change): the signed-in
  /// person sees it at once. Ignored for another account or when signed out.
  void userChanged(User user) {
    if (_user?.id != user.id) return;
    _user = user;
    notifyListeners();
  }

  Future<void> _forget() async {
    _api.bearerToken = null;
    await _tokens.clear();
    _user = null;
    _isAdmin = false;
    _enrolmentRequired = false;
    notifyListeners();
  }
}
