import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show countryName;
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'lease_templates_data.dart';
import 'setup_data.dart';

List<ChipChoice<String?>> _statusChoicesFor(TemplateOwner? owner) => [
  (value: null, label: 'All'),
  (value: 'DRAFT', label: 'Drafts'),
  (value: 'APPROVED', label: owner == null ? 'Approved' : 'Published'),
  (value: 'RETIRED', label: 'Retired'),
];

ApiClient _apiOf(BuildContext context, TemplateOwner? owner) =>
    owner?.api ?? adminApi(context);

/// An organisation's members are let in by the API; the samples are for
/// the administrators who hold the role.
bool _allowed(BuildContext context, TemplateOwner? owner) =>
    owner != null || adminMay(context, AdminRoles.leaseTemplate);

bool _manages(TemplateOwner? owner) => owner == null || owner.canManage;

/// An organisation publishes its own templates: nobody approves them.
String _statusLabel(LeaseTemplate t, TemplateOwner? owner) =>
    owner != null && t.isApproved
    ? 'Published'
    : templateStatus(t.status).label;

const _maxSections = 60;
const _maxClauses = 30;

String _countryLabel(List<Country> countries, String code) {
  for (final c in countries) {
    if (c.code == code) return c.name;
  }
  return countryName(code);
}

/// A failed template change as a page message: known codes in our words
/// (without a trace id), anything else as the API said it.
Outcome _templateOutcome(ApiFailure f) {
  final known = templateMessage(f);
  return failureOutcome(f, message: known, trace: known == null);
}

String _templateText(ApiFailure f) {
  final known = templateMessage(f);
  if (known != null) return known;
  return f.traceId == null ? f.message : '${f.message} Reference: ${f.traceId}';
}

/// The sample lease templates, per country.
class AdminLeaseTemplatesScreen extends StatefulWidget {
  const AdminLeaseTemplatesScreen({super.key, this.owner});

  /// The organisation whose own templates these are; null for the
  /// platform's samples.
  final TemplateOwner? owner;

  @override
  State<AdminLeaseTemplatesScreen> createState() =>
      _AdminLeaseTemplatesScreenState();
}

