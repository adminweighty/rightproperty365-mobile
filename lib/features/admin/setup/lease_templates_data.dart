import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// The kinds of lease.
const leaseKindLabels = {
  'RESIDENTIAL': 'Residential',
  'COMMERCIAL': 'Commercial',
};

/// A kind of lease in words.
String leaseKindLabel(String kind) =>
    leaseKindLabels[kind] ?? sentenceFromCode(kind);

/// A sample template's state: its label and colour.
({String label, Tone tone}) templateStatus(String status) => switch (status) {
  'DRAFT' => (label: 'Draft', tone: Tone.neutral),
  'APPROVED' => (label: 'Approved', tone: Tone.success),
  'RETIRED' => (label: 'Retired', tone: Tone.warning),
  _ => (label: sentenceFromCode(status), tone: Tone.neutral),
};

const _eventLabels = {
  'CREATED': 'Created',
  'EDITED': 'Edited',
  'NEW_VERSION': 'New version started',
  'APPROVED': 'Approved',
  'PUBLISHED': 'Published',
  'RETIRED': 'Retired',
  'COPIED': 'Copied',
};

/// What happened to a template, in words.
String templateEventLabel(String action) =>
    _eventLabels[action] ?? sentenceFromCode(action);

/// A detail a template can carry as `{{name}}`.
class LeaseVariable {
  const LeaseVariable({
    required this.name,
    this.description = '',
    this.example = '',
  });

  factory LeaseVariable.fromJson(Map<String, dynamic> json) => LeaseVariable(
    name: json['name'] as String? ?? '',
    description: json['description'] as String? ?? '',
    example: json['example'] as String? ?? '',
  );

  final String name;
  final String description;
  final String example;
}

/// Who reviewed a sample's wording.
class LegalReview {
  const LegalReview({
    required this.reviewerName,
    required this.organisation,
    required this.reviewedOn,
    this.note,
  });

  factory LegalReview.fromJson(Map<String, dynamic> json) => LegalReview(
    reviewerName: json['reviewer_name'] as String? ?? '',
    organisation: json['organisation'] as String? ?? '',
    reviewedOn: json['reviewed_on'] as String? ?? '',
    note: json['note'] as String?,
  );

  final String reviewerName;
  final String organisation;

  /// `YYYY-MM-DD`.
  final String reviewedOn;
  final String? note;

  Map<String, dynamic> toJson() => {
    'reviewer_name': reviewerName,
    'organisation': organisation,
    'reviewed_on': reviewedOn,
    if (note != null && note!.isNotEmpty) 'note': note,
  };
}

final _sampleWord = RegExp(r'\bsample\b', caseSensitive: false);

/// Whether the wording is sample wording: no review, or a review that
/// says "sample".
bool isSampleReview(LegalReview? review) =>
    review == null ||
    _sampleWord.hasMatch(review.reviewerName) ||
    _sampleWord.hasMatch(review.organisation) ||
    _sampleWord.hasMatch(review.note ?? '');

/// One section of a template.
typedef TemplateSection = ({String heading, String text});

/// A clause the person drafting a lease may tick.
typedef TemplateClause = ({String code, String title, String text});

