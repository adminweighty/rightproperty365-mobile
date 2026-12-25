import '../../core/api/api_client.dart';
import '../auth/data/auth_models.dart';

/// Administrator sign-in for the app (see the shared notes
/// `for-backend-admin-app-sessions.md`). The website's administrators get a
/// cookie session; the app asks for a bearer one with `token_delivery`, and
/// every other safeguard stays: the emailed code, the authenticator or a
/// recovery code, and enrolment when the server requires an authenticator.
/// The app session has no idle timeout (the user's decision).

/// The emailed-code step needs a second factor.
class AdminMfaChallenge {
  const AdminMfaChallenge({
    required this.id,
    required this.methods,
    required this.expiresAt,
    this.codeLength = 6,
  });

  factory AdminMfaChallenge.fromJson(Map<String, dynamic> json) =>
      AdminMfaChallenge(
        id: json['challenge_id'] as String,
        methods: [
          for (final m in (json['methods'] as List?) ?? const ['totp']) '$m',
        ],
        expiresAt: DateTime.parse(json['expires_at'] as String),
        codeLength: json['code_length'] as int? ?? 6,
      );

  final String id;

  /// `totp`, `recovery_code`, ...
  final List<String> methods;
  final DateTime expiresAt;
  final int codeLength;
}

/// An administrator session for the app.
class AdminSession {
  const AdminSession({
    required this.user,
    required this.token,
    this.enrolmentRequired = false,
    this.expiresAt,
  });

  final User user;
  final String token;

  /// ADMIN_MFA_REQUIRED and no authenticator yet: the session may only set
  /// one up (403 MFA_ENROLMENT_REQUIRED anywhere else).
  final bool enrolmentRequired;
  final DateTime? expiresAt;
}

/// Where the emailed-code step leads.
sealed class AdminCodeStep {
  const AdminCodeStep();
}

class AdminSignedIn extends AdminCodeStep {
  const AdminSignedIn(this.session);
  final AdminSession session;
}

class AdminNeedsMfa extends AdminCodeStep {
  const AdminNeedsMfa(this.challenge);
  final AdminMfaChallenge challenge;
}

/// `GET /v1/admin/auth/mfa`.
class AdminMfaStatus {
  const AdminMfaStatus({
    required this.enrolled,
    required this.required,
    this.recoveryCodesRemaining = 0,
    this.pendingSetup = false,
  });

  factory AdminMfaStatus.fromJson(Map<String, dynamic> json) => AdminMfaStatus(
    enrolled: json['enrolled'] == true,
    required: json['required'] == true,
    recoveryCodesRemaining: json['recovery_codes_remaining'] as int? ?? 0,
    pendingSetup: json['pending_setup'] == true,
  );

  final bool enrolled;
  final bool required;
  final int recoveryCodesRemaining;
  final bool pendingSetup;
}

/// `POST /v1/admin/auth/mfa/totp/setup`: shown once, never logged.
class TotpSetup {
  const TotpSetup({
    required this.secret,
    required this.uri,
    required this.issuer,
    required this.accountName,
    this.digits = 6,
    this.period = 30,
  });

  factory TotpSetup.fromJson(Map<String, dynamic> json) => TotpSetup(
    secret: json['secret_base32'] as String,
    uri: json['otpauth_uri'] as String,
    issuer: json['issuer'] as String? ?? 'RightProperty365',
    accountName: json['account_name'] as String? ?? '',
    digits: json['digits'] as int? ?? 6,
    period: json['period'] as int? ?? 30,
  );

  final String secret;

  /// `otpauth://totp/...`, opened in the phone's authenticator app.
  final String uri;
  final String issuer;
  final String accountName;
  final int digits;
  final int period;

  /// The secret in groups of four, easier to type: "ABCD EFGH ...".
  String get grouped => [
    for (var i = 0; i < secret.length; i += 4)
      secret.substring(i, i + 4 > secret.length ? secret.length : i + 4),
  ].join(' ');
}

/// The administrator identity endpoints. Throws [ApiFailure].
abstract interface class AdminAuthRepository {
  /// The password step; the API emails a code.
  Future<SignInChallenge> login(String email, String password);

  /// The emailed code: a session, or the second factor still to come.
  Future<AdminCodeStep> verifyCode(String challengeId, String code);

  /// The second factor: an authenticator code or a recovery code.
  Future<AdminSession> verifyMfa(
    String challengeId, {
    String? code,
    String? recoveryCode,
  });

