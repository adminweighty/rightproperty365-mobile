import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show countryName;
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'legal_data.dart';
import 'setup_data.dart';

/// The roles that manage every market's documents and the GLOBAL ones.
const _everyMarket = [PlatformRole.superAdmin, PlatformRole.contentAdmin];

const _statusChoices = <ChipChoice<String?>>[
  (value: null, label: 'All'),
  (value: 'DRAFT', label: 'Drafts'),
  (value: 'PUBLISHED', label: 'Published'),
  (value: 'RETIRED', label: 'Retired'),
];

const _publicDraftNotice =
    'DRAFT — not reviewed. This text is a placeholder awaiting legal review '
    'and is not legal advice.';

/// The note on every legal documents page: the site shows its own pages.
class _SiteNote extends StatelessWidget {
  const _SiteNote();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: Space.x4),
    child: Notice(
      'The site still shows its own legal pages.',
      tone: Tone.info,
      detail:
          'The pages under /legal are what people read. The versions here '
          'are kept for when your lawyers’ text is ready; the ones the API '
          'started with are placeholders that say “DRAFT — awaiting legal '
          'review”.',
    ),
  );
}

/// What the signed-in administrator may change: every market, or only
/// its own countries (never GLOBAL).
class _Scope {
  const _Scope({required this.full, this.own = const []});

  final bool full;
  final List<String> own;

  bool may(String market) =>
      full || (market != 'GLOBAL' && own.contains(market));

  String get ownText => own.isEmpty ? 'no countries' : own.join(', ');
}

Future<_Scope> _scopeOf(BuildContext context) async {
  if (adminMay(context, _everyMarket)) return const _Scope(full: true);
  return _Scope(full: false, own: await ownMarketCodes(adminApi(context)));
}

String? _nameIn(List<Country> countries, String code) {
  for (final c in countries) {
    if (c.code == code) return c.name;
  }
  final known = countryName(code);
  return known == code ? null : known;
}

/// The versions of the Terms, Privacy Policy and the other documents, per
/// market.
class AdminLegalScreen extends StatefulWidget {
  const AdminLegalScreen({super.key});

  @override
  State<AdminLegalScreen> createState() => _AdminLegalScreenState();
}