/// A lease template: a sample per country, kept in versions.
class LeaseTemplate {
  const LeaseTemplate({
    required this.id,
    this.familyId = '',
    this.version = 1,
    this.marketCode = '',
    this.organisationId,
    this.source = 'SAMPLE',
    this.canEdit = true,
    this.name = '',
    this.leaseKind = 'RESIDENTIAL',
    this.description,
    this.sections = const [],
    this.optionalClauses = const [],
    this.status = 'DRAFT',
    this.legalReview,
    this.createdByName = '',
    this.approvedAt,
    this.approvedByName,
    this.retiredAt,
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory LeaseTemplate.fromJson(Map<String, dynamic> json) => LeaseTemplate(
    id: json['id'] as String? ?? '',
    familyId: json['family_id'] as String? ?? '',
    version: (json['version'] as num?)?.toInt() ?? 1,
    marketCode: json['market_code'] as String? ?? '',
    organisationId: json['organisation_id'] as String?,
    source: json['source'] as String? ?? 'SAMPLE',
    canEdit: json['can_edit'] as bool? ?? true,
    name: json['name'] as String? ?? '',
    leaseKind: json['lease_kind'] as String? ?? 'RESIDENTIAL',
    description: json['description'] as String?,
    sections: [
      for (final s in (json['sections'] as List?) ?? const [])
        if (s is Map<String, dynamic>)
          (
            heading: s['heading'] as String? ?? '',
            text: s['text'] as String? ?? '',
          ),
    ],
    optionalClauses: [
      for (final c in (json['optional_clauses'] as List?) ?? const [])
        if (c is Map<String, dynamic>)
          (
            code: c['code'] as String? ?? '',
            title: c['title'] as String? ?? '',
            text: c['text'] as String? ?? '',
          ),
    ],
    status: json['status'] as String? ?? 'DRAFT',
    legalReview: json['legal_review'] is Map<String, dynamic>
        ? LegalReview.fromJson(json['legal_review'] as Map<String, dynamic>)
        : null,
    createdByName: json['created_by_name'] as String? ?? '',
    approvedAt: json['approved_at'] as String?,
    approvedByName: json['approved_by_name'] as String?,
    retiredAt: json['retired_at'] as String?,
    createdAt: json['created_at'] as String? ?? '',
    updatedAt: json['updated_at'] as String? ?? '',
  );

  final String id;
  final String familyId;
  final int version;
  final String marketCode;
  final String? organisationId;
  final String source;
  final bool canEdit;
  final String name;
  final String leaseKind;
  final String? description;
  final List<TemplateSection> sections;
  final List<TemplateClause> optionalClauses;
  final String status;
  final LegalReview? legalReview;
  final String createdByName;
  final String? approvedAt;
  final String? approvedByName;
  final String? retiredAt;
  final String createdAt;
  final String updatedAt;

  bool get isDraft => status == 'DRAFT';
  bool get isApproved => status == 'APPROVED';
  bool get isRetired => status == 'RETIRED';
}

/// Something that happened to a template.
class LeaseTemplateEvent {
  const LeaseTemplateEvent({
    required this.id,
    required this.action,
    this.actorName = '',
    this.at = '',
  });

  factory LeaseTemplateEvent.fromJson(Map<String, dynamic> json) =>
      LeaseTemplateEvent(
        id: json['id'] as String? ?? '',
        action: json['action'] as String? ?? '',
        actorName:
            (json['actor'] as Map<String, dynamic>?)?['name'] as String? ?? '',
        at: json['at'] as String? ?? '',
      );

  final String id;
  final String action;
  final String actorName;
  final String at;
}

/// A template with its history and the variables it may use.
typedef TemplateDetail = ({
  LeaseTemplate template,
  List<LeaseTemplateEvent> events,
  List<LeaseVariable> variables,
});

/// The templates of a list, with the variables.
typedef TemplateList = ({
  List<LeaseTemplate> items,
  List<LeaseVariable> variables,
});

/// What the template form holds.
class TemplateDraft {
  const TemplateDraft({
    required this.marketCode,
    required this.name,
    required this.leaseKind,
    required this.description,
    required this.sections,
    required this.clauses,
  });

  final String marketCode;
  final String name;
  final String leaseKind;
  final String description;
  final List<TemplateSection> sections;
  final List<TemplateClause> clauses;

  /// The body of an edit: everything but the country.
  Map<String, dynamic> editJson() => {
    'name': name.trim(),
    'lease_kind': leaseKind,
    'description': description.trim(),
    'sections': [
      for (final s in sections) {'heading': s.heading.trim(), 'text': s.text},
    ],
    'optional_clauses': [
      for (final c in clauses)
        {'code': c.code.trim(), 'title': c.title.trim(), 'text': c.text},
    ],
  };

  /// The body of a new template.
  Map<String, dynamic> createJson() => {
    'market_code': marketCode,
    ...editJson(),
  };
}

final _placeholder = RegExp(r'\{\{([^{}]*)\}\}');

/// The problem with the `{{variables}}` and marks in [text], if any.
String? checkPlaceholders(String text, Set<String> variables) {
  final unknown = <String>[];
  for (final m in _placeholder.allMatches(text)) {
    final name = m[1]!.trim();
    if (!variables.contains(name) && !unknown.contains(name)) unknown.add(name);
  }
  if (unknown.isNotEmpty) {
    final names = [for (final n in unknown) '{{$n}}'].join(', ');
    return unknown.length == 1
        ? '$names is not a variable a template can use.'
        : '$names are not variables a template can use.';
  }
  final rest = text.replaceAll(_placeholder, '');
  if (rest.contains('{{') || rest.contains('}}')) {
    return 'A {{ or }} is not part of a {{variable}}. Remove it or finish the '
        'variable.';
  }
  if (text.contains('<') || text.contains('>')) {
    return 'Use plain text: < and > are not allowed.';
  }
  return null;
}

final _clauseCode = RegExp(r'^[A-Z][A-Z0-9_]{1,39}$');

/// The form's problems, keyed like the API's fields
/// (`sections[0].heading`, `optional_clauses[1].code`, ...).
Map<String, String> checkTemplate(TemplateDraft d, Set<String> variables) {
  final e = <String, String>{};
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(d.marketCode)) {
    e['market_code'] = 'Choose the country the template is for.';
  }
  final name = d.name.trim();
  if (name.isEmpty) {
    e['name'] = 'Give the template a name.';
  } else if (name.length > 120) {
    e['name'] = 'Use 120 characters or fewer.';
  }
  if (d.description.trim().length > 1000) {
    e['description'] = 'Use 1000 characters or fewer.';
  }
  if (d.sections.isEmpty) {
    e['sections'] = 'Add at least one section.';
  } else if (d.sections.length > 60) {
    e['sections'] = 'At most 60 sections.';
  }
  for (var i = 0; i < d.sections.length; i++) {
    final s = d.sections[i];
    final heading = s.heading.trim();
    final headingProblem = heading.isEmpty
        ? 'Give the section a heading.'
        : heading.length > 200
        ? 'Use 200 characters or fewer.'
        : checkPlaceholders(heading, variables);
    if (headingProblem != null) e['sections[$i].heading'] = headingProblem;
    final text = s.text.trim();
    final textProblem = text.isEmpty
        ? "Write the section's text."
        : s.text.length > 10000
        ? 'Use 10000 characters or fewer.'
        : checkPlaceholders(s.text, variables);
    if (textProblem != null) e['sections[$i].text'] = textProblem;
  }
  if (d.clauses.length > 30) {
    e['optional_clauses'] = 'At most 30 optional clauses.';
  }
  final seen = <String>{};
  for (var i = 0; i < d.clauses.length; i++) {
    final c = d.clauses[i];
    final code = c.code.trim();
    if (!_clauseCode.hasMatch(code)) {
      e['optional_clauses[$i].code'] =
          'Capital letters, digits and _, starting with a letter, like '
          'PETS_ALLOWED.';
    } else if (!seen.add(code)) {
      e['optional_clauses[$i].code'] = 'Each clause needs its own code.';
    }
    if (c.title.trim().isEmpty) {
      e['optional_clauses[$i].title'] = 'Give the clause a title.';
    }
    final text = c.text.trim();
    final textProblem = text.isEmpty
        ? 'Write the clause.'
        : checkPlaceholders(c.text, variables);
    if (textProblem != null) e['optional_clauses[$i].text'] = textProblem;
  }
  return e;
}

/// The problems of a legal review recorded on approval, keyed by field.
Map<String, String> checkLegalReview({
  required String reviewer,
  required String organisation,
  required String reviewedOn,
  required String note,
  required DateTime today,
}) {
  final e = <String, String>{};
  if (reviewer.trim().isEmpty) {
    e['reviewer_name'] =
        'Enter the name of the lawyer who reviewed the wording.';
  }
  if (organisation.trim().isEmpty) {
    e['organisation'] = 'Enter their firm or organisation.';
  }
  final day = parseDay(reviewedOn.trim());
  if (reviewedOn.trim().isEmpty) {
    e['reviewed_on'] = 'Enter the day of the review.';
  } else if (day == null || isoDay(day) != reviewedOn.trim()) {
    e['reviewed_on'] = 'Enter a date like 2026-11-01.';
  } else if (day.isAfter(DateTime.utc(today.year, today.month, today.day))) {
    e['reviewed_on'] = 'The review cannot be in the future.';
  }
  if (note.trim().length > 2000) e['note'] = 'Use 2000 characters or fewer.';
  return e;
}

/// The known codes of a template change, in words (shown without a trace
/// id); null for any other.
String? templateMessage(ApiFailure f) => switch (f.code) {
  'LEASE_TEMPLATE_NOT_FOUND' => 'We could not find that template.',
  'LEASE_TEMPLATE_DRAFT_EXISTS' =>
    'This template already has a draft of its next version. Edit that draft '
        'instead.',
  'LEASE_TEMPLATE_NOT_EDITABLE' => 'A retired template cannot be changed.',
  'LEASE_TEMPLATE_STATE_CONFLICT' =>
    'Only a draft can be published or approved, and a retired template '
        'cannot be retired again.',
  'RATE_LIMITED' =>
    'That was a lot of attempts at once. Please wait a minute and try again.',
  _ => null,
};

/// Whose templates the template pages show: an organisation's own, managed
/// by its owner and managers and read by its agents. Without one they show
/// the platform's samples, for administrators.
class TemplateOwner {
  const TemplateOwner({
    required this.id,
    required this.name,
    required this.canManage,
    required this.api,
  });

