import 'dart:typed_data';

import '../../core/api/api_client.dart';
import '../applications/applications_repository.dart' show ChosenFile;

const maxDocumentBytes = 10 * 1024 * 1024;

/// How a detail is asked for. WHICH details a role has, and which are
/// required, comes from the API (`GET /v1/onboarding/requirements`).
enum FieldKind { text, textarea, phone, list, country, city, trade, agency }

class FieldSpec {
  const FieldSpec(
    this.label,
    this.kind, {
    this.hint,
    this.maxLength,
    this.private = false,
  });

  final String label;
  final FieldKind kind;
  final String? hint;
  final int? maxLength;

  /// Seen only by the verification team; never on a public profile.
  final bool private;
}

const _phoneHint =
    'Only our verification team uses this number, to reach you about this '
    'application. It is never shown publicly. Include the country code, for '
    'example +263 77 123 4567.';

const _specs = {
  'business_name': FieldSpec(
    'Business name',
    FieldKind.text,
    maxLength: 120,
    hint: 'As it should appear on your public profile.',
  ),
  'tagline': FieldSpec(
    'Tagline',
    FieldKind.text,
    maxLength: 140,
    hint: 'One line about what you do. Shown on your profile.',
  ),
  'description': FieldSpec(
    'About the business',
    FieldKind.textarea,
    maxLength: 2000,
    hint: 'Shown on your public profile.',
  ),
  'country': FieldSpec(
    'Country',
    FieldKind.country,
    hint: 'Where the business is based.',
  ),
  'city': FieldSpec(
    'City or town',
    FieldKind.city,
    hint: 'Where the business is based.',
  ),
  'city_name': FieldSpec(
    'City or town',
    FieldKind.text,
    maxLength: 80,
    hint:
        'Where the business is based. We have no list of cities for this '
        'country yet, so type the name.',
  ),
  'areas': FieldSpec(
    'Areas covered',
    FieldKind.list,
    hint: 'Separate areas with commas. Up to 12.',
  ),
  'services': FieldSpec(
    'Services',
    FieldKind.list,
    hint: 'Separate services with commas. Up to 12.',
  ),
  'trade': FieldSpec(
    'Trade',
    FieldKind.trade,
    hint: 'The trade your profile is listed under.',
  ),
  'registration_number': FieldSpec(
    'Business registration number',
    FieldKind.text,
    maxLength: 60,
    private: true,
    hint: 'Only our verification team sees this. It is never shown publicly.',
  ),
  'contact_phone': FieldSpec(
    'Contact phone number',
    FieldKind.phone,
    private: true,
    hint: _phoneHint,
  ),
  'agency_slug': FieldSpec(
    'Agency you work for',
    FieldKind.agency,
    hint:
        'Only verified agencies are listed. If yours is missing, its owner '
        'needs to register it first.',
  ),
  'job_title': FieldSpec('Job title', FieldKind.text, maxLength: 80),
  'bio': FieldSpec(
    'About you',
    FieldKind.textarea,
    maxLength: 1000,
    hint: 'Shown on your public agent profile.',
  ),
};

/// A detail the app does not know yet is a plain text field.
FieldSpec fieldSpec(String name) {
  final known = _specs[name];
  if (known != null) return known;
  final words = name.replaceAll('_', ' ');
  return FieldSpec(
    words.isEmpty ? name : '${words[0].toUpperCase()}${words.substring(1)}',
    FieldKind.text,
  );
}