class _AdminLegalScreenState extends State<AdminLegalScreen> {
  bool _started = false;
  _Scope? _scope;
  List<Country> _countries = const [];
  String? _kind;
  String? _market;
  String? _status;
  List<LegalVersion>? _versions;
  Object? _error;
  int _asked = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!adminMay(context, AdminRoles.legal)) return;
    _scopeOf(context).then((scope) {
      if (mounted) setState(() => _scope = scope);
    });
    adminCountries(adminApi(context)).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
    _load();
  }

  Future<void> _load() async {
    final ask = ++_asked;
    setState(() {
      _error = null;
      _versions = null;
    });
    try {
      final list = await LegalAdmin(adminApi(context))
          .list(kind: _kind, market: _market, status: _status);
      if (!mounted || ask != _asked) return;
      setState(() => _versions = list);
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() => _error = e);
    }
  }

  void _filter(void Function() change) {
    setState(change);
    _load();
  }

  void _open(Widget screen) => openSetupThen(context, screen, () {
    if (mounted) _load();
  });

  void _newDraft() =>
      _open(AdminLegalEditorScreen(kind: _kind, market: _market));

  String _marketLabel(String code) =>
      legalMarketLabel(code, (c) => _nameIn(_countries, c));

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.legal)) {
      return const AdminPageFrame(
        title: 'Legal documents',
        children: [
          RoleNoAccess(what: 'the legal documents', roles: AdminRoles.legal),
        ],
      );
    }
    final scope = _scope;
    final versions = _versions;
    final filtered = _kind != null || _market != null || _status != null;
    return AdminPageFrame(
      title: 'Legal documents',
      onRefresh: _load,
      children: [
        const AdminIntro(
          'Legal documents',
          'The versions of the Terms, Privacy Policy and the other documents, '
              'per market. A draft can be changed; once published a version '
              'never changes, and a change is a new version.',
        ),
        const _SiteNote(),
        if (scope != null && !scope.full)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x4),
            child: Text('You manage the documents of: ${scope.ownText}.'),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('legal-new'),
            onPressed: _newDraft,
            icon: const Icon(Icons.add),
            label: const Text('New draft'),
          ),
        ),
        const SizedBox(height: Space.x4),
        SearchableSelectField<String>(
          key: const Key('legal-kind'),
          label: 'Document',
          anyLabel: 'Every document',
          value: _kind,
          options: [
            for (final e in legalKindLabels.entries)
              SelectOption(e.key, e.value),
          ],
          onChanged: (value) => _filter(() => _kind = value),
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('legal-market'),
          label: 'Market',
          anyLabel: 'Every market',
          value: _market,
          options: [
            const SelectOption(
              'GLOBAL',
              'Every country (GLOBAL)',
              keywords: 'GLOBAL',
            ),
            ...countryOptions(_countries),
          ],
          onChanged: (value) => _filter(() => _market = value),
        ),
        const SizedBox(height: Space.x3),
        ChipBar<String?>(
          label: 'Version status',
          choices: _statusChoices,
          selected: _status,
          keyPrefix: 'legal-status',
          onSelected: (value) => _filter(() => _status = value),
        ),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (versions == null)
          const LoadingBlock('Loading the versions')
        else if (versions.isEmpty)
          EmptyBlock(
            filtered ? 'No versions match these filters' : 'No versions yet',
            body:
                'Nothing needs to be published for the site to work: its own '
                'legal pages are shown in the meantime.',
            actionLabel: 'Start a draft',
            onAction: _newDraft,
          )
        else
          for (final v in versions) _row(v),
      ],
    );
  }

  Widget _row(LegalVersion v) {
    final status = legalStatusInfo(v.status, v.effectiveFrom);
    final published = v.publishedAt == null
        ? ''
        : ' · published ${legalWhen(v.publishedAt!)}'
              '${v.publishedBy == null ? '' : ' by ${v.publishedBy!.name}'}';
    return AdminRow(
      key: Key('legal-${v.id}'),
      title: v.displayTitle,
      badges: [
        ToneBadge(status.label, tone: status.tone),
        if (v.draftNotice) const ToneBadge('DRAFT notice', tone: Tone.warning),
        if (v.requiresReacceptance)
          const ToneBadge('Asks to accept again', tone: Tone.info),
      ],
      lines: [
        MetaText(
          'Version ${v.version} · ${_marketLabel(v.marketCode)} · ${v.lang}',
        ),
        MetaText(
          'Takes effect ${legalWhen(v.effectiveFrom)} · created by '
          '${v.createdBy.name}$published',
        ),
      ],
      onTap: () => _open(AdminLegalEditorScreen(id: v.id)),
      trailing: OutlinedButton(
        key: Key('legal-open-${v.id}'),
        onPressed: () => _open(AdminLegalEditorScreen(id: v.id)),
        child: Text(v.isDraft ? 'Edit' : 'View'),
      ),
    );
  }
}

/// A new draft (from nothing, or from the text of version [fromId]), or
/// the version [id]: a draft to change, publish or delete, or a published
/// version to read, retire or start the next one from.
class AdminLegalEditorScreen extends StatefulWidget {
  const AdminLegalEditorScreen({
    super.key,
    this.id,
    this.kind,
    this.market,
    this.fromId,
  });

  final String? id;
  final String? kind;
  final String? market;
  final String? fromId;

  @override
  State<AdminLegalEditorScreen> createState() => _AdminLegalEditorScreenState();
}

class _AdminLegalEditorScreenState extends State<AdminLegalEditorScreen> {
  bool _started = false;
  bool _loading = true;
  Object? _error;
  _Scope _scope = const _Scope(full: false);
  List<Country> _countries = const [];
  LegalVersion? _version;
  LegalVersion? _from;

