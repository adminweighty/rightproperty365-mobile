import '../../../core/api/api_client.dart';
import '../admin_data.dart' show titleFromCode;
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// An account's status as shown: its words and tone.
(String, Tone) accountStatus(String status) => switch (status) {
  'ACTIVE' => ('Active', Tone.success),
  'SUSPENDED' => ('Suspended', Tone.warning),
  'DELETED' => ('Deleted', Tone.neutral),
  _ => (titleFromCode(status), Tone.neutral),
};

/// An application's onboarding status as shown.
(String, Tone) onboardingStatus(String status) => switch (status) {
  'DRAFT' => ('Pending Verification', Tone.neutral),
  'SUBMITTED' => ('Under Review', Tone.info),
  'CHANGES_REQUESTED' => ('Changes Requested', Tone.warning),
  'APPROVED' => ('Approved', Tone.success),
  'REJECTED' => ('Rejected', Tone.danger),
  _ => (titleFromCode(status), Tone.neutral),
};

/// A subscription's status as shown; a paid renewal that has not started
/// is "Paid, starts later".
(String, Tone) subscriptionStatus(
  String status, {
  String? startsAt,
  DateTime? now,
}) {
  final starts = DateTime.tryParse(startsAt ?? '');
  if (status == 'ACTIVE' &&
      starts != null &&
      starts.isAfter((now ?? DateTime.now()).toUtc())) {
    return ('Paid, starts later', Tone.info);
  }
  return switch (status) {
    'PENDING_PAYMENT' => ('Awaiting payment', Tone.warning),
    'ACTIVE' => ('Active', Tone.success),
    'EXPIRED' => ('Ended', Tone.neutral),
    'REJECTED' => ('Rejected', Tone.danger),
    'CANCELLED' => ('Cancelled', Tone.neutral),
    _ => (status, Tone.neutral),
  };
}

const periodLabels = {
  'ONE_OFF': 'One-off',
  'WEEKLY': 'Weekly',
  'FORTNIGHTLY': 'Fortnightly',
  'MONTHLY': 'Monthly',
  'TWO_MONTHS': 'Every 2 months',
  'QUARTERLY': 'Quarterly',
  'YEARLY': 'Yearly',
};

/// Audit actions in words.
const auditActionLabels = {
  'USER_SUSPENDED': 'Account suspended',
  'USER_REACTIVATED': 'Account reactivated',
  'USER_DELETED': 'Account deleted by an administrator',
  'USER_SELF_DELETED': 'Account deleted by its owner',
  'PLAN_CREATED': 'Plan created',
  'PLAN_UPDATED': 'Plan changed',
  'PLAN_RETIRED': 'Plan retired',
  'SUBSCRIPTION_APPROVED': 'Payment recorded and subscription activated',
  'SUBSCRIPTION_REJECTED': 'Subscription request rejected',
  'SUBSCRIPTION_CANCELLED': 'Subscription cancelled',
  'PAYMENT_CHECKOUT_CREATED': 'Online payment started',
  'PAYMENT_CONFIRMED': 'Online payment confirmed',
  'PAYMENT_FAILED': 'Online payment failed',
  'PAYMENT_FLAGGED': 'Online payment flagged for review',
  'PAYMENT_REFUND_REQUESTED': 'Refund requested',
  'PAYMENT_REFUNDED': 'Refund paid',
  'REFERENCE_ITEM_CREATED': 'Reference row added',
  'REFERENCE_ITEM_UPDATED': 'Reference row changed',
  'REFERENCE_ITEM_DEACTIVATED': 'Reference row deactivated',
  'REFERENCE_ITEM_REACTIVATED': 'Reference row reactivated',
  'ADMIN_MFA_ENROLLED': 'Two-step sign-in set up',
  'ADMIN_MFA_RECOVERY_CODE_USED': 'Signed in with a recovery code',
  'ADMIN_MFA_RECOVERY_CODES_REGENERATED': 'New recovery codes made',
  'ADMIN_MFA_REMOVED': 'Two-step sign-in turned off',
  'ADMIN_MFA_RESET': 'Two-step sign-in reset by a Super Administrator',
  'ADMIN_MFA_CHALLENGE_LOCKED': 'Sign-in stopped after too many wrong codes',
};

const auditTargetLabels = {
  'USER': 'Account',
  'SUBSCRIPTION_PLAN': 'Pricing package',
  'SUBSCRIPTION': 'Subscription',
  'REFERENCE_ITEM': 'Reference row',
};

final uuidPattern = RegExp(
  r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
  caseSensitive: false,
);

