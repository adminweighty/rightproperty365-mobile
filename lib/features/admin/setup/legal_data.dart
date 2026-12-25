import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// The documents, in the order they are offered.
const legalKindLabels = {
  'TERMS': 'Terms and Conditions',
  'PRIVACY': 'Privacy Policy',
  'REFUND': 'Refund Policy',
  'EULA': 'End User Licence Agreement',
  'COOKIES': 'Cookie Policy',
  'AGENT_TERMS': 'Agent Terms',
};

/// A document's name.
String legalKindLabel(String kind) =>
    legalKindLabels[kind] ?? sentenceFromCode(kind);

/// "Every country (GLOBAL)", "Zimbabwe (ZW)" or the code.
String legalMarketLabel(String code, String? Function(String code) nameOf) {
  if (code.isEmpty || code == 'GLOBAL') return 'Every country (GLOBAL)';
  final name = nameOf(code);
  return name == null ? code : '$name ($code)';
}

/// A version's state in words: its label, colour and what it means.
typedef LegalStatusInfo = ({String label, Tone tone, String hint});

/// What a version's state means, given when it takes effect.
LegalStatusInfo legalStatusInfo(
  String status,
  String effectiveFrom, {
  DateTime? now,
}) {
  switch (status) {
    case 'DRAFT':
      return (
        label: 'Draft',
        tone: Tone.warning,
        hint: 'Not shown to anyone. It can still be changed or deleted.',
      );
    case 'PUBLISHED':
      final at = DateTime.tryParse(effectiveFrom);
      if (at != null && at.isAfter(now ?? DateTime.now())) {
        return (
          label: 'Scheduled',
          tone: Tone.info,
          hint:
              'Published, and takes effect on its effective date. It can no '
              'longer be changed.',
        );
      }
      return (
        label: 'Published',
        tone: Tone.success,
        hint:
            'Published. It can no longer be changed: a change is a new '
            'version.',
      );
    case 'RETIRED':
      return (
        label: 'Retired',
        tone: Tone.neutral,
        hint:
            'No longer current. Kept in the history; it can no longer be '
            'changed.',
      );
    default:
      return (label: sentenceFromCode(status), tone: Tone.neutral, hint: '');
  }
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// "1 January 2027, 00:00 UTC".
String legalWhen(String value) {
  final at = DateTime.tryParse(value)?.toUtc();
  if (at == null) return value;
  return '${at.day} ${_monthNames[at.month - 1]} ${at.year}, '
      '${_two(at.hour)}:${_two(at.minute)} UTC';
}

/// "2027-01-01 00:00" (UTC), as typed in the form.
String legalInputTime(String value) {
  final at = DateTime.tryParse(value)?.toUtc();
  if (at == null) return '';
  return '${isoDay(at)} ${_two(at.hour)}:${_two(at.minute)}';
}

/// A typed "2027-01-01 00:00" (read as UTC) as `2027-01-01T00:00:00Z`;
/// null when it is not a date and time.
String? legalSendTime(String typed) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::\d{2})?Z?$')
      .firstMatch(typed.trim());
  if (m == null) return null;
  final parts = [for (var i = 1; i <= 5; i++) int.parse(m[i]!)];
  if (parts[1] < 1 || parts[1] > 12 || parts[3] > 23 || parts[4] > 59) {
    return null;
  }
  final at = DateTime.utc(parts[0], parts[1], parts[2], parts[3], parts[4]);
  if (at.day != parts[2]) return null;
  return '${isoDay(at)}T${_two(at.hour)}:${_two(at.minute)}:00Z';
}

/// Who did something to a version.
typedef LegalActor = ({String? id, String name});

LegalActor? _actor(Object? json) => json is Map<String, dynamic>
    ? (id: json['id'] as String?, name: json['name'] as String? ?? '')
    : null;