  String _kind = 'TERMS';
  String _market = 'GLOBAL';
  final _versionText = TextEditingController();
  final _effective = TextEditingController();
  final _body = TextEditingController();
  final _summary = TextEditingController();
  final _marketText = TextEditingController();
  bool _reaccept = false;
  bool _draftNotice = true;
  bool _preview = false;
  String _saved = '';

  Map<String, String> _errors = const {};
  Outcome? _outcome;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_versionText, _effective, _body, _summary, _marketText]) {
      c.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!adminMay(context, AdminRoles.legal)) return;
    adminCountries(adminApi(context)).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
    _load();
  }

  @override
  void dispose() {
    for (final c in [_versionText, _effective, _body, _summary, _marketText]) {
      c.dispose();
    }
    super.dispose();
  }

  LegalAdmin get _repo => LegalAdmin(adminApi(context));

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final scope = await _scopeOf(context);
      final id = widget.id;
      final fromId = widget.fromId;
      final version = id == null ? null : await _repo.read(id);
      final from = id == null && fromId != null
          ? await _repo.read(fromId)
          : null;
      if (!mounted) return;
      setState(() {
        _scope = scope;
        _loading = false;
        if (version != null) {
          _fill(version);
        } else {
          _from = from;
          _kind = from?.kind ?? _startKind();
          _market = from?.marketCode ?? _startMarket(scope);
          _marketText.text = _market;
          _body.text = from?.bodyMarkdown ?? '';
          _draftNotice = true;
          _reaccept = false;
          _saved = '';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  String _startKind() {
    final kind = widget.kind?.toUpperCase();
    return kind != null && legalKindLabels.containsKey(kind) ? kind : 'TERMS';
  }

  String _startMarket(_Scope scope) {
    final market = widget.market?.toUpperCase();
    if (market != null && market.isNotEmpty) return market;
    if (!scope.full && scope.own.isNotEmpty) return scope.own.first;
    return 'GLOBAL';
  }

  void _fill(LegalVersion v) {
    _version = v;
    _kind = v.kind;
    _market = v.marketCode;
    _marketText.text = v.marketCode;
    _versionText.text = v.version;
    _effective.text = legalInputTime(v.effectiveFrom);
    _body.text = v.bodyMarkdown ?? '';
    _summary.text = v.summaryOfChanges ?? '';
    _reaccept = v.requiresReacceptance;
    _draftNotice = v.draftNotice;
    _saved = _snapshot();
  }

  LegalDraft get _draft => LegalDraft(
    kind: _kind,
    marketCode: _marketOptions().isEmpty && _version == null
        ? _marketText.text
        : _market,
    version: _versionText.text,
    effective: _effective.text,
    body: _body.text,
    summary: _summary.text,
    requiresReacceptance: _reaccept,
    draftNotice: _draftNotice,
  );

  String _snapshot() => jsonEncode(_draft.createJson());

  bool get _dirty => _version != null && _snapshot() != _saved;

  bool get _editable {
    final v = _version;
    if (v == null) return true;
    return v.isDraft && _scope.may(v.marketCode);
  }

  String _marketLabel(String code) =>
      legalMarketLabel(code, (c) => _nameIn(_countries, c));

  List<SelectOption<String>> _marketOptions() {
    if (!_scope.full) {
      return [
        for (final code in _scope.own)
          SelectOption(code, _marketLabel(code), keywords: code),
      ];
    }
    return [
      const SelectOption(
        'GLOBAL',
        'Every country (GLOBAL)',
        keywords: 'GLOBAL',
      ),
      for (final c in _countries)
        SelectOption(c.code, c.name, keywords: '${c.code} ${c.currency}'),
    ];
  }

  /// Checks the form; shows its problems and answers whether it is fine.
  bool _check() {
    final errors = checkLegalDraft(_draft);
    setState(() {
      _errors = errors;
      _outcome = null;
    });
    return errors.isEmpty;
  }

  void _failure(ApiFailure f) {
    if (f.code == 'LEGAL_VERSION_EXISTS') {
      _errors = {
        'version':
            'This document already has this version for this market. Use '
            'another.',
      };
    } else if (f.fields.isNotEmpty) {
      _errors = f.fields;
    } else {
      _outcome = failureOutcome(f);
    }
  }

  Future<void> _save() async {
    if (!_check()) return;
    setState(() => _saving = true);
    final v = _version;
    try {
      if (v == null) {
        final created = await _repo.create(_draft);
        if (!mounted) return;
        replaceSetupScreen(context, AdminLegalEditorScreen(id: created.id));
        return;
      }
      final saved = await _repo.save(v.id, _draft);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _fill(saved);
        _outcome = done('Draft saved.');
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure(f);
      });
    }
  }

  String _problemText(ApiFailure f) =>
      f.traceId == null ? f.message : '${f.message} Reference: ${f.traceId}';

  Future<void> _publish() async {
    final v = _version!;
    if (!_check()) return;
    final effective = legalSendTime(_effective.text);
    final when = effective == null
        ? 'its effective date'
        : '${effective.substring(0, 10)} ${effective.substring(11, 16)} UTC';
    await showReasonDialog(
      context,
      title:
          'Publish ${legalKindLabel(v.kind)} version ${_versionText.text.trim()}?',
      body:
          'Once published, this version can never be changed or deleted. To '
          'change it later you publish a new version. It becomes current for '
          '${_marketLabel(v.marketCode)} from $when.',
      confirmLabel: 'Publish',
      busyLabel: 'Publishing…',
      extra: StatefulBuilder(
        builder: (context, setInner) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              key: const Key('legal-publish-reaccept'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _reaccept,
              onChanged: (value) {
                setInner(() {});
                setState(() => _reaccept = value ?? false);
              },
              title: const Text('Ask people to accept this version again'),
            ),
            if (_draftNotice)
              const Text('It will be shown with the DRAFT notice.'),
          ],
        ),
      ),
      onConfirm: (_) async {
        try {
          if (_snapshot() != _saved) {
            final saved = await _repo.save(v.id, _draft);
            if (mounted) setState(() => _fill(saved));
          }
          final published = await _repo.publish(v.id);
          if (mounted) setState(() => _fill(published));
          return null;
        } on ApiFailure catch (f) {
          return DialogProblem(_problemText(f));
        }
      },
    );
  }

  Future<void> _delete() async {
    final v = _version!;
    final deleted = await showReasonDialog(
      context,
      title: 'Delete this draft?',
      body: 'The draft and its text are removed. This cannot be undone.',
      confirmLabel: 'Delete',
      busyLabel: 'Deleting…',
      danger: true,
      onConfirm: (_) async {
        try {
          await _repo.delete(v.id);
          return null;
        } on ApiFailure catch (f) {
          return DialogProblem(_problemText(f));
        }
      },
    );
    if (deleted && mounted) Navigator.of(context).pop();
  }

  Future<void> _retire() async {
    final v = _version!;
    await showReasonDialog(
      context,
      title: 'Retire version ${v.version}?',
      body:
          'It stops being the current version. The newest other published '
          'version for this market takes its place, or the GLOBAL one if '
          'there is none. It stays in the history and cannot be published '
          'again.',
      confirmLabel: 'Retire',
      busyLabel: 'Retiring…',
      danger: true,
      onConfirm: (_) async {
        try {
          final retired = await _repo.retire(v.id);
          if (mounted) setState(() => _fill(retired));
          return null;
        } on ApiFailure catch (f) {
          return DialogProblem(_problemText(f));
        }
      },
    );
  }

  Future<void> _pickEffective() async {
    final now = DateTime.now().toUtc();
    final current = DateTime.tryParse(legalSendTime(_effective.text) ?? '')
        ?.toUtc();
    final start = current ?? now;
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(start.year, start.month, start.day),
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 10),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: start.hour, minute: start.minute),
    );
    if (time == null) return;
    final at = DateTime.utc(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    _effective.text = legalInputTime(at.toIso8601String());
  }

  @override
  Widget build(BuildContext context) {
    final v = _version;
    final title = widget.id == null
        ? 'New legal document draft'
        : 'Legal document version';
    if (!adminMay(context, AdminRoles.legal)) {
      return AdminPageFrame(
        title: title,
        children: const [
          RoleNoAccess(what: 'the legal documents', roles: AdminRoles.legal),
        ],
      );
    }
    final text = Theme.of(context).textTheme;
    return AdminPageFrame(
      title: title,
      children: [
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (_loading)
          const LoadingBlock('Loading the version')
        else ...[
          Semantics(
            header: true,
            child: Text(
              v == null ? 'New draft' : '${v.displayTitle} ${v.version}',
              style: text.headlineSmall,
            ),
          ),
          const SizedBox(height: Space.x3),
          const _SiteNote(),
          if (v != null) ..._meta(v),
          OutcomeNotice(_outcome),
          if (_editable) ..._form() else ..._readOnly(v!),
        ],
      ],
    );
  }

  List<Widget> _meta(LegalVersion v) {
    final status = legalStatusInfo(v.status, v.effectiveFrom);
    return [
      Wrap(
        spacing: Space.x1,
        runSpacing: Space.x1,
        children: [
          ToneBadge(status.label, tone: status.tone),
          if (v.draftNotice)
            const ToneBadge('DRAFT notice', tone: Tone.warning),
          if (v.requiresReacceptance)
            const ToneBadge('Asks to accept again', tone: Tone.info),
        ],
      ),
      const SizedBox(height: Space.x2),
      MetaText(status.hint),
      const SizedBox(height: Space.x3),
      LabelValue('Market', _marketLabel(v.marketCode)),
      LabelValue('Version', v.version),
      LabelValue('Takes effect', legalWhen(v.effectiveFrom)),
      LabelValue(
        'Created',
        '${formatWhen(v.createdAt)} by ${v.createdBy.name}',
      ),
      if (v.publishedAt != null)
        LabelValue(
          'Published',
          '${formatWhen(v.publishedAt)}'
              '${v.publishedBy == null ? '' : ' by ${v.publishedBy!.name}'}',
        ),
      if (v.retiredAt != null) LabelValue('Retired', formatWhen(v.retiredAt)),
    ];
  }

  Widget _draftBanner() => const Padding(
    padding: EdgeInsets.only(bottom: Space.x3),
    child: Notice(
      'DRAFT — not reviewed.',
      tone: Tone.warning,
      detail:
          'This version is marked as a placeholder or unreviewed text, and is '
          'shown with a DRAFT notice wherever it appears. Untick “Show the '
          'DRAFT notice” only for a text your lawyers have reviewed.',
    ),
  );

  List<Widget> _form() {
    final v = _version;
    final from = _from;
    final saved = v != null;
    final options = _marketOptions();
    return [
      if (from != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            'Starts from the text of version ${from.version} '
            '(${_marketLabel(from.marketCode)}). Give it a new version and '
            'date.',
            tone: Tone.info,
          ),
        ),
      if (_draftNotice) _draftBanner(),
      SearchableSelectField<String>(
        key: const Key('legal-form-kind'),
        label: 'Document',
        value: _kind,
        enabled: !saved,
        helperText: saved ? 'Fixed once the draft exists.' : null,
        options: [
          for (final e in legalKindLabels.entries) SelectOption(e.key, e.value),
        ],
        onChanged: (value) {
          if (value != null) setState(() => _kind = value);
        },
      ),
      if (_errors['kind'] != null) _errorLine(_errors['kind']!),
      const SizedBox(height: Space.x3),
      if (options.isEmpty && !saved)
        TextField(
          key: const Key('legal-form-market-text'),
          controller: _marketText,
          maxLength: 6,
          inputFormatters: const [UpperCaseFormatter()],
          decoration: InputDecoration(
            labelText: 'Market',
            hintText: 'GLOBAL or ZW',
            helperText:
                'GLOBAL applies wherever a country has no version of '
                'its own.',
            helperMaxLines: 3,
            errorText: _errors['market_code'],
            errorMaxLines: 3,
          ),
        )
      else ...[
        SearchableSelectField<String>(
          key: const Key('legal-form-market'),
          label: 'Market',
          value: _market,
          enabled: !saved,
          helperText: saved
              ? null
              : 'GLOBAL applies wherever a country has no version of its own.',
          options: options.any((o) => o.value == _market)
              ? options
              : [SelectOption(_market, _marketLabel(_market)), ...options],
          onChanged: (value) {
            if (value != null) setState(() => _market = value);
          },
        ),
        if (_errors['market_code'] != null) _errorLine(_errors['market_code']!),
      ],
      const SizedBox(height: Space.x3),
      TextField(
        key: const Key('legal-form-version'),
        controller: _versionText,
        maxLength: 32,
        style: const TextStyle(fontFamily: 'monospace'),
        decoration: InputDecoration(
          labelText: 'Version',
          helperText:
              'Up to 32 characters, unique for this document and market. The '
              'date it takes effect works well: 2027-01-01.',
          helperMaxLines: 3,
          errorText: _errors['version'],
          errorMaxLines: 3,
        ),
      ),
      const SizedBox(height: Space.x2),
      TextField(
        key: const Key('legal-form-effective'),
        controller: _effective,
        keyboardType: TextInputType.datetime,
        decoration: InputDecoration(
          labelText: 'Takes effect (UTC)',
          hintText: 'YYYY-MM-DD HH:MM',
          helperText: 'May be in the future: it becomes current then.',
          helperMaxLines: 3,
          errorText: _errors['effective_from'],
          errorMaxLines: 3,
          suffixIcon: IconButton(
            key: const Key('legal-form-effective-pick'),
            tooltip: 'Choose the date and time',
            icon: const Icon(Icons.calendar_today_outlined),
            onPressed: _pickEffective,
          ),
        ),
      ),
      const SizedBox(height: Space.x3),
      const Text(
        'Language: English (en), the only language the API has today.',
      ),
      const SizedBox(height: Space.x3),
      ChipBar<String>(
        label: 'Text view',
        choices: const [
          (value: 'write', label: 'Write'),
          (value: 'preview', label: 'Preview'),
        ],
        selected: _preview ? 'preview' : 'write',
        keyPrefix: 'legal-tab',
        onSelected: (value) => setState(() => _preview = value == 'preview'),
      ),
      if (_preview)
        _previewPart()
      else
        TextField(
          key: const Key('legal-form-body'),
          controller: _body,
          minLines: 8,
          maxLines: 20,
          style: const TextStyle(fontFamily: 'monospace'),
          decoration: InputDecoration(
            labelText: 'Text (Markdown)',
            alignLabelWithHint: true,
            helperText:
                'Markdown, no HTML. Leave a blank line between paragraphs. Up '
                'to 200,000 characters.',
            helperMaxLines: 3,
            errorText: _errors['body_markdown'],
            errorMaxLines: 3,
          ),
        ),
      if (_preview && _errors['body_markdown'] != null)
        _errorLine(_errors['body_markdown']!),
      const SizedBox(height: Space.x3),
      TextField(
        key: const Key('legal-form-summary'),
        controller: _summary,
        maxLength: 2000,
        minLines: 2,
        maxLines: 6,
        decoration: InputDecoration(
          labelText: 'Summary of changes (optional)',
          helperText:
              'What changed since the last version, in plain words. People '
              'asked to accept again read it first. Up to 2000 characters.',
          helperMaxLines: 4,
          errorText: _errors['summary_of_changes'],
          errorMaxLines: 3,
        ),
      ),
      CheckboxListTile(
        key: const Key('legal-form-reaccept'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _reaccept,
        onChanged: (value) => setState(() => _reaccept = value ?? false),
        title: const Text('Ask people to accept this version again'),
        subtitle: const Text(
          'When it becomes current, everyone signed in sees a note at the top '
          'of the site asking them to read and accept it. Nothing is blocked '
          'if they do not. Tick it for a significant change; leave it for '
          'corrections and wording.',
        ),
      ),
      CheckboxListTile(
        key: const Key('legal-form-draft-notice'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _draftNotice,
        onChanged: (value) => setState(() => _draftNotice = value ?? false),
        title: const Text('Show the DRAFT notice with this text'),
        subtitle: const Text(
          'Leave this ticked for a placeholder or a text your lawyers have '
          'not reviewed. Untick it only for a reviewed text.',
        ),
      ),
      const SizedBox(height: Space.x3),
      if (_dirty)
        const Padding(
          padding: EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            'You have changes that are not saved. Publishing saves them first.',
            tone: Tone.warning,
          ),
        ),
      Wrap(
        spacing: Space.x2,
        runSpacing: Space.x2,
        children: [
          FilledButton(
            key: const Key('legal-save'),
            onPressed: _saving ? null : _save,
            child: Text(
              _saving
                  ? 'Saving…'
                  : saved
                  ? 'Save the draft'
                  : 'Create the draft',
            ),
          ),
          if (saved)
            OutlinedButton(
              key: const Key('legal-publish'),
              onPressed: _saving ? null : _publish,
              child: const Text('Publish…'),
            ),
          if (saved)
            TextButton(
              key: const Key('legal-delete'),
              onPressed: _saving ? null : _delete,
              child: const Text('Delete the draft'),
            ),
        ],
      ),
    ];
  }

  Widget _errorLine(String message) => Padding(
    padding: const EdgeInsets.only(top: Space.x1),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _previewPart() {
    final paragraphs = legalParagraphs(_body.text);
    return Column(
      key: const Key('legal-preview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MetaText(
          'Shown as plain text with its paragraphs: Markdown marks such as # '
          'and ** appear as typed.',
        ),
        const SizedBox(height: Space.x2),
        ..._textBlocks(paragraphs, _draftNotice),
      ],
    );
  }

  List<Widget> _textBlocks(List<String> paragraphs, bool notice) => [
    if (notice)
      const Padding(
        padding: EdgeInsets.only(bottom: Space.x3),
        child: Notice(_publicDraftNotice, tone: Tone.warning),
      ),
    if (paragraphs.isEmpty) const Text('This version has no text yet.'),
    for (final p in paragraphs)
      Padding(
        padding: const EdgeInsets.only(bottom: Space.x3),
        child: Text(p, style: const TextStyle(fontFamily: 'monospace')),
      ),
  ];

  List<Widget> _readOnly(LegalVersion v) {
    final may = _scope.may(v.marketCode);
    return [
      if (!may)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Notice(
            'You can read this version but not change it.',
            tone: Tone.info,
            detail:
                'It belongs to ${_marketLabel(v.marketCode)}; you manage '
                '${_scope.ownText}.',
          ),
        ),
      if (may && (v.status == 'PUBLISHED' || v.status == 'RETIRED'))
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              OutlinedButton(
                key: const Key('legal-copy'),
                onPressed: () => replaceSetupScreen(
                  context,
                  AdminLegalEditorScreen(fromId: v.id),
                ),
                child: const Text('Start a new version from this text'),
              ),
              if (v.status == 'PUBLISHED')
                DangerButton(
                  key: const Key('legal-retire'),
                  label: 'Retire this version',
                  onPressed: _retire,
                ),
            ],
          ),
        ),
      if ((v.summaryOfChanges ?? '').isNotEmpty)
        AdminSection(
          title: 'Summary of changes',
          children: [Text(v.summaryOfChanges!)],
        ),
      AdminSection(
        title: 'Text',
        children: _textBlocks(
          legalParagraphs(v.bodyMarkdown ?? ''),
          v.draftNotice,
        ),
      ),
    ];
  }
}
