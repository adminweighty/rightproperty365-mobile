import '../../../core/api/api_client.dart';
import '../../../core/api/scan.dart';
import '../admin_data.dart' show titleFromCode;
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// The statuses of an application, in the order the queue shows them.
const onboardingStatusOrder = [
  'SUBMITTED',
  'CHANGES_REQUESTED',
  'APPROVED',
  'REJECTED',
  'DRAFT',
];

const _statusLabels = {
  'DRAFT': 'Pending Verification',
  'SUBMITTED': 'Under Review',
  'CHANGES_REQUESTED': 'Changes Requested',
  'APPROVED': 'Approved',
  'REJECTED': 'Rejected',
};

/// A status in words: the API's label when it sent one.
String onboardingStatusLabel(String status, [String? apiLabel]) =>
    (apiLabel != null && apiLabel.isNotEmpty)
    ? apiLabel
    : (_statusLabels[status] ?? sentenceFromCode(status));

/// The colour of a status.
Tone onboardingStatusTone(String status) => switch (status) {
  'SUBMITTED' => Tone.info,
  'CHANGES_REQUESTED' => Tone.warning,
  'APPROVED' => Tone.success,
  'REJECTED' => Tone.danger,
  _ => Tone.neutral,
};

/// What the queue says when a status has nothing in it.
const onboardingEmptyText = {
  'SUBMITTED': 'No applications are waiting for review.',
  'CHANGES_REQUESTED':
      'No applications are waiting for the applicant to make changes.',
  'APPROVED': 'No applications have been approved.',
  'REJECTED': 'No applications have been rejected.',
  'DRAFT': 'No applications are still being filled in.',
};

String _text(Object? v) => v is String ? v : '';
String? _maybe(Object? v) => v is String && v.isNotEmpty ? v : null;
int _int(Object? v) => v is num ? v.toInt() : 0;
Map<String, dynamic> _map(Object? v) =>
    v is Map<String, dynamic> ? v : const {};
List<Map<String, dynamic>> _maps(Object? v) => [
  for (final x in (v is List ? v : const []))
    if (x is Map<String, dynamic>) x,
];

/// An agency an applicant joins.
typedef OnboardingAgency = ({String slug, String name});

OnboardingAgency? _agency(Object? v) => v is Map<String, dynamic>
    ? (slug: _text(v['slug']), name: _text(v['name']))
    : null;

/// One row of the verifications queue.
class OnboardingItem {
  const OnboardingItem({
    required this.id,
    required this.role,
    required this.roleLabel,
    required this.status,
    this.statusLabel,
    required this.applicantName,
    required this.applicantEmail,
    this.businessName,
    this.agency,
    this.submittedAt,
    required this.updatedAt,
    required this.documentCount,
  });

  factory OnboardingItem.fromJson(Map<String, dynamic> json) {
    final applicant = _map(json['applicant']);
    return OnboardingItem(
      id: _text(json['id']),
      role: _text(json['role']),
      roleLabel:
          _maybe(json['role_label']) ?? titleFromCode(_text(json['role'])),
      status: _text(json['status']),
      statusLabel: _maybe(json['status_label']),
      applicantName: _text(applicant['name']),
      applicantEmail: _text(applicant['email']),
      businessName: _maybe(json['business_name']),
      agency: _agency(json['agency']),
      submittedAt: _maybe(json['submitted_at']),
      updatedAt: _text(json['updated_at']),
      documentCount: _int(json['document_count']),
    );
  }

  final String id, role, roleLabel, status;
  final String? statusLabel;
  final String applicantName, applicantEmail;
  final String? businessName;
  final OnboardingAgency? agency;
  final String? submittedAt;
  final String updatedAt;
  final int documentCount;
}

/// A page of the queue, with the count of each status.
class OnboardingPage {
  const OnboardingPage(this.page, this.counts);

  factory OnboardingPage.fromJson(Map<String, dynamic> json) => OnboardingPage(
    Paged.fromJson(json, OnboardingItem.fromJson),
    {for (final e in _map(json['counts']).entries) e.key: _int(e.value)},
  );

  final Paged<OnboardingItem> page;
  final Map<String, int> counts;
}

/// A file an applicant uploaded.
class OnboardingDocument {
  const OnboardingDocument({
    required this.id,
    required this.typeCode,
    required this.typeLabel,
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    required this.uploadedAt,
    required this.scan,
  });

  factory OnboardingDocument.fromJson(Map<String, dynamic> json) {
    final type = _map(json['type']);
    return OnboardingDocument(
      id: _text(json['id']),
      typeCode: _text(type['code']),
      typeLabel: _maybe(type['label']) ?? titleFromCode(_text(type['code'])),
      fileName: _text(json['file_name']),
      contentType: _text(json['content_type']),
      sizeBytes: _int(json['size_bytes']),
      uploadedAt: _text(json['uploaded_at']),
      scan: ScanStatus.parse(json['scan_status']),
    );
  }