  Future<SignInChallenge> resend(String challengeId);

  /// The administrator for the token on the API client.
  Future<User> me();

  Future<AdminMfaStatus> mfaStatus();
  Future<TotpSetup> setupTotp();

  /// Confirms the authenticator; answers the recovery codes, shown once.
  Future<List<String>> confirmTotp(String code);
}

/// Messages for the codes the administrator sign-in may answer.
const _adminMessages = {
  'INVALID_CREDENTIALS':
      'That email and password do not match an administrator account.',
  'ADMIN_APP_SESSIONS_DISABLED': 'Administrators cannot sign in to the app on this server. Use the website.',
  'MFA_ENROLMENT_REQUIRED':
      'Set up an authenticator app before using the administrator portal.',
};

class ApiAdminAuthRepository implements AdminAuthRepository {
  ApiAdminAuthRepository(this._api);

  final ApiClient _api;

  Future<T> _call<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on ApiFailure catch (failure) {
      // The API's own message says how long the address is locked.
      if (failure.code == 'SIGN_IN_LOCKED') rethrow;
      if (failure.status == 429) {
        throw failure.withMessage(
          'Too many attempts. Please wait a minute and try again.',
        );
      }
      final message = _adminMessages[failure.code];
      throw message == null ? failure : failure.withMessage(message);
    }
  }

  AdminSession _session(Map<String, dynamic> body) {
    final token = body['access_token'];
    final user = body['user'];
    if (token is! String || user is! Map<String, dynamic>) {
      // A server without bearer administrator sessions answers a cookie
      // session the app cannot use.
      throw const ApiFailure(
        status: 200,
        code: 'NO_SESSION',
        message: 'This server does not let administrators sign in to the app yet. Use the website.',
      );
    }
    final session = body['session'] as Map<String, dynamic>? ?? const {};
    return AdminSession(
      user: User.fromJson(user),
      token: token,
      enrolmentRequired: session['mfa_enrolment_required'] == true,
      expiresAt: switch (session['expires_at']) {
        final String s => DateTime.tryParse(s),
        _ => null,
      },
    );
  }

  @override
  Future<SignInChallenge> login(String email, String password) => _call(
    () async => SignInChallenge.fromJson(
      (await _api.postJson('/v1/admin/auth/login', {
        'email': email.trim(),
        'password': password,
        'token_delivery': 'bearer',
      })).body,
    ),
  );

  @override
  Future<AdminCodeStep> verifyCode(String challengeId, String code) =>
      _call(() async {
        final body = (await _api.postJson('/v1/admin/auth/login/verify', {
          'challenge_id': challengeId,
          'code': code.trim(),
        })).body;
        return body['status'] == 'MFA_REQUIRED'
            ? AdminNeedsMfa(AdminMfaChallenge.fromJson(body))
            : AdminSignedIn(_session(body));
      });

  @override
  Future<AdminSession> verifyMfa(
    String challengeId, {
    String? code,
    String? recoveryCode,
  }) => _call(
    () async => _session(
      (await _api.postJson('/v1/admin/auth/login/mfa', {
        'challenge_id': challengeId,
        'code': ?code?.trim(),
        'recovery_code': ?recoveryCode?.trim(),
      })).body,
    ),
  );

  @override
  Future<SignInChallenge> resend(String challengeId) => _call(
    () async => SignInChallenge.fromJson(
      (await _api.postJson('/v1/admin/auth/login/resend', {
        'challenge_id': challengeId,
      })).body,
    ),
  );

  @override
  Future<User> me() async => User.fromJson(
    (await _api.get('/v1/admin/me')).body['user'] as Map<String, dynamic>,
  );

  @override
  Future<AdminMfaStatus> mfaStatus() async =>
      AdminMfaStatus.fromJson((await _api.get('/v1/admin/auth/mfa')).body);

  @override
  Future<TotpSetup> setupTotp() => _call(
    () async => TotpSetup.fromJson(
      (await _api.postJson('/v1/admin/auth/mfa/totp/setup', {})).body,
    ),
  );

  @override
  Future<List<String>> confirmTotp(String code) => _call(() async {
    final body = (await _api.postJson('/v1/admin/auth/mfa/totp/confirm', {
      'code': code.trim(),
    })).body;
    return [
      for (final c in (body['recovery_codes'] as List?) ?? const []) '$c',
    ];
  });
}
