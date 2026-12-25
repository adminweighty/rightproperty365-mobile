/// Designing application forms (API 0.32.0,
/// `/v1/agent/organisations/{id}/forms`): versioned; an organisation's
/// owner and managers design them, its agents read them. The rules here are
/// the website's (`lib/questionnaires.ts`); the API checks them again.
library;

import '../../core/api/api_client.dart';

const fieldTypeLabels = {
  'short_text': 'Short answer',
  'long_text': 'Long answer',
  'number': 'Number',
  'date': 'Date',
  'single_choice': 'One choice',
  'multiple_choice': 'Several choices',
  'file': 'File upload',
};

const fileTypeLabels = {
  'pdf': 'PDF',
  'jpg': 'JPEG',
  'png': 'PNG',
  'webp': 'WebP',
  'heic': 'HEIC',
  'docx': 'Word (.docx)',
};

const formStatusLabels = {
  'DRAFT': 'Draft',
  'PUBLISHED': 'Published',
  'RETIRED': 'Retired',
};

const maxFormFiles = 5;
const retentionMin = 30;
const retentionMax = 3650;
const shortTextCap = 500;
const longTextCap = 10000;

bool isChoiceType(String type) =>
    type == 'single_choice' || type == 'multiple_choice';
bool isTextType(String type) => type == 'short_text' || type == 'long_text';

final _keyPattern = RegExp(r'^[a-z][a-z0-9_]{0,39}$');

/// A key made from a label: lower case, a to z, 0 to 9 and _.
String keyFromLabel(String label) {
  var key = label
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (key.length > 40) key = key.substring(0, 40);
  if (key.isEmpty) return 'question';
  return RegExp(r'^[a-z]').hasMatch(key)
      ? key
      : 'q_$key'.substring(0, key.length + 2 > 40 ? 40 : key.length + 2);
}

/// [base], or `base_2`, `base_3`…: the first one not taken.
String uniqueKey(String base, Iterable<String> taken) {
  final used = taken.toSet();
  if (!used.contains(base)) return base;
  final stem = base.length > 36 ? base.substring(0, 36) : base;
  for (var n = 2; ; n++) {
    if (!used.contains('${stem}_$n')) return '${stem}_$n';
  }
}

class BuilderOption {
  BuilderOption(this.value, this.label);
  String value;
  String label;
}

/// A question being designed.
class BuilderField {
  BuilderField({
    required this.key,
    required this.type,
    this.label = '',
    this.help = '',
    this.required = false,
    List<BuilderOption>? options,
    this.min,
    this.max,
    this.minDate,
    this.maxDate,
    this.minLength,
    this.maxLength,
    List<String>? accept,
    this.maxFiles = 1,
    this.showIfField,
    List<String>? showIfValues,
  }) : options = options ?? [],
       accept = accept ?? ['pdf', 'jpg', 'png'],
       showIfValues = showIfValues ?? [];

  /// A new question of [type] with a key nothing else uses.
  factory BuilderField.ofType(String type, Iterable<String> taken) =>
      BuilderField(
        key: uniqueKey(keyFromLabel(fieldTypeLabels[type] ?? type), taken),
        type: type,
        options: isChoiceType(type)
            ? [
                BuilderOption('option_1', 'Option 1'),
                BuilderOption('option_2', 'Option 2'),
              ]
            : null,
      );

  factory BuilderField.fromJson(Map<String, dynamic> json) {
    final rule = json['visible_if'];
    return BuilderField(
      key: json['key'] as String? ?? '',
      type: json['type'] as String? ?? 'short_text',
      label: json['label'] as String? ?? '',
      help: json['help'] as String? ?? '',
      required: json['required'] == true,
      options: [
        for (final o in (json['options'] as List?) ?? const [])
          if (o is Map) BuilderOption('${o['value']}', '${o['label']}'),
      ],
      min: json['min'] as num?,
      max: json['max'] as num?,
      minDate: json['min_date'] as String?,
      maxDate: json['max_date'] as String?,
      minLength: (json['min_length'] as num?)?.toInt(),
      maxLength: (json['max_length'] as num?)?.toInt(),
      accept: (json['accept'] as List?)?.map((e) => '$e').toList(),
      maxFiles: (json['max_files'] as num?)?.toInt() ?? 1,
      showIfField: rule is Map ? rule['field'] as String? : null,
      showIfValues: rule is Map
          ? [
              if (rule['in'] is List)
                for (final v in rule['in'] as List) '$v'
              else if (rule['equals'] != null)
                '${rule['equals']}',
            ]
          : null,
    );
  }