List<String> _strings(Object? list) => [
  for (final x in (list as List?) ?? const [])
    if (x is String) x,
];

/// One row of the accounts list.
class AdminUserSummary {
  const AdminUserSummary({
    required this.id,
    required this.name,
    required this.email,
    required this.status,
    this.emailVerified = true,
    this.createdAt = '',
    this.lastSignInAt,
    this.accountRoles = const [],
    this.platformRoles = const [],
    this.marketCodes = const [],
  });

  factory AdminUserSummary.fromJson(Map<String, dynamic> j) => AdminUserSummary(
    id: '${j['id'] ?? ''}',
    name: j['name'] as String? ?? '',
    email: j['email'] as String? ?? '',
    status: j['status'] as String? ?? 'ACTIVE',
    emailVerified: j['email_verified'] as bool? ?? false,
    createdAt: j['created_at'] as String? ?? '',
    lastSignInAt: j['last_sign_in_at'] as String?,
    accountRoles: _strings(j['account_roles']),
    platformRoles: _strings(j['platform_roles']),
    marketCodes: _strings(j['market_codes']),
  );

  final String id, name, email, status, createdAt;
  final bool emailVerified;
  final String? lastSignInAt;
  final List<String> accountRoles, platformRoles, marketCodes;
}

typedef PlatformRoleGrant = ({String role, String? market});
typedef AccountRoleState = ({String role, String status, String? onboarding});
typedef Membership = ({
  String organisationId,
  String organisationName,
  String organisationKind,
  String marketCode,
  String role,
  String roleLabel,
  String status,
});

/// An account as the administrator sees it.
class AdminUser {
  const AdminUser({
    required this.id,
    required this.name,
    required this.email,
    required this.status,
    this.emailVerified = false,
    this.createdAt = '',
    this.lastSignInAt,
    this.suspendedAt,
    this.suspensionReason,
    this.deletedAt,
    this.platformRoles = const [],
    this.accountRoles = const [],
    this.memberships = const [],
    this.listingCounts = const {},
    this.listingsTotal = 0,
  });

  factory AdminUser.fromJson(Map<String, dynamic> j) => AdminUser(
    id: '${j['id'] ?? ''}',
    name: j['name'] as String? ?? '',
    email: j['email'] as String? ?? '',
    status: j['status'] as String? ?? 'ACTIVE',
    emailVerified: j['email_verified'] as bool? ?? false,
    createdAt: j['created_at'] as String? ?? '',
    lastSignInAt: j['last_sign_in_at'] as String?,
    suspendedAt: j['suspended_at'] as String?,
    suspensionReason: j['suspension_reason'] as String?,
    deletedAt: j['deleted_at'] as String?,
    platformRoles: [
      for (final r in (j['platform_roles'] as List?) ?? const [])
        if (r is Map<String, dynamic>)
          (role: '${r['role']}', market: r['market_code'] as String?),
    ],
    accountRoles: [
      for (final r in (j['account_roles'] as List?) ?? const [])
        if (r is Map<String, dynamic>)
          (
            role: '${r['role']}',
            status: r['status'] as String? ?? '',
            onboarding: r['onboarding_status'] as String?,
          ),
    ],
    memberships: [
      for (final m in (j['memberships'] as List?) ?? const [])
        if (m is Map<String, dynamic>)
          (
            organisationId: '${m['organisation_id'] ?? ''}',
            organisationName: m['organisation_name'] as String? ?? '',
            organisationKind: m['organisation_kind'] as String? ?? '',
            marketCode: m['market_code'] as String? ?? '',
            role: m['role'] as String? ?? '',
            roleLabel: m['role_label'] as String? ?? '',
            status: m['status'] as String? ?? '',
          ),
    ],
    listingCounts: {
      for (final e
          in ((j['listing_counts'] as Map<String, dynamic>?) ?? const {})
              .entries)
        if (e.value is num) e.key: (e.value as num).toInt(),
    },
    listingsTotal: (j['listings_total'] as num?)?.toInt() ?? 0,
  );

  final String id, name, email, status, createdAt;
  final bool emailVerified;
  final String? lastSignInAt, suspendedAt, suspensionReason, deletedAt;
  final List<PlatformRoleGrant> platformRoles;
  final List<AccountRoleState> accountRoles;
  final List<Membership> memberships;
  final Map<String, int> listingCounts;
  final int listingsTotal;

  /// Lists property in their own name: a package applies to them.
  bool get isDirectOwner => accountRoles.any(
    (r) => r.role == 'PRIVATE_SELLER' || r.role == 'LANDLORD',
  );
}