class _AdminLeaseTemplatesScreenState extends State<AdminLeaseTemplatesScreen> {
  bool _started = false;
  List<Country> _countries = const [];
  String? _status;
  String? _market;
  List<LeaseTemplate>? _items;
  Object? _error;
  int _asked = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!_allowed(context, widget.owner)) return;
    adminCountries(_apiOf(context, widget.owner)).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
    _load();
  }

  Future<void> _load() async {
    final ask = ++_asked;
    setState(() {
      _error = null;
      _items = null;
    });
    try {
      final list = await _repo.list(market: _market, status: _status);
      if (!mounted || ask != _asked) return;
      setState(() => _items = list.items);
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() => _error = e);
    }
  }

  void _filter(void Function() change) {
    setState(change);
    _load();
  }

  LeaseTemplatesAdmin get _repo => LeaseTemplatesAdmin(
    _apiOf(context, widget.owner),
    organisationId: widget.owner?.id,
  );

  void _open(Widget screen) => openSetupThen(context, screen, () {
    if (mounted) _load();
  });

  /// Starts a draft from a sample, or from one of the organisation's own.
  Future<void> _copy() async {
    final repo = _repo;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final offered = await repo.offered();
      if (!mounted) return;
      final from = await showSelectSheet<String>(
        context,
        title: 'Copy which template?',
        options: [
          for (final t in offered)
            SelectOption(
              t.id,
              t.name,
              group: _countryLabel(_countries, t.marketCode),
            ),
        ],
      );
      if (from == null || !mounted) return;
      final created = await repo.copy(from);
      if (!mounted) return;
      _open(AdminLeaseTemplateScreen(id: created.id, owner: widget.owner));
    } on ApiFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(_templateText(f))));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_allowed(context, widget.owner)) {
      return const AdminPageFrame(
        title: 'Sample templates',
        children: [
          RoleNoAccess(
            what: 'the sample templates',
            roles: AdminRoles.leaseTemplate,
          ),
        ],
      );
    }
    final items = _items;
    final owner = widget.owner;
    return AdminPageFrame(
      title: owner == null ? 'Sample templates' : 'Lease templates',
      onRefresh: _load,
      children: [
        if (owner == null)
          const AdminIntro(
            'Sample templates',
            'Starting points for leases, per country. Anyone can draft from an '
                'approved sample, and agencies and landlords copy them to '
                'design their own templates. A legal review is optional. '
                'Editing an approved sample starts its next version.',
          )
        else
          AdminIntro(
            owner.name,
            owner.canManage
                ? 'Your own lease templates. Write one, or copy a sample and '
                      'make it yours. Publish a template to offer it to '
                      'everyone here who drafts leases. Editing a published '
                      'template starts its next version.'
                : 'The lease templates of ${owner.name}. Its owner and '
                      'managers write and publish them.',
          ),
        if (_manages(owner))
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              FilledButton.icon(
                key: const Key('template-new'),
                onPressed: () =>
                    _open(AdminLeaseTemplateScreen(owner: widget.owner)),
                icon: const Icon(Icons.add),
                label: Text(owner == null ? 'New sample' : 'New template'),
              ),
              if (owner != null)
                OutlinedButton.icon(
                  key: const Key('template-copy'),
                  onPressed: _copy,
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copy a sample'),
                ),
            ],
          ),
        const SizedBox(height: Space.x4),
        ChipBar<String?>(
          label: 'Template status',
          choices: _statusChoicesFor(widget.owner),
          selected: _status,
          keyPrefix: 'template-status',
          onSelected: (value) => _filter(() => _status = value),
        ),
        SearchableSelectField<String>(
          key: const Key('template-market'),
          label: 'Country',
          anyLabel: 'Every country',
          value: _market,
          options: countryOptions(_countries),
          onChanged: (value) => _filter(() => _market = value),
        ),
        const SizedBox(height: Space.x4),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (items == null)
          const LoadingBlock('Loading the templates')
        else if (items.isEmpty)
          EmptyBlock(
            'No templates here',
            body: owner == null
                ? 'Change the filters, or write the first sample for a country.'
                : 'Change the filters. Nothing has been written here yet.',
            actionLabel: !_manages(owner)
                ? null
                : owner == null
                ? 'Write a sample'
                : 'Write a template',
            onAction: _manages(owner)
                ? () => _open(AdminLeaseTemplateScreen(owner: widget.owner))
                : null,
          )
        else
          for (final t in items) _row(t),
      ],
    );
  }

  Widget _row(LeaseTemplate t) {
    final status = templateStatus(t.status);
    final review = t.legalReview;
    return AdminRow(
      key: Key('template-${t.id}'),
      title: t.name,
      badges: [
        ToneBadge(_statusLabel(t, widget.owner), tone: status.tone),
        ToneBadge(t.marketCode),
        if (!t.isDraft && review != null && isSampleReview(review))
          const ToneBadge('Sample wording', tone: Tone.warning),
      ],
      lines: [
        MetaText(
          'Version ${t.version} · ${leaseKindLabel(t.leaseKind)} · '
          '${_countryLabel(_countries, t.marketCode)} · '
          '${plural(t.sections.length, 'section')} · '
          '${plural(t.optionalClauses.length, 'optional clause')}',
        ),
        if (widget.owner != null)
          MetaText('Updated ${formatWhen(t.updatedAt)}')
        else
          MetaText(
            '${review == null ? 'No legal review recorded' : 'Reviewed by ${review.reviewerName}, ${review.organisation}, ${review.reviewedOn}'}'
            ' · updated ${formatWhen(t.updatedAt)}',
          ),
      ],
      onTap: () =>
          _open(AdminLeaseTemplateScreen(id: t.id, owner: widget.owner)),
      trailing: OutlinedButton(
        key: Key('template-open-${t.id}'),
        onPressed: () =>
            _open(AdminLeaseTemplateScreen(id: t.id, owner: widget.owner)),
        child: Text(t.isRetired ? 'View' : 'Open'),
      ),
    );
  }
}

/// The fields of one section.
class _SectionFields {
  _SectionFields({String heading = '', String text = ''})
    : heading = TextEditingController(text: heading),
      text = TextEditingController(text: text);

  final TextEditingController heading;
  final TextEditingController text;
  final headingFocus = FocusNode();
  final textFocus = FocusNode();

  void dispose() {
    heading.dispose();
    text.dispose();
    headingFocus.dispose();
    textFocus.dispose();
  }
}

/// The fields of one optional clause.
class _ClauseFields {
  _ClauseFields({String code = '', String title = '', String text = ''})
    : code = TextEditingController(text: code),
      title = TextEditingController(text: title),
      text = TextEditingController(text: text);

  final TextEditingController code;
  final TextEditingController title;
  final TextEditingController text;
  final textFocus = FocusNode();