  String key;
  String type;
  String label;
  String help;
  bool required;
  List<BuilderOption> options;

  /// number: the smallest and largest value; multiple_choice: the fewest
  /// and most choices.
  num? min;
  num? max;
  String? minDate;
  String? maxDate;
  int? minLength;
  int? maxLength;
  List<String> accept;
  int maxFiles;

  /// Shown only when the earlier choice question [showIfField] has one of
  /// [showIfValues].
  String? showIfField;
  List<String> showIfValues;

  BuilderField copy() => BuilderField.fromJson(toJson());

  /// Another type keeps the key, label, help, required and the rule, and
  /// takes the settings of the new type.
  void changeType(String next) {
    final was = type;
    type = next;
    if (isChoiceType(next) && options.isEmpty) {
      options = [
        BuilderOption('option_1', 'Option 1'),
        BuilderOption('option_2', 'Option 2'),
      ];
    }
    final counted = {'number', 'multiple_choice'};
    if (!(counted.contains(was) && was == next)) {
      min = null;
      max = null;
    }
  }

  Map<String, dynamic> toJson() => {
    'key': key,
    'type': type,
    'label': label.trim(),
    'help': help.trim().isEmpty ? null : help.trim(),
    'required': required,
    if (isChoiceType(type))
      'options': [
        for (final o in options) {'value': o.value, 'label': o.label.trim()},
      ],
    if (type == 'number' || type == 'multiple_choice') ...{
      'min': min,
      'max': max,
    },
    if (type == 'date') ...{'min_date': minDate, 'max_date': maxDate},
    if (isTextType(type)) ...{'min_length': minLength, 'max_length': maxLength},
    if (type == 'file') ...{'accept': accept, 'max_files': maxFiles},
    'visible_if': showIfField == null || showIfValues.isEmpty
        ? null
        : showIfValues.length == 1
        ? {'field': showIfField, 'equals': showIfValues.single}
        : {'field': showIfField, 'in': showIfValues},
  };
}

class BuilderSection {
  BuilderSection({
    required this.key,
    this.title = '',
    this.description = '',
    List<BuilderField>? fields,
  }) : fields = fields ?? [];

  factory BuilderSection.fromJson(Map<String, dynamic> json) => BuilderSection(
    key: json['key'] as String? ?? '',
    title: json['title'] as String? ?? '',
    description: json['description'] as String? ?? '',
    fields: [
      for (final f in (json['fields'] as List?) ?? const [])
        if (f is Map<String, dynamic>) BuilderField.fromJson(f),
    ],
  );

  String key;
  String title;
  String description;
  List<BuilderField> fields;

  Map<String, dynamic> toJson() => {
    'key': key,
    'title': title.trim(),
    'description': description.trim().isEmpty ? null : description.trim(),
    'fields': [for (final f in fields) f.toJson()],
  };
}

/// One version of a form.
class BuilderForm {
  BuilderForm({
    this.id,
    this.version = 1,
    this.status = 'DRAFT',
    this.name = '',
    this.marketCode = '',
    this.purpose = '',
    this.privacyNotice = '',
    this.retentionDays = 365,
    List<BuilderSection>? sections,
    this.warnings = const [],
    this.canEdit = true,
    this.locked = false,
    this.submissions = 0,
    this.updatedAt,
  }) : sections = sections ?? [];