/// A subscription of the person or an organisation they own.
class AdminUserSubscription {
  const AdminUserSubscription({
    required this.id,
    required this.invoiceNumber,
    required this.planName,
    required this.period,
    required this.status,
    required this.subscriberKind,
    required this.subscriberName,
    required this.amount,
    required this.currency,
    this.startsAt,
    this.endsAt,
    this.organisationName,
  });

  factory AdminUserSubscription.fromJson(Map<String, dynamic> j) =>
      AdminUserSubscription(
        id: '${j['id'] ?? ''}',
        invoiceNumber: j['invoice_number'] as String? ?? '',
        planName: j['plan_name'] as String? ?? '',
        period: j['period'] as String? ?? '',
        status: j['status'] as String? ?? '',
        subscriberKind: j['subscriber_kind'] as String? ?? 'INDIVIDUAL',
        subscriberName: j['subscriber_name'] as String? ?? '',
        amount: '${j['amount'] ?? '0'}',
        currency: j['currency_code'] as String? ?? '',
        startsAt: j['starts_at'] as String?,
        endsAt: j['ends_at'] as String?,
        organisationName: j['organisation_name'] as String?,
      );

  final String id, invoiceNumber, planName, period, status;
  final String subscriberKind, subscriberName, amount, currency;
  final String? startsAt, endsAt, organisationName;

  /// "Sample Estates · Yearly · USD 30.00 · 1 Jan 2030 to 1 Jan 2031".
  String get summary {
    final who =
        organisationName ??
        (subscriberKind == 'INDIVIDUAL' ? 'For themselves' : subscriberName);
    final dates = startsAt != null && endsAt != null
        ? ' · ${formatDay(startsAt)} to ${formatDay(endsAt)}'
        : '';
    return '$who · ${periodLabels[period] ?? titleFromCode(period)} · '
        '${moneyText(amount, currency)}$dates';
  }
}

/// One record of the audit log.
class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.action,
    required this.targetType,
    required this.targetId,
    this.actorName = '',
    this.targetLabel = '',
    this.reason = '',
    this.before,
    this.after,
    this.at = '',
  });

  factory AuditEvent.fromJson(Map<String, dynamic> j) => AuditEvent(
    id: '${j['id'] ?? ''}',
    action: j['action'] as String? ?? '',
    targetType: j['target_type'] as String? ?? '',
    targetId: '${j['target_id'] ?? ''}',
    actorName: j['actor_name'] as String? ?? '',
    targetLabel: j['target_label'] as String? ?? '',
    reason: j['reason'] as String? ?? '',
    before: j['before'] as Map<String, dynamic>?,
    after: j['after'] as Map<String, dynamic>?,
    at: j['at'] as String? ?? '',
  );

  final String id, action, targetType, targetId, actorName, targetLabel;
  final String reason, at;
  final Map<String, dynamic>? before, after;

  String get actionLabel => auditActionLabels[action] ?? titleFromCode(action);
  String get targetBadge =>
      auditTargetLabels[targetType] ?? titleFromCode(targetType);
}

/// `GET /v1/admin/users/{id}`.
class AdminUserDetail {
  const AdminUserDetail(
    this.user, {
    this.subscriptions = const [],
    this.audit = const [],
  });

  factory AdminUserDetail.fromJson(Map<String, dynamic> j) => AdminUserDetail(
    AdminUser.fromJson((j['user'] as Map<String, dynamic>?) ?? const {}),
    subscriptions: [
      for (final s in (j['subscriptions'] as List?) ?? const [])
        if (s is Map<String, dynamic>) AdminUserSubscription.fromJson(s),
    ],
    audit: [
      for (final a in (j['audit'] as List?) ?? const [])
        if (a is Map<String, dynamic>) AuditEvent.fromJson(a),
    ],
  );

  final AdminUser user;
  final List<AdminUserSubscription> subscriptions;
  final List<AuditEvent> audit;
}

/// What deleting an account did.
class AccountDeleted {
  const AccountDeleted({
    this.sessions = 0,
    this.organisations = 0,
    this.withdrawn = 0,
    this.unassigned = 0,
    this.subscriptions = 0,
  });

  factory AccountDeleted.fromJson(Map<String, dynamic> j) {
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return AccountDeleted(
      sessions: n('sessions_revoked'),
      organisations: n('organisations_left'),
      withdrawn: n('listings_withdrawn'),
      unassigned: n('listings_unassigned'),
      subscriptions: n('subscriptions_cancelled'),
    );
  }

  final int sessions, organisations, withdrawn, unassigned, subscriptions;