/// One version of a legal document for one market.
class LegalVersion {
  const LegalVersion({
    required this.id,
    required this.kind,
    this.title = '',
    this.marketCode = 'GLOBAL',
    this.lang = 'en',
    this.version = '',
    this.effectiveFrom = '',
    this.status = 'DRAFT',
    this.bodyMarkdown,
    this.summaryOfChanges,
    this.requiresReacceptance = false,
    this.draftNotice = true,
    this.publishedAt,
    this.retiredAt,
    this.createdBy = (id: null, name: ''),
    this.publishedBy,
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory LegalVersion.fromJson(Map<String, dynamic> json) => LegalVersion(
    id: json['id'] as String? ?? '',
    kind: json['kind'] as String? ?? '',
    title: json['title'] as String? ?? '',
    marketCode: json['market_code'] as String? ?? 'GLOBAL',
    lang: json['lang'] as String? ?? 'en',
    version: json['version'] as String? ?? '',
    effectiveFrom: json['effective_from'] as String? ?? '',
    status: json['status'] as String? ?? 'DRAFT',
    bodyMarkdown: json['body_markdown'] as String?,
    summaryOfChanges: json['summary_of_changes'] as String?,
    requiresReacceptance: json['requires_reacceptance'] as bool? ?? false,
    draftNotice: json['draft_notice'] as bool? ?? false,
    publishedAt: json['published_at'] as String?,
    retiredAt: json['retired_at'] as String?,
    createdBy: _actor(json['created_by']) ?? (id: null, name: ''),
    publishedBy: _actor(json['published_by']),
    createdAt: json['created_at'] as String? ?? '',
    updatedAt: json['updated_at'] as String? ?? '',
  );

  final String id;
  final String kind;
  final String title;

  /// `GLOBAL` or a country code.
  final String marketCode;
  final String lang;
  final String version;

  /// RFC 3339.
  final String effectiveFrom;
  final String status;

  /// Absent from lists. Untrusted: always shown as plain text.
  final String? bodyMarkdown;
  final String? summaryOfChanges;
  final bool requiresReacceptance;

  /// Shown with a visible DRAFT notice.
  final bool draftNotice;
  final String? publishedAt;
  final String? retiredAt;
  final LegalActor createdBy;
  final LegalActor? publishedBy;
  final String createdAt;
  final String updatedAt;

  bool get isDraft => status == 'DRAFT';

  /// The title, or the document's name when the API sent none.
  String get displayTitle => title.isNotEmpty ? title : legalKindLabel(kind);
}

/// What the draft form holds.
class LegalDraft {
  const LegalDraft({
    required this.kind,
    required this.marketCode,
    required this.version,
    required this.effective,
    required this.body,
    required this.summary,
    required this.requiresReacceptance,
    required this.draftNotice,
  });

  final String kind;
  final String marketCode;
  final String version;

  /// As typed: "2027-01-01 00:00", read as UTC.
  final String effective;
  final String body;
  final String summary;
  final bool requiresReacceptance;
  final bool draftNotice;

  /// The fields a saved draft can change, trimmed.
  Map<String, dynamic> changeJson() => {
    'version': version.trim(),
    'effective_from': legalSendTime(effective) ?? effective.trim(),
    'body_markdown': body.trim(),
    'summary_of_changes': summary.trim(),
    'requires_reacceptance': requiresReacceptance,
    'draft_notice': draftNotice,
  };

  /// A new draft: every field, in English.
  Map<String, dynamic> createJson() => {
    'kind': kind,
    'market_code': marketCode.trim().toUpperCase(),
    'lang': 'en',
    ...changeJson(),
  };
}

final _printable = RegExp(r'^[\x20-\x7E]+$');
final _country = RegExp(r'^[A-Z]{2}$');
final _html = RegExp(r'<!--|<\/?[A-Za-z][^>]*>');

/// The form's problems, keyed like the API's fields.
Map<String, String> checkLegalDraft(LegalDraft d) {
  final errors = <String, String>{};
  if (!legalKindLabels.containsKey(d.kind)) {
    errors['kind'] = 'Choose which document this is.';
  }
  final market = d.marketCode.trim().toUpperCase();
  if (market != 'GLOBAL' && !_country.hasMatch(market)) {
    errors['market_code'] = 'Choose GLOBAL or a country.';
  }
  final version = d.version.trim();
  if (version.isEmpty) {
    errors['version'] =
        'Enter a version, for example the date it takes effect: 2027-01-01.';
  } else if (version.length > 32) {
    errors['version'] = 'Use 32 characters or fewer.';
  } else if (!_printable.hasMatch(version)) {
    errors['version'] = 'Use letters, digits and simple punctuation only.';
  }
  if (d.effective.trim().isEmpty) {
    errors['effective_from'] = 'Enter when this version takes effect.';
  } else if (legalSendTime(d.effective) == null) {
    errors['effective_from'] = 'Enter a date and time.';
  }
  final body = d.body.trim();
  if (body.isEmpty) {
    errors['body_markdown'] = 'Enter the text of the document.';
  } else if (body.length > 200000) {
    errors['body_markdown'] = 'Use 200,000 characters or fewer.';
  } else if (_html.hasMatch(body)) {
    errors['body_markdown'] = 'Remove the HTML tags: use Markdown only.';
  }
  if (d.summary.trim().length > 2000) {
    errors['summary_of_changes'] = 'Use 2000 characters or fewer.';
  }
  return errors;
}

/// The body split into paragraphs on blank lines, line breaks kept.
List<String> legalParagraphs(String body) => [
  for (final p in body.replaceAll('\r\n', '\n').split(RegExp(r'\n\s*\n')))
    if (p.trim().isNotEmpty) p.trimRight(),
];

/// The versions of the legal documents (`/v1/admin/legal`).
class LegalAdmin {
  LegalAdmin(this._api);

  final ApiClient _api;

  static const _base = '/v1/admin/legal';

  String _one(String id) => '$_base/${Uri.encodeComponent(id)}';

  Future<List<LegalVersion>> list({
    String? kind,
    String? market,
    String? status,
  }) async {
    final body = (await _api.get(
      withQuery(_base, {
        'kind': kind?.toUpperCase(),
        'market': market?.toUpperCase(),
        'status': status,
      }),
    )).body;
    return [
      for (final v in (body['versions'] as List?) ?? const [])
        if (v is Map<String, dynamic>) LegalVersion.fromJson(v),
    ];
  }

  Future<LegalVersion> read(String id) async =>
      _version((await _api.get(_one(id))).body);

  Future<LegalVersion> create(LegalDraft draft) async =>
      _version((await _api.postJson(_base, draft.createJson())).body);

  Future<LegalVersion> save(String id, LegalDraft draft) async =>
      _version((await _api.patchJson(_one(id), draft.changeJson())).body);

  Future<void> delete(String id) => _api.delete(_one(id));

  Future<LegalVersion> publish(String id) async =>
      _version((await _api.postJson('${_one(id)}/publish', const {})).body);

  Future<LegalVersion> retire(String id) async =>
      _version((await _api.postJson('${_one(id)}/retire', const {})).body);

  LegalVersion _version(Map<String, dynamic> body) =>
      LegalVersion.fromJson(body['version'] as Map<String, dynamic>? ?? {});
}