  factory BuilderForm.fromJson(Map<String, dynamic> json) => BuilderForm(
    id: json['id'] as String?,
    version: (json['version'] as num?)?.toInt() ?? 1,
    status: json['status'] as String? ?? 'DRAFT',
    name: json['name'] as String? ?? '',
    marketCode: json['market_code'] as String? ?? '',
    purpose: json['purpose'] as String? ?? '',
    privacyNotice: json['privacy_notice'] as String? ?? '',
    retentionDays: (json['retention_days'] as num?)?.toInt(),
    sections: [
      for (final s in (json['sections'] as List?) ?? const [])
        if (s is Map<String, dynamic>) BuilderSection.fromJson(s),
    ],
    warnings: [
      for (final w in (json['warnings'] as List?) ?? const [])
        if (w is Map && w['message'] is String)
          w['message'] as String
        else if (w is String)
          w,
    ],
    canEdit: json['can_edit'] != false,
    locked: json['locked'] == true,
    submissions: (json['submission_count'] as num?)?.toInt() ?? 0,
    updatedAt: json['updated_at'] as String?,
  );

  /// Null until it is saved.
  String? id;
  int version;
  String status;
  String name;
  String marketCode;
  String purpose;
  String privacyNotice;
  int? retentionDays;
  List<BuilderSection> sections;

  /// Sensitive-data warnings ("collect government IDs only when needed").
  List<String> warnings;
  bool canEdit;

  /// It has submissions: this version can never change.
  bool locked;
  int submissions;
  String? updatedAt;

  String get statusLabel => formStatusLabels[status] ?? status;
  Iterable<BuilderField> get fields => sections.expand((s) => s.fields);
  Iterable<String> get usedKeys =>
      sections.expand((s) => [s.key, ...s.fields.map((f) => f.key)]);

  /// The choice questions before [field]: the ones its rule may name.
  List<BuilderField> choicesBefore(BuilderField field) => [
    for (final f in fields.takeWhile((f) => !identical(f, field)))
      if (isChoiceType(f.type)) f,
  ];

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'market_code': marketCode,
    'purpose': purpose.trim(),
    'privacy_notice': privacyNotice.trim(),
    'retention_days': retentionDays,
    'sections': [for (final s in sections) s.toJson()],
  };

  /// What the API would refuse the form for, in plain words and in form
  /// order. Empty when it can be saved.
  List<String> problems() {
    final out = <String>[];
    if (name.trim().isEmpty) out.add('Give the form a name.');
    if (marketCode.isEmpty) out.add('Choose the country the form is for.');
    if (purpose.trim().isEmpty) out.add('Say what the answers are used for.');
    if (privacyNotice.trim().isEmpty) {
      out.add('Write the privacy notice applicants read first.');
    }
    final keep = retentionDays;
    if (keep == null || keep < retentionMin || keep > retentionMax) {
      out.add('Keep answers for $retentionMin to $retentionMax days.');
    }
    if (fields.isEmpty) out.add('Add at least one question.');

    final seen = <String>{};
    final earlier = <String, BuilderField>{};
    for (final (index, section) in sections.indexed) {
      if (section.title.trim().isEmpty) {
        out.add('Give section ${index + 1} a title.');
      }
      seen.add(section.key);
      for (final f in section.fields) {
        final name = f.label.trim().isEmpty
            ? 'A question'
            : '“${f.label.trim()}”';
        if (f.label.trim().isEmpty) {
          out.add(
            'Give every question a label (one in section ${index + 1} has '
            'none).',
          );
        }
        if (!_keyPattern.hasMatch(f.key)) {
          out.add(
            '$name: the key must start with a letter and use only a to z, '
            '0 to 9 and _ (at most 40).',
          );
        } else if (seen.contains(f.key)) {
          out.add(
            '$name: another question or section already uses the key '
            '${f.key}.',
          );
        }
        seen.add(f.key);
        if (isChoiceType(f.type)) {
          if (f.options.length < 2) out.add('$name needs at least 2 choices.');
          if (f.options.any((o) => o.label.trim().isEmpty)) {
            out.add('$name: every choice needs words.');
          }
          final values = {for (final o in f.options) o.value};
          if (values.length != f.options.length || values.contains('')) {
            out.add('$name: two choices have the same value.');
          }
        }
        if (f.type == 'file') {
          if (f.accept.isEmpty) {
            out.add('$name: choose at least one file type.');
          }
          if (f.maxFiles < 1 || f.maxFiles > maxFormFiles) {
            out.add('$name: take 1 to $maxFormFiles files.');
          }
        }
        if ((f.type == 'number' || f.type == 'multiple_choice') &&
            f.min != null &&
            f.max != null &&
            f.min! > f.max!) {
          out.add('$name: the smallest value is above the largest.');
        }
        if (f.type == 'multiple_choice' &&
            f.max != null &&
            f.max! > f.options.length) {
          out.add('$name: it cannot ask for more choices than it offers.');
        }
        if (f.type == 'date' &&
            f.minDate != null &&
            f.maxDate != null &&
            f.minDate!.compareTo(f.maxDate!) > 0) {
          out.add('$name: the earliest day is after the latest.');
        }
        if (isTextType(f.type)) {
          final cap = f.type == 'short_text' ? shortTextCap : longTextCap;
          if (f.maxLength != null && (f.maxLength! < 1 || f.maxLength! > cap)) {
            out.add('$name: the longest answer can be 1 to $cap characters.');
          }
          if (f.minLength != null &&
              f.maxLength != null &&
              f.minLength! > f.maxLength!) {
            out.add('$name: the shortest answer is longer than the longest.');
          }
        }
        if (f.showIfField != null && f.showIfValues.isNotEmpty) {
          final target = earlier[f.showIfField];
          if (target == null) {
            out.add(
              '$name is shown depending on a question that does not come '
              'before it.',
            );
          } else if (!isChoiceType(target.type)) {
            out.add('$name can depend only on a question with choices.');
          } else if (f.showIfValues.any(
            (v) => !target.options.any((o) => o.value == v),
          )) {
            out.add(
              '$name depends on an answer that '
              '“${target.label.isEmpty ? target.key : target.label}” no '
              'longer offers.',
            );
          }
        }
        earlier[f.key] = f;
      }
    }
    return out;
  }
}