  void dispose() {
    code.dispose();
    title.dispose();
    text.dispose();
    textFocus.dispose();
  }
}

/// A new sample template, or the template [id]: its sections and optional
/// clauses, approving and retiring it, and its history.
class AdminLeaseTemplateScreen extends StatefulWidget {
  const AdminLeaseTemplateScreen({
    super.key,
    this.id,
    this.newVersion = false,
    this.owner,
  });

  /// The organisation whose template this is; null for a sample.
  final TemplateOwner? owner;

  final String? id;

  /// Opened just after a save started this version.
  final bool newVersion;

  @override
  State<AdminLeaseTemplateScreen> createState() =>
      _AdminLeaseTemplateScreenState();
}

class _AdminLeaseTemplateScreenState extends State<AdminLeaseTemplateScreen> {
  bool _started = false;
  bool _loading = true;
  Object? _error;
  List<Country> _countries = const [];
  LeaseTemplate? _template;
  List<LeaseTemplateEvent> _events = const [];
  List<LeaseVariable> _variables = const [];

  String? _market;
  String _kind = 'RESIDENTIAL';
  final _name = TextEditingController();
  final _description = TextEditingController();
  final List<_SectionFields> _sections = [];
  final List<_ClauseFields> _clauses = [];
  TextEditingController? _lastField;
  String _saved = '';