  final String id;
  final String name;
  final bool canManage;

  /// The signed-in member's client.
  final ApiClient api;
}

/// The sample lease templates (`/v1/admin/lease-templates`), or with
/// [organisationId] that organisation's own
/// (`/v1/me/organisations/{id}/lease-templates`).
class LeaseTemplatesAdmin {
  LeaseTemplatesAdmin(this._api, {this.organisationId});

  final ApiClient _api;
  final String? organisationId;

  String get _base => organisationId == null
      ? '/v1/admin/lease-templates'
      : '/v1/me/organisations/${Uri.encodeComponent(organisationId!)}'
            '/lease-templates';

  String _one(String id) => '$_base/${Uri.encodeComponent(id)}';

  Future<TemplateList> list({String? market, String? status}) async {
    final body = (await _api.get(
      withQuery(_base, {'market': market, 'status': status}),
    )).body;
    return (
      items: [
        for (final t in (body['items'] as List?) ?? const [])
          if (t is Map<String, dynamic>) LeaseTemplate.fromJson(t),
      ],
      variables: _variables(body),
    );
  }

  Future<TemplateDetail> read(String id) async {
    final body = (await _api.get(_one(id))).body;
    // An organisation's history is its own request.
    var events = body['events'] as List?;
    if (organisationId != null) {
      try {
        events = (await _api.get('${_one(id)}/events')).body['items'] as List?;
      } on ApiFailure {
        events = null;
      }
    }
    return (
      template: _template(body),
      events: [
        for (final e in events ?? const [])
          if (e is Map<String, dynamic>) LeaseTemplateEvent.fromJson(e),
      ],
      variables: _variables(body),
    );
  }