  /// "2 sessions ended · 1 organisation left · …".
  String get summary => [
    '${plural(sessions, 'session')} ended',
    '${plural(organisations, 'organisation')} left',
    '${plural(withdrawn, 'listing')} withdrawn',
    '${plural(unassigned, 'listing')} unassigned',
    '${plural(subscriptions, 'subscription')} cancelled',
  ].join(' · ');
}

/// Another administrator's two-step sign-in.
class UserMfaStatus {
  const UserMfaStatus({
    this.enrolled = false,
    this.createdAt,
    this.recoveryCodesRemaining = 0,
  });

  factory UserMfaStatus.fromJson(Map<String, dynamic> j) => UserMfaStatus(
    enrolled: j['enrolled'] as bool? ?? false,
    createdAt: j['created_at'] as String?,
    recoveryCodesRemaining:
        (j['recovery_codes_remaining'] as num?)?.toInt() ?? 0,
  );

  final bool enrolled;
  final String? createdAt;
  final int recoveryCodesRemaining;
}

/// Labels of account roles and organisation kinds (`GET /v1/reference`).
class AccountLabels {
  const AccountLabels({this.roles = const {}, this.kinds = const {}});

  factory AccountLabels.fromJson(Map<String, dynamic> j) {
    final sets = (j['sets'] as Map<String, dynamic>?) ?? const {};
    Map<String, String> read(String name) => {
      for (final r in (sets[name] as List?) ?? const [])
        if (r is Map<String, dynamic> && r['code'] != null)
          '${r['code']}':
              r['label'] as String? ?? titleFromCode('${r['code']}'),
    };
    return AccountLabels(
      roles: read('account_roles'),
      kinds: read('organisation_kinds'),
    );
  }

  final Map<String, String> roles;
  final Map<String, String> kinds;

  /// An administrator role's name, else the account role's label.
  String role(String code) =>
      platformRoleLabels[code] ?? roles[code] ?? titleFromCode(code);

  String kind(String code) => kinds[code] ?? titleFromCode(code);
}

/// Error codes of account actions in words.
const accountActionMessages = {
  'SELF_ACTION_FORBIDDEN': 'You cannot do this to your own account.',
  'ADMIN_ACCOUNT_PROTECTED':
      "Only a Super Administrator can act on an administrator's account.",
  'RATE_LIMITED':
      'That was a lot of changes at once. Please wait a minute and try again.',
};

/// The filters of the accounts list.
typedef UserFilters = ({
  String q,
  String? role,
  String? status,
  String? market,
});

/// The accounts the administrator manages. Throws [ApiFailure].
class UsersAdmin {
  UsersAdmin(this._api);

  final ApiClient _api;

  static const pageSize = 20;

  Future<Paged<AdminUserSummary>> list(UserFilters f, {int page = 1}) async =>
      Paged.fromJson(
        (await _api.get(
          withQuery('/v1/admin/users', {
            'q': f.q,
            'role': f.role,
            'status': f.status,
            'market': f.market,
            'page': page,
            'page_size': pageSize,
          }),
        )).body,
        AdminUserSummary.fromJson,
      );

  Future<AdminUserDetail> detail(String id) async =>
      AdminUserDetail.fromJson((await _api.get('/v1/admin/users/$id')).body);

  Future<AdminUserDetail> suspend(String id, String reason) async =>
      AdminUserDetail.fromJson(
        (await _api.postJson('/v1/admin/users/$id/suspend', {
          'reason': reason,
        })).body,
      );

  Future<AdminUserDetail> reactivate(String id, String note) async =>
      AdminUserDetail.fromJson(
        (await _api.postJson('/v1/admin/users/$id/reactivate', {
          if (note.isNotEmpty) 'note': note,
        })).body,
      );

  Future<AccountDeleted> delete(String id, String reason) async =>
      AccountDeleted.fromJson(
        (await _api.postJson('/v1/admin/users/$id/delete', {
          'reason': reason,
        })).body,
      );

  Future<UserMfaStatus> mfa(String id) async => UserMfaStatus.fromJson(
    (await _api.get('/v1/admin/users/${Uri.encodeComponent(id)}/mfa')).body,
  );

  Future<UserMfaStatus> resetMfa(String id, String reason) async =>
      UserMfaStatus.fromJson(
        (await _api.postJson(
          '/v1/admin/users/${Uri.encodeComponent(id)}/mfa/reset',
          {'reason': reason},
        )).body,
      );

  /// Role and organisation-kind labels; empty when the API does not say.
  Future<AccountLabels> labels() async {
    try {
      return AccountLabels.fromJson((await _api.get('/v1/reference')).body);
    } on ApiFailure {
      return const AccountLabels();
    }
  }
}