/// What a form control holds, as the API expects it: lists split, a phone
/// without spaces, nothing as null.
Object? fieldValue(String name, String text) {
  final trimmed = text.trim();
  return switch (fieldSpec(name).kind) {
    FieldKind.list => [
      for (final part in trimmed.split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ],
    FieldKind.phone =>
      trimmed.isEmpty ? null : trimmed.replaceAll(RegExp(r'[\s()-]'), ''),
    _ => trimmed.isEmpty ? null : trimmed,
  };
}

/// A stored value as text for a form control.
String fieldText(Map<String, dynamic> details, String name) =>
    switch (details[name]) {
      final List<dynamic> l => l.join(', '),
      final String s => s,
      _ => '',
    };

typedef RequiredDocument = ({
  String code,
  String label,
  String description,
  bool required,
});

/// What one role has to provide.
class RoleRequirements {
  const RoleRequirements({
    required this.role,
    required this.label,
    this.fields = const [],
    this.documents = const [],
  });

  factory RoleRequirements.fromJson(Map<String, dynamic> json) =>
      RoleRequirements(
        role: json['role'] as String? ?? '',
        label: json['label'] as String? ?? '',
        fields: [
          for (final f in (json['fields'] as List?) ?? const [])
            if (f is Map && f['name'] is String)
              (name: f['name'] as String, required: f['required'] == true),
        ],
        documents: [
          for (final d in (json['documents'] as List?) ?? const [])
            if (d is Map && d['code'] is String)
              (
                code: d['code'] as String,
                label: d['label'] as String? ?? d['code'] as String,
                description: d['description'] as String? ?? '',
                required: d['required'] == true,
              ),
        ],
      );

  final String role;
  final String label;
  final List<({String name, bool required})> fields;
  final List<RequiredDocument> documents;

  bool has(String name) => fields.any((f) => f.name == name);
}

class OnboardingDocument {
  const OnboardingDocument({
    required this.id,
    required this.code,
    required this.fileName,
    this.contentType = '',
    this.sizeBytes = 0,
    this.scanStatus,
  });

  static OnboardingDocument? fromJson(Object? json) {
    if (json is! Map<String, dynamic> || json['id'] is! String) return null;
    final type = json['type'];
    return OnboardingDocument(
      id: json['id'] as String,
      code: type is Map ? '${type['code']}' : '',
      fileName: json['file_name'] as String? ?? 'Document',
      contentType: json['content_type'] as String? ?? '',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      scanStatus: json['scan_status'] as String?,
    );
  }

  final String id;

  /// The kind of document, as in the requirements.
  final String code;
  final String fileName;
  final String contentType;
  final int sizeBytes;

  /// Set only while uploads are checked for viruses (API 0.41.0).
  final String? scanStatus;

  String get sizeText => sizeBytes < 1024
      ? '$sizeBytes B'
      : sizeBytes < 1024 * 1024
      ? '${(sizeBytes / 1024).round()} KB'
      : '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

const _statusLabels = {
  'DRAFT': 'Pending Verification',
  'SUBMITTED': 'Under Review',
  'CHANGES_REQUESTED': 'Changes Requested',
  'APPROVED': 'Approved',
  'REJECTED': 'Rejected',
};

/// A verification application as its owner sees it.
class OnboardingApplication {
  const OnboardingApplication({
    required this.role,
    required this.roleLabel,
    required this.status,
    required this.statusLabel,
    this.details = const {},
    this.documents = const [],
    this.missingFields = const [],
    this.missingDocuments = const [],
    this.canSubmit = false,
    this.canEdit = false,
    this.canReapply = false,
    this.reason,
  });

  factory OnboardingApplication.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as String? ?? 'DRAFT';
    final missing = json['missing'];
    final decision = json['decision'];
    List<String> names(Object? list) => [
      for (final x in list is List ? list : const [])
        if (x is String) x,
    ];
    return OnboardingApplication(
      role: json['role'] as String? ?? '',
      roleLabel: json['role_label'] as String? ?? '',
      status: status,
      statusLabel: switch (json['status_label']) {
        final String s when s.isNotEmpty => s,
        _ => _statusLabels[status] ?? status,
      },
      details: json['details'] as Map<String, dynamic>? ?? const {},
      documents: [
        for (final d in (json['documents'] as List?) ?? const [])
          ?OnboardingDocument.fromJson(d),
      ],
      missingFields: names(missing is Map ? missing['fields'] : null),
      missingDocuments: names(missing is Map ? missing['documents'] : null),
      canSubmit: json['can_submit'] == true,
      canEdit: json['can_edit'] == true,
      canReapply: json['can_reapply'] == true,
      reason: switch (decision) {
        {'reason': final String r} when r.isNotEmpty => r,
        _ => null,
      },
    );
  }

  final String role;
  final String roleLabel;
  final String status;
  final String statusLabel;
  final Map<String, dynamic> details;
  final List<OnboardingDocument> documents;

  /// Required details (names) and documents (codes) still missing.
  final List<String> missingFields;
  final List<String> missingDocuments;
  final bool canSubmit;
  final bool canEdit;
  final bool canReapply;

  /// What the reviewer said, when changes were asked for or it was refused.
  final String? reason;

  bool get approved => status == 'APPROVED';

  /// A draft nobody has touched yet.
  bool get untouched =>
      documents.isEmpty &&
      details.values.every(
        (v) =>
            v == null || (v is String && v.isEmpty) || (v is List && v.isEmpty),
      );

  /// What the button that opens it says.
  String get actionLabel => switch (status) {
    'DRAFT' => untouched ? 'Start' : 'Continue',
    'CHANGES_REQUESTED' => 'Fix and resubmit',
    'REJECTED' => canReapply ? 'Apply again' : 'View',
    _ => 'View',
  };

  OnboardingDocument? document(String code) {
    for (final d in documents) {
      if (d.code == code) return d;
    }
    return null;
  }
}

typedef Choice = ({String value, String label, String? country});

/// The lists the choice fields pick from.
class OnboardingLists {
  const OnboardingLists({
    this.requirements = const [],
    this.countries = const [],
    this.cities = const [],
    this.trades = const [],
    this.agencies = const [],
  });

  final List<RoleRequirements> requirements;
  final List<Choice> countries;
  final List<Choice> cities;
  final List<Choice> trades;

  /// Verified agencies an agency member can ask to join, by slug.
  final List<Choice> agencies;

  RoleRequirements? of(String role) {
    for (final r in requirements) {
      if (r.role == role) return r;
    }
    return null;
  }

  List<Choice> citiesOf(String? country) => [
    for (final c in cities)
      if (c.country == country) c,
  ];

  List<Choice> optionsOf(FieldKind kind, {String? country}) => switch (kind) {
    FieldKind.country => countries,
    FieldKind.city => citiesOf(country),
    FieldKind.trade => trades,
    FieldKind.agency => agencies,
    _ => const [],
  };

  /// Which of `city` (a choice) and `city_name` (typed) the form asks for:
  /// the choice where the chosen country has cities, the text where it has
  /// none, neither until a country is chosen.
  String? cityField(RoleRequirements role, String? country) {
    if (!role.has('country')) return role.has('city') ? 'city' : null;
    if (country == null || country.isEmpty) return null;
    if (citiesOf(country).isNotEmpty) return role.has('city') ? 'city' : null;
    return role.has('city_name') ? 'city_name' : null;
  }
}

/// `SERVICE_PROVIDER` to `service-provider`, as in the website's address.
String roleSlug(String role) => role.toLowerCase().replaceAll('_', '-');
String roleOfSlug(String slug) => slug.toUpperCase().replaceAll('-', '_');

String? documentTypeOf(String name) {
  final dot = name.lastIndexOf('.');
  return switch (dot < 0 ? '' : name.substring(dot + 1).toLowerCase()) {
    'pdf' => 'application/pdf',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    _ => null,
  };
}

/// Role verification: the details and documents a person who chose a
/// listing, managing or agency role gives, and where the review stands
/// (`/v1/me/onboarding`). Documents are private to the person and the
/// verification team.
class OnboardingRepository {
  OnboardingRepository(this._api);

  final ApiClient _api;
  OnboardingLists? _lists;

  String _path(String role) => '/v1/me/onboarding/${Uri.encodeComponent(role)}';

  Future<List<OnboardingApplication>> mine() async => [
    for (final a
        in ((await _api.get('/v1/me/onboarding')).body['applications']
                as List?) ??
            const [])
      if (a is Map<String, dynamic>) OnboardingApplication.fromJson(a),
  ];

  /// Read once: the requirements and the lists to choose from. The agency
  /// list may be missing (then the field says so); the rest is needed.
  Future<OnboardingLists> lists() async {
    final kept = _lists;
    if (kept != null) return kept;
    final requirements = _api.get('/v1/onboarding/requirements');
    final reference = _api.get('/v1/reference');
    final countries = _api.get('/v1/countries');
    final agencies = _api
        .get('/v1/directory/agencies')
        .then<Map<String, dynamic>>((r) => r.body)
        .onError<ApiFailure>((_, _) => const {});
    final sets = switch ((await reference).body) {
      {'sets': final Map<String, dynamic> s} => s,
      {'data': {'sets': final Map<String, dynamic> s}} => s,
      _ => const <String, dynamic>{},
    };
    List<Choice> set(String name) => [
      for (final i in sets[name] is List ? sets[name] as List : const [])
        if (i is Map && i['code'] is String)
          (
            value: i['code'] as String,
            label: i['label'] as String? ?? i['code'] as String,
            country: i['market_code'] as String?,
          ),
    ];
    final agencyBody = await agencies;
    return _lists = OnboardingLists(
      requirements: [
        for (final r
            in ((await requirements).body['roles'] as List?) ?? const [])
          if (r is Map<String, dynamic>) RoleRequirements.fromJson(r),
      ],
      countries: [
        for (final c in ((await countries).body['data'] as List?) ?? const [])
          if (c is Map && c['code'] is String)
            (
              value: c['code'] as String,
              label: c['name'] as String? ?? c['code'] as String,
              country: null,
            ),
      ]..sort((a, b) => a.label.compareTo(b.label)),
      cities: set('cities'),
      trades: set('service_trades'),
      agencies: [
        for (final p
            in (agencyBody['profiles'] ?? agencyBody['items']) is List
                ? (agencyBody['profiles'] ?? agencyBody['items']) as List
                : const [])
          if (p is Map && p['slug'] is String && p['verified'] != false)
            (
              value: p['slug'] as String,
              label: p['name'] as String? ?? p['slug'] as String,
              country: null,
            ),
      ],
    );
  }

  /// A partial save. On a refused application it starts a new one.
  Future<OnboardingApplication> save(
    String role,
    Map<String, Object?> details,
  ) => _guarded(() => _api.putJson(_path(role), details.cast()));

  /// On failure `fields` is keyed `details.<name>` and `documents.<CODE>`.
  Future<OnboardingApplication> submit(String role) =>
      _guarded(() => _api.postJson('${_path(role)}/submit', const {}));

  /// Uploading a kind that is already attached replaces it.
  Future<void> upload(String role, String code, ChosenFile file) async {
    final type = documentTypeOf(file.name);
    if (type == null) {
      throw const ApiFailure(
        status: 400,
        code: 'UNSUPPORTED_FILE_TYPE',
        message: 'Choose a PDF, or a JPEG or PNG photo.',
      );
    }
    if (file.bytes.length > maxDocumentBytes) {
      throw const ApiFailure(
        status: 400,
        code: 'FILE_TOO_LARGE',
        message: 'That file is larger than 10 MB. Choose a smaller one.',
      );
    }
    try {
      await _api.postFile(
        '${_path(role)}/documents',
        field: 'file',
        bytes: file.bytes,
        fileName: file.name,
        contentType: type,
        fields: {'type': code},
      );
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  Future<void> remove(String role, String documentId) async {
    try {
      await _api.delete(
        '${_path(role)}/documents/${Uri.encodeComponent(documentId)}',
      );
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  /// The person's own file, read with their session.
  Future<Uint8List> file(String role, String documentId) => _api.getBytes(
    '${_path(role)}/documents/${Uri.encodeComponent(documentId)}/file',
  );

  Future<OnboardingApplication> _guarded(
    Future<ApiResponse> Function() call,
  ) async {
    try {
      return OnboardingApplication.fromJson(
        (await call()).body['application'] as Map<String, dynamic>,
      );
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  static ApiFailure _explained(ApiFailure f) => switch (f.code) {
    'INVALID_STATE' => f.withMessage(
      'This application cannot be changed now. It may already be with our '
      'verification team: refresh to see where it stands.',
    ),
    'AGENCY_NOT_VERIFIED' => f.withMessage(
      'That agency is not verified yet, so it cannot take members. Its '
      'owner needs to finish its own verification first.',
    ),
    'FILE_TOO_LARGE' => f.withMessage(
      'That file is larger than 10 MB. Choose a smaller one.',
    ),
    'UNSUPPORTED_FILE_TYPE' => f.withMessage(
      'Choose a PDF, or a JPEG or PNG photo.',
    ),
    'TOO_MANY_DOCUMENTS' => f.withMessage(
      'This application has the most documents it can hold. Remove one '
      'first.',
    ),
    'FILE_INFECTED' => f.withMessage(
      'That file did not pass our virus check, so it was not kept. Choose '
      'another copy.',
    ),
    'SCANNER_UNAVAILABLE' => f.withMessage(
      'We cannot check files just now, so nothing was kept. Please try '
      'again in a few minutes.',
    ),
    _ => f,
  };
}