  Future<LeaseTemplate> create(TemplateDraft draft) async =>
      _template((await _api.postJson(_base, draft.createJson())).body);

  /// Saves the changes; an approved template answers with its next
  /// version (`newVersion`).
  Future<({LeaseTemplate template, bool newVersion})> edit(
    String id,
    TemplateDraft draft,
  ) async {
    final answer = await _api.patchJson(_one(id), draft.editJson());
    return (
      template: _template(answer.body),
      newVersion: answer.body['new_version'] == true || answer.status == 201,
    );
  }

  /// A new draft copied from a sample, or from one of the organisation's
  /// own templates.
  Future<LeaseTemplate> copy(String fromId) async => _template(
    (await _api.postJson(_base, {'copy_from_template_id': fromId})).body,
  );

  /// An organisation publishes its draft; nobody else approves it.
  Future<LeaseTemplate> publish(String id) async =>
      _template((await _api.post('${_one(id)}/publish')).body);

  /// What may be copied: the approved samples and the organisation's own
  /// published templates.
  Future<List<LeaseTemplate>> offered() async => [
    for (final t
        in ((await _api.get(
                  '/v1/me/lease-templates'
                  '?organisation_id=${Uri.encodeQueryComponent(organisationId ?? '')}',
                )).body['items']
                as List?) ??
            const [])
      if (t is Map<String, dynamic>) LeaseTemplate.fromJson(t),
  ];

  Future<LeaseTemplate> approve(String id, {LegalReview? review}) async =>
      _template(
        (await _api.postJson('${_one(id)}/approve', {
          'legal_review': ?review?.toJson(),
        })).body,
      );

  Future<LeaseTemplate> retire(String id) async =>
      _template((await _api.post('${_one(id)}/retire')).body);

  LeaseTemplate _template(Map<String, dynamic> body) =>
      LeaseTemplate.fromJson(body['template'] as Map<String, dynamic>? ?? {});

  List<LeaseVariable> _variables(Map<String, dynamic> body) => [
    for (final v in (body['variables'] as List?) ?? const [])
      if (v is Map<String, dynamic>) LeaseVariable.fromJson(v),
  ];
}
