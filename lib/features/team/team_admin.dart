/// Running a team beyond its members: branches (API 0.57.0), applications
/// to join, and the organisation's activity log. Owners and managers only;
/// the API decides.
library;

import '../../core/api/api_client.dart';

class Branch {
  const Branch({required this.id, required this.name, this.active = true});

  factory Branch.fromJson(Map<String, dynamic> json) => Branch(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    active: json['active'] != false,
  );

  final String id;
  final String name;

  /// An archived branch keeps its history but takes no new work.
  final bool active;
}

/// The branches, and which member is pinned to which (user id to branch id).
typedef BranchList = ({List<Branch> branches, Map<String, String> pinned});

/// Someone's application to join the organisation.
class JoinRequest {
  const JoinRequest({
    required this.id,
    required this.name,
    required this.emailMasked,
    required this.roleLabel,
    required this.status,
    required this.statusLabel,
    this.jobTitle,
    this.documents = 0,
    this.submittedAt,
    this.decisionReason,
    this.canDecide = false,
  });

  factory JoinRequest.fromJson(Map<String, dynamic> json) {
    final applicant = json['applicant'] as Map<String, dynamic>? ?? const {};
    return JoinRequest(
      id: json['id'] as String? ?? '',
      name: applicant['name'] as String? ?? '',
      emailMasked: applicant['email_masked'] as String? ?? '',
      roleLabel:
          json['membership_role_label'] as String? ??
          json['role_label'] as String? ??
          '',
      status: json['status'] as String? ?? 'SUBMITTED',
      statusLabel: json['status_label'] as String? ?? '',
      jobTitle: json['job_title'] as String?,
      documents: (json['document_count'] as num?)?.toInt() ?? 0,
      submittedAt: json['submitted_at'] as String?,
      decisionReason: json['decision_reason'] as String?,
      canDecide: json['can_decide'] == true,
    );
  }

  final String id;
  final String name;

  /// "n•••@example.com": the full address is never shown here.
  final String emailMasked;
  final String roleLabel;
  final String status;
  final String statusLabel;
  final String? jobTitle;
  final int documents;
  final String? submittedAt;
  final String? decisionReason;
  final bool canDecide;
}

typedef TeamAuditEvent = ({
  String id,
  String action,
  String actor,
  String target,
  String at,
});

typedef TeamAuditPage = ({List<TeamAuditEvent> items, int page, int pages});

class TeamAdminRepository {
  TeamAdminRepository(this._api);

  final ApiClient _api;

  String _org(String id) =>
      '/v1/agent/organisations/${Uri.encodeComponent(id)}';

  Future<BranchList> branches(String org) async {
    final body = (await _api.get('${_org(org)}/branches')).body;
    return (
      branches: [
        for (final b in (body['items'] as List?) ?? const [])
          if (b is Map<String, dynamic>) Branch.fromJson(b),
      ],
      pinned: {
        for (final e
            in (body['member_branches'] as Map<String, dynamic>? ?? const {})
                .entries)
          if (e.value is String) e.key: e.value as String,
      },
    );
  }

  Future<void> createBranch(String org, String name) =>
      _api.postJson('${_org(org)}/branches', {'name': name.trim()});

  Future<void> updateBranch(
    String org,
    String branchId, {
    String? name,
    bool? active,
  }) => _api.patchJson(
    '${_org(org)}/branches/${Uri.encodeComponent(branchId)}',
    {'name': ?name?.trim(), 'active': ?active},
  );

  /// Null unpins the member: they see the whole organisation again.
  Future<void> pin(String org, String userId, String? branchId) => _api.putJson(
    '${_org(org)}/members/${Uri.encodeComponent(userId)}/branch',
    {'branch_id': branchId},
  );

  Future<List<JoinRequest>> joinRequests(String org) async => [
    for (final j
        in ((await _api.get('${_org(org)}/join-requests')).body['items']
                as List?) ??
            const [])
      if (j is Map<String, dynamic>) JoinRequest.fromJson(j),
  ];

  Future<void> approve(String org, String requestId) => _api.post(
    '${_org(org)}/join-requests/${Uri.encodeComponent(requestId)}/approve',
  );

  /// The reason (5 to 500 characters) is emailed to the applicant.
  Future<void> decline(String org, String requestId, String reason) =>
      _api.postJson(
        '${_org(org)}/join-requests/${Uri.encodeComponent(requestId)}/decline',
        {'reason': reason.trim()},
      );

  Future<TeamAuditPage> audit(String org, int page) async {
    final body = (await _api.get('${_org(org)}/audit?page=$page&page_size=20'))
        .body;
    return (
      items: [
        for (final e in (body['items'] as List?) ?? const [])
          if (e is Map<String, dynamic>)
            (
              id: e['id'] as String? ?? '',
              action:
                  e['action_label'] as String? ?? e['action'] as String? ?? '',
              actor:
                  (e['actor'] as Map<String, dynamic>?)?['name'] as String? ??
                  '',
              target:
                  (e['target'] as Map<String, dynamic>?)?['label'] as String? ??
                  '',
              at: e['at'] as String? ?? '',
            ),
      ],
      page: (body['page'] as num?)?.toInt() ?? page,
      pages: (body['total_pages'] as num?)?.toInt() ?? 1,
    );
  }
}