  final String id, typeCode, typeLabel, fileName, contentType;
  final int sizeBytes;
  final String uploadedAt;
  final ScanStatus scan;

  /// Whether the file can be opened: not waiting for or failing its scan.
  bool get openable => !scan.isPending && !scan.isInfected;
}

/// A field the role asks for.
typedef RequiredField = ({String name, bool required, bool provided});

/// A document type the role asks for.
typedef RequiredDocument = ({
  String code,
  String label,
  String description,
  bool required,
  bool provided,
});

/// One status change.
typedef HistoryEntry = ({
  String from,
  String? fromLabel,
  String to,
  String? toLabel,
  String actorName,
  String? reason,
  String at,
});

/// An application, with everything an administrator needs to decide.
class OnboardingApplication {
  const OnboardingApplication({
    required this.id,
    required this.role,
    required this.roleLabel,
    required this.status,
    this.statusLabel,
    required this.outcome,
    this.marketCode,
    required this.applicant,
    required this.details,
    this.agency,
    this.documents = const [],
    this.fields = const [],
    this.requiredDocuments = const [],
    this.history = const [],
    this.decisionReason,
    this.decidedAt,
    this.profile,
    this.submittedAt,
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory OnboardingApplication.fromJson(Map<String, dynamic> json) {
    final a = _map(json['applicant']);
    final req = _map(json['requirements']);
    final decision = _map(json['decision']);
    final profile = json['profile'];
    return OnboardingApplication(
      id: _text(json['id']),
      role: _text(json['role']),
      roleLabel:
          _maybe(json['role_label']) ?? titleFromCode(_text(json['role'])),
      status: _text(json['status']),
      statusLabel: _maybe(json['status_label']),
      outcome: _maybe(json['outcome']) ?? 'NONE',
      marketCode: _maybe(json['market_code']),
      applicant: (
        id: _text(a['id']),
        name: _text(a['name']),
        email: _text(a['email']),
        emailVerified: a['email_verified'] == true,
        createdAt: _text(a['created_at']),
      ),
      details: _map(json['details']),
      agency: _agency(json['agency']),
      documents: [
        for (final d in _maps(json['documents']))
          OnboardingDocument.fromJson(d),
      ],
      fields: [
        for (final f in _maps(req['fields']))
          (
            name: _text(f['name']),
            required: f['required'] == true,
            provided: f['provided'] == true,
          ),
      ],
      requiredDocuments: [
        for (final d in _maps(req['documents']))
          (
            code: _text(d['code']),
            label: _maybe(d['label']) ?? titleFromCode(_text(d['code'])),
            description: _text(d['description']),
            required: d['required'] == true,
            provided: d['provided'] == true,
          ),
      ],
      history: [
        for (final h in _maps(json['history']))
          (
            from: _text(h['from']),
            fromLabel: _maybe(h['from_label']),
            to: _text(h['to']),
            toLabel: _maybe(h['to_label']),
            actorName: _text(h['actor_name']),
            reason: _maybe(h['reason']),
            at: _text(h['at']),
          ),
      ],
      decisionReason: _maybe(decision['reason']),
      decidedAt: _maybe(decision['decided_at']),
      profile: profile is Map<String, dynamic>
          ? (kind: _text(profile['kind']), slug: _text(profile['slug']))
          : null,
      submittedAt: _maybe(json['submitted_at']),
      createdAt: _text(json['created_at']),
      updatedAt: _text(json['updated_at']),
    );
  }

  final String id, role, roleLabel, status;
  final String? statusLabel;

  /// ORGANISATION, AGENCY_MEMBER or NONE.
  final String outcome;
  final String? marketCode;
  final ({
    String id,
    String name,
    String email,
    bool emailVerified,
    String createdAt,
  })
  applicant;

  /// The applicant's answers, by field name (text, list or null).
  final Map<String, dynamic> details;
  final OnboardingAgency? agency;
  final List<OnboardingDocument> documents;
  final List<RequiredField> fields;
  final List<RequiredDocument> requiredDocuments;
  final List<HistoryEntry> history;
  final String? decisionReason, decidedAt;
  final ({String kind, String slug})? profile;
  final String? submittedAt;
  final String createdAt, updatedAt;

  /// Whether something required has not been given.
  bool get missingRequired =>
      fields.any((f) => f.required && !f.provided) ||
      requiredDocuments.any((d) => d.required && !d.provided);

  /// A detail as text: lists joined, unset as "".
  String detailText(String name) {
    final v = details[name];
    if (v is List) return v.whereType<String>().join(', ');
    return v is String ? v : '';
  }

  /// The fields shown: the typed city name or the listed city, not both.
  List<RequiredField> get shownFields {
    final typed = detailText('city_name').isNotEmpty;
    return [
      for (final f in fields)
        if (f.name == 'city_name' ? typed : (f.name == 'city' ? !typed : true))
          f,
    ];
  }
}

/// What approving created.
typedef OnboardingCreated = ({
  String? organisationId,
  ({String kind, String slug})? profile,
  String? membershipRole,
});

/// What a role's applicants are asked for, and what approving creates.
typedef OnboardingRequirement = ({
  String role,
  String label,
  String outcome,
  String? organisationKind,
  String? directoryKind,
});

/// A field's label, and whether it is private (never public).
typedef FieldSpec = ({String label, bool private});

const _fieldSpecs = <String, FieldSpec>{
  'business_name': (label: 'Business name', private: false),
  'tagline': (label: 'Tagline', private: false),
  'description': (label: 'About the business', private: false),
  'country': (label: 'Country', private: false),
  'city': (label: 'City or town', private: false),
  'city_name': (label: 'City or town', private: false),
  'areas': (label: 'Areas covered', private: false),
  'services': (label: 'Services', private: false),
  'trade': (label: 'Trade', private: false),
  'registration_number': (label: 'Business registration number', private: true),
  'contact_phone': (label: 'Contact phone number', private: true),
  'agency_slug': (label: 'Agency you work for', private: false),
  'job_title': (label: 'Job title', private: false),
  'bio': (label: 'About you', private: false),
};

/// The label of an application field.
FieldSpec onboardingFieldSpec(String name) =>
    _fieldSpecs[name] ?? (label: titleFromCode(name), private: false);

/// "12 KB", "1.5 MB".
String fileSizeText(int bytes) {
  if (bytes < 1024) return '$bytes bytes';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// The words for a decision that failed.
const agencyNotVerifiedText =
    'This cannot be approved: the agency the applicant named is not '
    'verified. Request changes or reject it.';
const decidedElsewhereText =
    'This application is no longer waiting for a decision. It may have been '
    'decided by someone else. We have loaded its current state.';

/// The verification requests of the API.
class VerificationsAdmin {
  const VerificationsAdmin(this.api);
  final ApiClient api;

  /// `GET /v1/admin/onboarding`.
  Future<OnboardingPage> list({
    required String status,
    String? role,
    String? query,
    int page = 1,
  }) async {
    final r = await api.get(
      withQuery('/v1/admin/onboarding', {
        'status': status,
        'role': role,
        'q': query,
        'page': page > 1 ? page : null,
      }),
    );
    return OnboardingPage.fromJson(r.body);
  }

  /// `GET /v1/onboarding/requirements`: the roles one can apply for.
  Future<List<OnboardingRequirement>> requirements() async {
    final r = await api.get('/v1/onboarding/requirements');
    return [
      for (final x in _maps(r.body['roles']))
        (
          role: _text(x['role']),
          label: _maybe(x['label']) ?? titleFromCode(_text(x['role'])),
          outcome: _text(x['outcome']),
          organisationKind: _maybe(x['organisation_kind']),
          directoryKind: _maybe(x['directory_kind']),
        ),
    ];
  }

  /// `GET /v1/admin/onboarding/{id}`.
  Future<OnboardingApplication> read(String id) async {
    final r = await api.get('/v1/admin/onboarding/$id');
    return OnboardingApplication.fromJson(_map(r.body['application']));
  }

  /// Approves it, with a note for the applicant when one is given.
  Future<(OnboardingApplication, OnboardingCreated)> approve(
    String id,
    String note,
  ) async {
    final r = await api.postJson('/v1/admin/onboarding/$id/approve', {
      if (note.isNotEmpty) 'note': note,
    });
    final created = _map(r.body['created']);
    final profile = created['profile'];
    return (
      OnboardingApplication.fromJson(_map(r.body['application'])),
      (
        organisationId: _maybe(created['organisation_id']),
        profile: profile is Map<String, dynamic>
            ? (kind: _text(profile['kind']), slug: _text(profile['slug']))
            : null,
        membershipRole: _maybe(created['membership_role']),
      ),
    );
  }

  /// Rejects it with a reason the applicant is told.
  Future<OnboardingApplication> reject(String id, String reason) async {
    final r = await api.postJson('/v1/admin/onboarding/$id/reject', {
      'reason': reason,
    });
    return OnboardingApplication.fromJson(_map(r.body['application']));
  }

  /// Asks the applicant to change it.
  Future<OnboardingApplication> requestChanges(String id, String reason) async {
    final r = await api.postJson('/v1/admin/onboarding/$id/request-changes', {
      'reason': reason,
    });
    return OnboardingApplication.fromJson(_map(r.body['application']));
  }
}