/// An organisation's application forms.
class FormsRepository {
  FormsRepository(this._api);

  final ApiClient _api;

  String _base(String org) =>
      '/v1/agent/organisations/${Uri.encodeComponent(org)}/forms';
  String _one(String org, String id) =>
      '${_base(org)}/${Uri.encodeComponent(id)}';

  BuilderForm _form(Map<String, dynamic> body) => BuilderForm.fromJson(
    body['form'] is Map<String, dynamic>
        ? {
            'warnings': ?body['warnings'],
            ...body['form'] as Map<String, dynamic>,
          }
        : body,
  );

  /// Every version, newest first as the API sends them.
  Future<List<BuilderForm>> list(String org) async {
    final body = (await _api.get(_base(org))).body;
    return [
      for (final f in (body['items'] ?? body['forms']) as List? ?? const [])
        if (f is Map<String, dynamic>) BuilderForm.fromJson(f),
    ];
  }

  Future<BuilderForm> get(String org, String id) async =>
      _form((await _api.get(_one(org, id))).body);

  Future<BuilderForm> create(String org, BuilderForm form) async =>
      _form((await _api.postJson(_base(org), form.toJson())).body);

  /// A draft changes in place; a published form answers with its next
  /// version as a draft (`newVersion`).
  Future<({BuilderForm form, bool newVersion})> update(
    String org,
    String id,
    BuilderForm form,
  ) async {
    final answer = await _api.patchJson(_one(org, id), form.toJson());
    return (
      form: _form(answer.body),
      newVersion: answer.status == 201 || answer.body['new_version'] == true,
    );
  }

  Future<BuilderForm> publish(String org, String id) async =>
      _form((await _api.post('${_one(org, id)}/publish')).body);

  Future<BuilderForm> retire(String org, String id) async =>
      _form((await _api.post('${_one(org, id)}/retire')).body);
}