  bool _tried = false;
  Map<String, String> _errors = const {};
  Outcome? _outcome;
  bool _saving = false;
  bool _askedToSave = false;
  bool _pickFirst = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _description.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!_allowed(context, widget.owner)) return;
    adminCountries(_apiOf(context, widget.owner)).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    for (final s in _sections) {
      s.dispose();
    }
    for (final c in _clauses) {
      c.dispose();
    }
    super.dispose();
  }

  LeaseTemplatesAdmin get _repo => LeaseTemplatesAdmin(
    _apiOf(context, widget.owner),
    organisationId: widget.owner?.id,
  );

  /// How a template comes into use: a sample is approved, an organisation
  /// publishes its own.
  String get _inUse => widget.owner == null ? 'approved' : 'published';

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_tried) _errors = checkTemplate(_draft, _variableNames);
    });
  }

  Set<String> get _variableNames => {for (final v in _variables) v.name};

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final id = widget.id;
      if (id == null) {
        final list = await _repo.list();
        if (!mounted) return;
        setState(() {
          _variables = list.variables;
          _loading = false;
          _setSections([_SectionFields()]);
          _setClauses([]);
          _saved = _snapshot();
        });
      } else {
        final detail = await _repo.read(id);
        if (!mounted) return;
        setState(() {
          _variables = detail.variables;
          _events = detail.events;
          _loading = false;
          _fill(detail.template);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _watchSection(_SectionFields s) {
    s.heading.addListener(_changed);
    s.text.addListener(_changed);
    s.headingFocus.addListener(() {
      if (s.headingFocus.hasFocus) _lastField = s.heading;
    });
    s.textFocus.addListener(() {
      if (s.textFocus.hasFocus) _lastField = s.text;
    });
  }

  void _watchClause(_ClauseFields c) {
    c.code.addListener(_changed);
    c.title.addListener(_changed);
    c.text.addListener(_changed);
    c.textFocus.addListener(() {
      if (c.textFocus.hasFocus) _lastField = c.text;
    });
  }

  void _setSections(List<_SectionFields> list) {
    for (final s in _sections) {
      s.dispose();
    }
    _sections
      ..clear()
      ..addAll(list);
    list.forEach(_watchSection);
    _lastField = null;
  }

  void _setClauses(List<_ClauseFields> list) {
    for (final c in _clauses) {
      c.dispose();
    }
    _clauses
      ..clear()
      ..addAll(list);
    list.forEach(_watchClause);
  }

  void _fill(LeaseTemplate t) {
    _template = t;
    _market = t.marketCode;
    _kind = t.leaseKind;
    _name.text = t.name;
    _description.text = t.description ?? '';
    _setSections([
      for (final s in t.sections)
        _SectionFields(heading: s.heading, text: s.text),
    ]);
    _setClauses([
      for (final c in t.optionalClauses)
        _ClauseFields(code: c.code, title: c.title, text: c.text),
    ]);
    _saved = _snapshot();
  }

  TemplateDraft get _draft => TemplateDraft(
    marketCode: _market ?? '',
    name: _name.text,
    leaseKind: _kind,
    description: _description.text,
    sections: [
      for (final s in _sections) (heading: s.heading.text, text: s.text.text),
    ],
    clauses: [
      for (final c in _clauses)
        (code: c.code.text, title: c.title.text, text: c.text.text),
    ],
  );

  String _snapshot() => jsonEncode(_draft.createJson());

  bool get _dirty => _snapshot() != _saved;

  bool get _viewOnly {
    final t = _template;
    return !_manages(widget.owner) ||
        (t != null && (!t.canEdit || t.isRetired));
  }

  void _insert(LeaseVariable v) {
    final field = _lastField;
    if (field == null) {
      setState(() => _pickFirst = true);
      return;
    }
    setState(() => _pickFirst = false);
    final token = '{{${v.name}}}';
    final text = field.text;
    final sel = field.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    field.value = TextEditingValue(
      text: text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
  }

  // Saving.

  Future<void> _save() async {
    final t = _template;
    final errors = checkTemplate(_draft, _variableNames);
    setState(() {
      _tried = true;
      _errors = errors;
      _outcome = null;
      _askedToSave = false;
    });
    if (errors.isNotEmpty) return;
    if (t != null && t.isApproved) {
      final next = t.version + 1;
      ({LeaseTemplate template, bool newVersion})? saved;
      await showReasonDialog(
        context,
        title: 'Start version $next?',
        body:
            'Your changes become a new draft version. It is offered once it '
            'is $_inUse; until then this version stays in use.',
        confirmLabel: 'Save as a new version',
        busyLabel: 'Saving…',
        onConfirm: (_) async {
          try {
            saved = await _repo.edit(t.id, _draft);
            return null;
          } on ApiFailure catch (f) {
            if (f.fields.isNotEmpty && mounted) {
              setState(() => _errors = f.fields);
            }
            return DialogProblem(_templateText(f));
          }
        },
      );
      final answer = saved;
      if (answer == null || !mounted) return;
      replaceSetupScreen(
        context,
        AdminLeaseTemplateScreen(
          owner: widget.owner,
          id: answer.template.id,
          newVersion: answer.newVersion,
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      if (t == null) {
        final created = await _repo.create(_draft);
        if (!mounted) return;
        replaceSetupScreen(
          context,
          AdminLeaseTemplateScreen(id: created.id, owner: widget.owner),
        );
        return;
      }
      final saved = await _repo.edit(t.id, _draft);
      if (!mounted) return;
      if (saved.newVersion) {
        replaceSetupScreen(
          context,
          AdminLeaseTemplateScreen(
            id: saved.template.id,
            newVersion: true,
            owner: widget.owner,
          ),
        );
        return;
      }
      setState(() {
        _saving = false;
        _fill(saved.template);
        _tried = false;
        _outcome = done('The draft is saved.');
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (f.fields.isNotEmpty) {
          _errors = f.fields;
        } else {
          _outcome = _templateOutcome(f);
        }
      });
    }
  }

  Future<void> _approve() async {
    final t = _template!;
    if (_dirty) {
      setState(() => _askedToSave = true);
      return;
    }
    if (widget.owner != null) return _publish();
    final approved = await showDialog<LeaseTemplate>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ApproveDialog(
        template: t,
        approve: (review) => _repo.approve(t.id, review: review),
      ),
    );
    if (approved == null || !mounted) return;
    setState(() {
      _fill(approved);
      _outcome = done(
        'Approved. It is now offered for new leases in its country.',
      );
    });
    _reloadEvents();
  }

  Future<void> _publish() async {
    final t = _template!;
    LeaseTemplate? published;
    await showReasonDialog(
      context,
      title: 'Publish this template?',
      body:
          'It is offered to everyone at ${widget.owner!.name} who drafts '
          'leases. Any earlier published version of it is retired. Nobody '
          'reviews the wording for you: make sure it says what you mean.',
      confirmLabel: 'Publish',
      busyLabel: 'Publishing…',
      onConfirm: (_) async {
        try {
          published = await _repo.publish(t.id);
          return null;
        } on ApiFailure catch (f) {
          return DialogProblem(_templateText(f));
        }
      },
    );
    final now = published;
    if (now == null || !mounted) return;
    setState(() {
      _fill(now);
      _outcome = done('Published. It is now offered for new leases.');
    });
    _reloadEvents();
  }

  Future<void> _retire() async {
    final t = _template!;
    LeaseTemplate? retired;
    await showReasonDialog(
      context,
      title: 'Retire this template?',
      body:
          'It is no longer offered for new leases. Leases already made from '
          'it keep its wording.',
      confirmLabel: 'Retire it',
      busyLabel: 'Retiring…',
      danger: true,
      onConfirm: (_) async {
        try {
          retired = await _repo.retire(t.id);
          return null;
        } on ApiFailure catch (f) {
          return DialogProblem(_templateText(f));
        }
      },
    );
    final done_ = retired;
    if (done_ == null || !mounted) return;
    setState(() {
      _fill(done_);
      _outcome = done(
        'Retired. It is no longer offered for new leases; existing leases '
        'keep it.',
      );
    });
    _reloadEvents();
  }

  Future<void> _reloadEvents() async {
    final t = _template;
    if (t == null) return;
    try {
      final detail = await _repo.read(t.id);
      if (mounted) setState(() => _events = detail.events);
    } on ApiFailure {
      // The history is refreshed next time the template is opened.
    }
  }

  // The page.

  @override
  Widget build(BuildContext context) {
    final title = widget.owner != null
        ? (widget.id == null ? 'New template' : 'Lease template')
        : (widget.id == null ? 'New sample template' : 'Sample template');
    if (!_allowed(context, widget.owner)) {
      return AdminPageFrame(
        title: title,
        children: const [
          RoleNoAccess(
            what: 'the sample templates',
            roles: AdminRoles.leaseTemplate,
          ),
        ],
      );
    }
    return AdminPageFrame(
      title: title,
      children: [
        if (_error != null)
          LoadError(
            _error is ApiFailure &&
                    templateMessage(_error! as ApiFailure) != null
                ? (_error! as ApiFailure).withMessage(
                    templateMessage(_error! as ApiFailure)!,
                  )
                : _error!,
            onRetry: _load,
          )
        else if (_loading)
          const LoadingBlock('Loading the template')
        else
          ..._body(),
      ],
    );
  }

  List<Widget> _body() {
    final t = _template;
    final text = Theme.of(context).textTheme;
    final viewOnly = _viewOnly;
    return [
      Semantics(
        header: true,
        child: Text(
          t != null
              ? t.name
              : widget.owner == null
              ? 'New sample template'
              : 'New template',
          style: text.headlineSmall,
        ),
      ),
      if (t != null) ...[
        const SizedBox(height: Space.x2),
        Align(
          alignment: Alignment.centerLeft,
          child: ToneBadge(
            _statusLabel(t, widget.owner),
            tone: templateStatus(t.status).tone,
          ),
        ),
        const SizedBox(height: Space.x1),
        MetaText(
          'Version ${t.version} · ${_countryLabel(_countries, t.marketCode)} '
          '· by ${t.createdByName}, updated ${formatWhen(t.updatedAt)}',
        ),
      ],
      const SizedBox(height: Space.x3),
      if (t != null && !viewOnly && (t.isDraft || t.isApproved))
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Align(
            alignment: Alignment.centerLeft,
            child: t.isDraft
                ? OutlinedButton(
                    key: const Key('template-approve'),
                    onPressed: _saving ? null : _approve,
                    child: Text(widget.owner == null ? 'Approve…' : 'Publish…'),
                  )
                : TextButton(
                    key: const Key('template-retire'),
                    style: TextButton.styleFrom(
                      foregroundColor: context.colors.danger,
                    ),
                    onPressed: _saving ? null : _retire,
                    child: const Text('Retire'),
                  ),
          ),
        ),
      if (_askedToSave)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            widget.owner == null
                ? 'Save your changes before approving.'
                : 'Save your changes before publishing.',
            tone: Tone.warning,
          ),
        ),
      OutcomeNotice(_outcome),
      ..._alerts(t),
      if (t?.legalReview != null) _reviewCard(t!),
      ..._form(viewOnly),
      if (!viewOnly) _variablesCard(),
      if (!viewOnly) ..._saveRow(t),
      if (_events.isNotEmpty)
        AdminSection(
          title: 'History',
          children: [
            for (final e in _events)
              Padding(
                key: Key('template-event-${e.id}'),
                padding: const EdgeInsets.only(bottom: Space.x2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${templateEventLabel(e.action)} · ${e.actorName}'),
                    MetaText(formatWhen(e.at)),
                  ],
                ),
              ),
          ],
        ),
    ];
  }

  List<Widget> _alerts(LeaseTemplate? t) {
    Widget alert(String message, Tone tone, [String? detail]) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: Notice(message, tone: tone, detail: detail),
    );
    if (t == null) return const [];
    return [
      if ((!t.canEdit || !_manages(widget.owner)) && !t.isRetired)
        alert(
          'You can read this template but not change it.',
          Tone.info,
          widget.owner == null
              ? 'Only administrators change the sample templates.'
              : 'The owner and managers of ${widget.owner!.name} change '
                    'its templates.',
        ),
      if (t.isApproved && t.canEdit)
        alert(
          'This version is $_inUse and in use',
          Tone.info,
          'Saving changes starts version ${t.version + 1} as a draft. This '
              'version stays $_inUse until the new one is $_inUse.',
        ),
      if (widget.newVersion && t.isDraft)
        alert(
          'Version ${t.version} was created as a draft with your changes.',
          Tone.success,
          'It is offered once it is $_inUse. The earlier version stays in '
              'use until then.',
        ),
      if (t.isRetired)
        alert(
          'This version is retired. It can no longer be changed or offered.',
          Tone.warning,
        ),
    ];
  }

  Widget _reviewCard(LeaseTemplate t) {
    final r = t.legalReview!;
    final approved =
        '${t.approvedByName == null ? '' : ' · approved by ${t.approvedByName}'}'
        '${t.approvedAt == null ? '' : ' on ${formatDay(t.approvedAt)}'}';
    return AdminSection(
      key: const Key('template-review'),
      title: 'Legal review',
      children: [
        Text(
          '${r.reviewerName}, ${r.organisation}, reviewed on '
          '${r.reviewedOn}$approved',
        ),
        if ((r.note ?? '').isNotEmpty) ...[
          const SizedBox(height: Space.x1),
          Text(r.note!),
        ],
        if (isSampleReview(r)) ...[
          const SizedBox(height: Space.x2),
          const Align(
            alignment: Alignment.centerLeft,
            child: ToneBadge(
              'Sample wording: people drafting a lease are told so',
              tone: Tone.warning,
            ),
          ),
        ],
      ],
    );
  }

  Widget _errorLine(String? message) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: Space.x1),
          child: Text(message, style: TextStyle(color: context.colors.danger)),
        );

  List<Widget> _form(bool viewOnly) {
    final created = _template != null;
    final on = !viewOnly;
    return [
      SearchableSelectField<String>(
        key: const Key('template-form-market'),
        label: 'Country',
        anyLabel: 'Choose a country…',
        value: _market,
        enabled: on && !created,
        helperText: created ? 'It cannot change.' : null,
        options: countryOptions(_countries),
        onChanged: (value) => setState(() {
          _market = value;
          if (_tried) _errors = checkTemplate(_draft, _variableNames);
        }),
      ),
      _errorLine(_errors['market_code']),
      const SizedBox(height: Space.x3),
      SearchableSelectField<String>(
        key: const Key('template-form-kind'),
        label: 'Kind of lease',
        value: _kind,
        enabled: on,
        options: [
          for (final e in leaseKindLabels.entries) SelectOption(e.key, e.value),
        ],
        onChanged: (value) {
          if (value != null) setState(() => _kind = value);
        },
      ),
      _errorLine(_errors['lease_kind']),
      const SizedBox(height: Space.x3),
      TextField(
        key: const Key('template-form-name'),
        controller: _name,
        enabled: on,
        decoration: InputDecoration(
          labelText: 'Name',
          errorText: _errors['name'],
          errorMaxLines: 3,
        ),
      ),
      const SizedBox(height: Space.x3),
      TextField(
        key: const Key('template-form-description'),
        controller: _description,
        enabled: on,
        minLines: 2,
        maxLines: 5,
        decoration: InputDecoration(
          labelText: 'Description (optional)',
          helperText: 'For the people choosing a template.',
          errorText: _errors['description'],
          errorMaxLines: 3,
        ),
      ),
      const SizedBox(height: Space.x4),
      AdminSection(
        title: 'Sections',
        children: [
          const Text(
            'In order. Plain text: line breaks are kept. Use the variables '
            'below for the details of each lease.',
          ),
          _errorLine(_errors['sections']),
          const SizedBox(height: Space.x3),
          for (var i = 0; i < _sections.length; i++) _sectionFields(i, on),
          if (on)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('template-add-section'),
                onPressed: _sections.length >= _maxSections
                    ? null
                    : () => setState(() {
                        final s = _SectionFields();
                        _watchSection(s);
                        _sections.add(s);
                        if (_tried) {
                          _errors = checkTemplate(_draft, _variableNames);
                        }
                      }),
                icon: const Icon(Icons.add),
                label: const Text('Add a section'),
              ),
            ),
        ],
      ),
      AdminSection(
        title: 'Optional clauses',
        children: [
          const Text('The person drafting a lease ticks the ones it includes.'),
          _errorLine(_errors['optional_clauses']),
          const SizedBox(height: Space.x3),
          for (var i = 0; i < _clauses.length; i++) _clauseFields(i, on),
          if (on)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('template-add-clause'),
                onPressed: _clauses.length >= _maxClauses
                    ? null
                    : () => setState(() {
                        final c = _ClauseFields();
                        _watchClause(c);
                        _clauses.add(c);
                      }),
                icon: const Icon(Icons.add),
                label: const Text('Add an optional clause'),
              ),
            ),
        ],
      ),
    ];
  }

  void _move(int i, int to) => setState(() {
    final s = _sections.removeAt(i);
    _sections.insert(to, s);
    if (_tried) _errors = checkTemplate(_draft, _variableNames);
  });

  Widget _sectionFields(int i, bool on) {
    final s = _sections[i];
    final n = i + 1;
    return Padding(
      key: ObjectKey(s),
      padding: const EdgeInsets.only(bottom: Space.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Section $n',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (on) ...[
                IconButton(
                  key: Key('template-section-up-$i'),
                  tooltip: 'Move section $n up',
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: i == 0 ? null : () => _move(i, i - 1),
                ),
                IconButton(
                  key: Key('template-section-down-$i'),
                  tooltip: 'Move section $n down',
                  icon: const Icon(Icons.arrow_downward),
                  onPressed: i == _sections.length - 1
                      ? null
                      : () => _move(i, i + 1),
                ),
                IconButton(
                  key: Key('template-section-remove-$i'),
                  tooltip: 'Remove section $n',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _sections.length <= 1
                      ? null
                      : () => setState(() {
                          final gone = _sections.removeAt(i);
                          if (_lastField == gone.heading ||
                              _lastField == gone.text) {
                            _lastField = null;
                          }
                          gone.dispose();
                          if (_tried) {
                            _errors = checkTemplate(_draft, _variableNames);
                          }
                        }),
                ),
              ],
            ],
          ),
          TextField(
            key: Key('template-section-heading-$i'),
            controller: s.heading,
            focusNode: s.headingFocus,
            enabled: on,
            decoration: InputDecoration(
              labelText: 'Heading',
              errorText: _errors['sections[$i].heading'],
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: Space.x2),
          TextField(
            key: Key('template-section-text-$i'),
            controller: s.text,
            focusNode: s.textFocus,
            enabled: on,
            minLines: 3,
            maxLines: 12,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: 'Text',
              alignLabelWithHint: true,
              errorText: _errors['sections[$i].text'],
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _clauseFields(int i, bool on) {
    final c = _clauses[i];
    final n = i + 1;
    return Padding(
      key: ObjectKey(c),
      padding: const EdgeInsets.only(bottom: Space.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Clause $n',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (on)
                IconButton(
                  key: Key('template-clause-remove-$i'),
                  tooltip: 'Remove clause $n',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    final gone = _clauses.removeAt(i);
                    if (_lastField == gone.text) _lastField = null;
                    gone.dispose();
                    if (_tried) _errors = checkTemplate(_draft, _variableNames);
                  }),
                ),
            ],
          ),
          TextField(
            key: Key('template-clause-code-$i'),
            controller: c.code,
            enabled: on,
            inputFormatters: const [UpperCaseFormatter()],
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: 'Code',
              errorText: _errors['optional_clauses[$i].code'],
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: Space.x2),
          TextField(
            key: Key('template-clause-title-$i'),
            controller: c.title,
            enabled: on,
            decoration: InputDecoration(
              labelText: 'Title',
              errorText: _errors['optional_clauses[$i].title'],
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: Space.x2),
          TextField(
            key: Key('template-clause-text-$i'),
            controller: c.text,
            focusNode: c.textFocus,
            enabled: on,
            minLines: 2,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: 'Text',
              alignLabelWithHint: true,
              errorText: _errors['optional_clauses[$i].text'],
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _variablesCard() => AdminSection(
    key: const Key('template-variables'),
    title: 'Variables',
    children: [
      const Text(
        'Click in a heading or text, then choose one to put {{variable}} '
        'there. Only these can be used.',
      ),
      const SizedBox(height: Space.x2),
      if (_pickFirst)
        const Padding(
          padding: EdgeInsets.only(bottom: Space.x2),
          child: Notice(
            'Click in a heading or text first, then choose the variable to '
            'put there.',
            tone: Tone.info,
          ),
        ),
      for (final v in _variables)
        // Keeps the focus (and caret) in the field being written.
        ExcludeFocus(
          child: Padding(
            padding: const EdgeInsets.only(bottom: Space.x2),
            child: OutlinedButton(
              key: Key('template-variable-${v.name}'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(Space.x3),
              ),
              onPressed: () => _insert(v),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '{{${v.name}}}',
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  if (v.description.isNotEmpty) Text(v.description),
                  if (v.example.isNotEmpty) MetaText('e.g. ${v.example}'),
                ],
              ),
            ),
          ),
        ),
    ],
  );

  List<Widget> _saveRow(LeaseTemplate? t) => [
    if (_dirty && t != null)
      const Padding(
        padding: EdgeInsets.only(bottom: Space.x2),
        child: MetaText('Changes not saved yet'),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton(
        key: const Key('template-save'),
        onPressed: _saving ? null : _save,
        child: Text(
          _saving
              ? 'Saving…'
              : t == null
              ? 'Create the draft'
              : t.isApproved
              ? 'Save as version ${t.version + 1}'
              : 'Save the draft',
        ),
      ),
    ),
    const SizedBox(height: Space.x4),
  ];
}

/// Approving a draft, with an optional legal review.
class _ApproveDialog extends StatefulWidget {
  const _ApproveDialog({required this.template, required this.approve});

  final LeaseTemplate template;
  final Future<LeaseTemplate> Function(LegalReview? review) approve;

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  final _reviewer = TextEditingController();
  final _organisation = TextEditingController();
  final _note = TextEditingController();
  late String? _day = isoDay(_today);
  bool _record = false;
  bool _busy = false;
  Map<String, String> _errors = const {};
  String? _problem;

  DateTime get _today {
    final now = DateTime.now();
    return DateTime.utc(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _reviewer.dispose();
    _organisation.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    LegalReview? review;
    if (_record) {
      final errors = checkLegalReview(
        reviewer: _reviewer.text,
        organisation: _organisation.text,
        reviewedOn: _day ?? '',
        note: _note.text,
        today: _today,
      );
      setState(() {
        _errors = errors;
        _problem = null;
      });
      if (errors.isNotEmpty) return;
      review = LegalReview(
        reviewerName: _reviewer.text.trim(),
        organisation: _organisation.text.trim(),
        reviewedOn: _day!,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      );
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final approved = await widget.approve(review);
      if (mounted) Navigator.of(context).pop(approved);
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (f.fields.isNotEmpty) {
          _errors = {
            for (final e in f.fields.entries)
              e.key.replaceFirst('legal_review.', ''): e.value,
          };
        } else {
          _problem = _templateText(f);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.template;
    return AlertDialog(
      title: Text('Approve version ${t.version}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'It is then offered as a sample in ${t.marketCode}, for anyone to '
            'draft from or copy. Any earlier approved version of this sample '
            'is retired at the same time; leases made from it keep their '
            'wording.',
          ),
          const SizedBox(height: Space.x3),
          CheckboxListTile(
            key: const Key('approve-record'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _record,
            onChanged: _busy
                ? null
                : (value) => setState(() => _record = value ?? false),
            title: const Text('Record a legal review'),
            subtitle: const Text(
              'Optional: who reviewed the wording, shown with the sample.',
            ),
          ),
          if (_record) ...[
            TextField(
              key: const Key('approve-reviewer'),
              controller: _reviewer,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Reviewed by',
                errorText: _errors['reviewer_name'],
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: Space.x2),
            TextField(
              key: const Key('approve-organisation'),
              controller: _organisation,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Firm or organisation',
                errorText: _errors['organisation'],
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: Space.x2),
            DayField(
              key: const Key('approve-reviewed-on'),
              label: 'Reviewed on',
              value: _day,
              last: _today,
              enabled: !_busy,
              error: _errors['reviewed_on'],
              onChanged: (value) => setState(() => _day = value),
            ),
            const SizedBox(height: Space.x2),
            TextField(
              key: const Key('approve-note'),
              controller: _note,
              enabled: !_busy,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'Note (optional)',
                helperText: 'Shown with the template.',
                errorText: _errors['note'],
                errorMaxLines: 3,
              ),
            ),
          ],
          if (_problem != null) ...[
            const SizedBox(height: Space.x3),
            Notice(_problem!, tone: Tone.danger),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const Key('approve-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('approve-confirm'),
          onPressed: _busy ? null : _confirm,
          child: Text(_busy ? 'Approving…' : 'Approve'),
        ),
      ],
    );
  }
}
