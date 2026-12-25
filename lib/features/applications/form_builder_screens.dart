import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/searchable_select.dart';
import '../admin/kit/admin_countries.dart';
import '../workspace/workspace.dart';
import 'form_builder.dart';

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.fields.isNotEmpty
    ? failure.fields.entries.map((e) => '${e.key}: ${e.value}').join('. ')
    : failure.message;

BadgeTone _tone(String status) => switch (status) {
  'PUBLISHED' => BadgeTone.success,
  'DRAFT' => BadgeTone.accent,
  _ => BadgeTone.neutral,
};

/// Its owner and managers design an organisation's forms; agents read them.
bool managesForms(WorkOrganisation o) =>
    o.role == 'OWNER' || o.role == 'MANAGER';

/// The application forms of the person's organisations.
class FormsScreen extends StatefulWidget {
  const FormsScreen({super.key});

  @override
  State<FormsScreen> createState() => _FormsScreenState();
}

class _FormsScreenState extends State<FormsScreen> {
  Future<void>? _load;
  List<WorkOrganisation> _organisations = const [];
  WorkOrganisation? _org;
  List<BuilderForm> _forms = const [];

  Future<void> _read() async {
    final services = AppScope.of(context);
    final workspace = await services.workspace.load();
    _organisations = [
      for (final o in workspace.organisations)
        if (o.canManageListings) o,
    ];
    _org =
        _organisations.where((o) => o.id == _org?.id).firstOrNull ??
        _organisations.firstOrNull;
    _forms = _org == null ? const [] : await services.forms.list(_org!.id);
    if (mounted) setState(() {});
  }

  void _reload() => setState(() {
    _load = _read();
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  Future<void> _open([String? id]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FormEditorScreen(organisation: _org!, id: id),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final org = _org;
    return Scaffold(
      appBar: AppBar(title: const Text('Application forms')),
      floatingActionButton: org != null && managesForms(org)
          ? FloatingActionButton.extended(
              key: const Key('form-new'),
              onPressed: _open,
              icon: const Icon(Icons.add),
              label: const Text('New form'),
            )
          : null,
      body: AsyncView<void>(
        future: _load!,
        onRetry: _reload,
        builder: (context, _) {
          if (org == null) {
            return const MessageView(
              key: Key('forms-none'),
              icon: Icons.assignment_outlined,
              title: 'No forms to design here',
              body:
                  'Application forms belong to an agency or company that '
                  'manages listings.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.x4,
              Space.x4,
              Space.x4,
              96,
            ),
            children: [
              if (_organisations.length > 1) ...[
                SearchableSelectField<String>(
                  key: const Key('forms-organisation'),
                  label: 'Organisation',
                  options: [
                    for (final o in _organisations) SelectOption(o.id, o.name),
                  ],
                  value: org.id,
                  onChanged: (id) {
                    _org = _organisations.firstWhere((o) => o.id == id);
                    _reload();
                  },
                ),
                const SizedBox(height: Space.x3),
              ],
              Text(
                managesForms(org)
                    ? 'The questions people answer when they apply for a '
                          'listing. Publish a form, then choose it on a '
                          'listing to take applications.'
                    : 'The forms of ${org.name}. Its owner and managers '
                          'design them.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Space.x3),
              if (_forms.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x5),
                  child: Text(
                    'No forms yet.',
                    key: const Key('forms-empty'),
                    style: text.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final f in _forms)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: BrandCard(
                    key: Key('form-${f.id}'),
                    onTap: () => _open(f.id),
                    child: Padding(
                      padding: const EdgeInsets.all(Space.x4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: Space.x2,
                            runSpacing: Space.x1,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(f.name, style: text.titleMedium),
                              AppBadge(f.statusLabel, tone: _tone(f.status)),
                            ],
                          ),
                          Text(
                            [
                              'Version ${f.version}',
                              f.marketCode,
                              '${f.fields.length} '
                                  '${f.fields.length == 1 ? 'question' : 'questions'}',
                              if (f.submissions > 0)
                                '${f.submissions} '
                                    '${f.submissions == 1 ? 'application' : 'applications'}',
                            ].join(' · '),
                            style: text.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A form: its details, sections and questions; save, publish and retire.
class FormEditorScreen extends StatefulWidget {
  const FormEditorScreen({super.key, required this.organisation, this.id});

  final WorkOrganisation organisation;

  /// Null for a new form.
  final String? id;

  @override
  State<FormEditorScreen> createState() => _FormEditorScreenState();
}

class _FormEditorScreenState extends State<FormEditorScreen> {
  Future<void>? _load;
  late BuilderForm _form;
  List<Country> _countries = const [];
  final _name = TextEditingController();
  final _purpose = TextEditingController();
  final _privacy = TextEditingController();
  final _retention = TextEditingController();
  bool _busy = false;
  List<String> _problems = const [];
  ({String message, bool ok})? _note;

  FormsRepository get _repo => AppScope.of(context).forms;
  String get _org => widget.organisation.id;

  bool get _readOnly =>
      !managesForms(widget.organisation) ||
      !_form.canEdit ||
      _form.status == 'RETIRED';

  Future<void> _read() async {
    final services = AppScope.of(context);
    adminCountries(services.api).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
    final id = widget.id;
    _fill(
      id == null
          ? BuilderForm(
              marketCode: widget.organisation.marketCode,
              sections: [BuilderSection(key: 'section', title: 'About you')],
            )
          : await services.forms.get(_org, id),
    );
  }

  void _fill(BuilderForm form) {
    _form = form;
    _name.text = form.name;
    _purpose.text = form.purpose;
    _privacy.text = form.privacyNotice;
    _retention.text = '${form.retentionDays ?? ''}';
  }

  void _take() {
    _form
      ..name = _name.text
      ..purpose = _purpose.text
      ..privacyNotice = _privacy.text
      ..retentionDays = int.tryParse(_retention.text.trim());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    _name.dispose();
    _purpose.dispose();
    _privacy.dispose();
    _retention.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    _take();
    final problems = _form.problems();
    setState(() {
      _problems = problems;
      _note = null;
    });
    if (problems.isNotEmpty) return false;
    setState(() => _busy = true);
    try {
      final id = _form.id;
      String message;
      if (id == null) {
        _fill(await _repo.create(_org, _form));
        message = 'The draft is saved.';
      } else {
        final saved = await _repo.update(_org, id, _form);
        _fill(saved.form);
        message = saved.newVersion
            ? 'Your changes are saved as version ${saved.form.version}, a '
                  'draft. The published version stays in use until you '
                  'publish this one.'
            : 'Saved.';
      }
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _note = (message: message, ok: true);
      });
      return true;
    } on ApiFailure catch (failure) {
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _note = (message: _plain(failure), ok: false);
      });
      return false;
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              key: const Key('form-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _act(
    Future<BuilderForm> Function(String id) action,
    String done,
  ) async {
    setState(() => _busy = true);
    try {
      final form = await action(_form.id!);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _fill(form);
        _note = (message: done, ok: true);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  Future<void> _publish() async {
    if (!await _save() || !mounted) return;
    if (!await _confirm(
          'Publish this form?',
          'It can then be chosen on listings to take applications. Once '
              'someone has applied on it, this version can no longer '
              'change: edits start a new version.',
          'Publish',
        ) ||
        !mounted) {
      return;
    }
    await _act((id) => _repo.publish(_org, id), 'Published.');
  }

  Future<void> _retire() async {
    if (!await _confirm(
          'Retire this form?',
          'Listings that use it stop taking applications. Applications '
              'already made keep their answers.',
          'Retire',
        ) ||
        !mounted) {
      return;
    }
    await _act((id) => _repo.retire(_org, id), 'Retired.');
  }

  Future<void> _editField(BuilderSection section, [BuilderField? field]) async {
    BuilderField? draft = field?.copy();
    if (draft == null) {
      final type = await showSelectSheet<String>(
        context,
        title: 'What kind of question?',
        options: [
          for (final e in fieldTypeLabels.entries) SelectOption(e.key, e.value),
        ],
      );
      if (type == null || !mounted) return;
      draft = BuilderField.ofType(type, _form.usedKeys);
    }
    final at = field ?? draft;
    final before = field == null
        ? [
            for (final s in _form.sections.takeWhile(
              (s) => !identical(s, section),
            ))
              ...s.fields,
            ...section.fields,
          ].where((f) => isChoiceType(f.type)).toList()
        : _form.choicesBefore(at);
    final edited = await Navigator.of(context).push<BuilderField>(
      MaterialPageRoute(
        builder: (_) => _FieldEditor(
          field: draft!,
          isNew: field == null,
          choicesBefore: before,
          otherKeys: {
            for (final k in _form.usedKeys)
              if (k != field?.key) k,
          },
        ),
      ),
    );
    if (edited == null || !mounted) return;
    setState(() {
      if (field == null) {
        section.fields.add(edited);
      } else {
        section.fields[section.fields.indexOf(field)] = edited;
      }
    });
  }

  void _move<T>(List<T> list, int from, int by) {
    final to = from + by;
    if (to < 0 || to >= list.length) return;
    setState(() => list.insert(to, list.removeAt(from)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.id == null ? 'New form' : 'Application form'),
    ),
    body: AsyncView<void>(
      future: _load!,
      onRetry: () => setState(() {
        _load = _read();
      }),
      builder: (context, _) => _body(context),
    ),
  );

  Widget _body(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    final f = _form;
    final on = !_readOnly && !_busy;
    return ListView(
      padding: const EdgeInsets.all(Space.x4),
      children: [
        if (f.id != null)
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppBadge(
                f.statusLabel,
                key: const Key('form-status'),
                tone: _tone(f.status),
              ),
              Text('Version ${f.version}', style: text.bodySmall),
              if (f.submissions > 0)
                Text(
                  '${f.submissions} '
                  '${f.submissions == 1 ? 'application' : 'applications'}',
                  style: text.bodySmall,
                ),
            ],
          ),
        if (_readOnly) ...[
          const SizedBox(height: Space.x2),
          Text(
            f.status == 'RETIRED'
                ? 'This version is retired. It can no longer be changed or '
                      'used.'
                : 'You can read this form but not change it. The owner and '
                      'managers of ${widget.organisation.name} design its '
                      'forms.',
            key: const Key('form-read-only'),
            style: text.bodyMedium,
          ),
        ] else if (f.status == 'PUBLISHED') ...[
          const SizedBox(height: Space.x2),
          Text(
            'This version is published and in use. Saving changes starts '
            'version ${f.version + 1} as a draft.',
            style: text.bodyMedium,
          ),
        ],
        for (final w in f.warnings)
          Padding(
            padding: const EdgeInsets.only(top: Space.x2),
            child: Container(
              padding: const EdgeInsets.all(Space.x3),
              decoration: BoxDecoration(
                color: c.warningSoft,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Text(w, style: text.bodyMedium),
            ),
          ),
        if (_note case final note?) ...[
          const SizedBox(height: Space.x3),
          Semantics(
            liveRegion: true,
            child: Text(
              note.message,
              key: const Key('form-note'),
              style: text.bodyLarge?.copyWith(
                color: note.ok ? null : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        if (_problems.isNotEmpty) ...[
          const SizedBox(height: Space.x3),
          Semantics(
            liveRegion: true,
            child: Container(
              key: const Key('form-problems'),
              padding: const EdgeInsets.all(Space.x3),
              decoration: BoxDecoration(
                color: c.dangerSoft,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Before this can be saved:', style: text.titleSmall),
                  for (final p in _problems)
                    Text('• $p', style: text.bodyMedium),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: Space.x4),
        const SectionHeading('About the form'),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('form-name'),
          controller: _name,
          enabled: on,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        SearchableSelectField<String>(
          key: ValueKey('form-market-${f.marketCode}-${_countries.length}'),
          label: 'Country',
          enabled: on,
          options: countryOptions(_countries),
          value: f.marketCode.isEmpty ? null : f.marketCode,
          onChanged: (v) => setState(() => f.marketCode = v ?? ''),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('form-purpose'),
          controller: _purpose,
          enabled: on,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'What the answers are used for',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('form-privacy'),
          controller: _privacy,
          enabled: on,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'Privacy notice',
            helperText: 'Applicants read this before they answer.',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('form-retention'),
          controller: _retention,
          enabled: on,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Keep answers for (days)',
            helperText:
                '$retentionMin to $retentionMax, counted from when an '
                'application is decided or withdrawn.',
            helperMaxLines: 3,
          ),
        ),
        for (final (si, section) in f.sections.indexed) ...[
          const SizedBox(height: Space.x5),
          Row(
            children: [
              Expanded(child: SectionHeading('Section ${si + 1}')),
              if (!_readOnly) ...[
                IconButton(
                  key: Key('section-up-$si'),
                  tooltip: 'Move section ${si + 1} up',
                  onPressed: on && si > 0
                      ? () => _move(f.sections, si, -1)
                      : null,
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  key: Key('section-down-$si'),
                  tooltip: 'Move section ${si + 1} down',
                  onPressed: on && si < f.sections.length - 1
                      ? () => _move(f.sections, si, 1)
                      : null,
                  icon: const Icon(Icons.arrow_downward),
                ),
                IconButton(
                  key: Key('section-remove-$si'),
                  tooltip: 'Remove section ${si + 1} and its questions',
                  onPressed: on
                      ? () => setState(() => f.sections.removeAt(si))
                      : null,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          ),
          TextFormField(
            key: ValueKey('section-title-${section.key}'),
            initialValue: section.title,
            enabled: on,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Title'),
            onChanged: (v) => section.title = v,
          ),
          TextFormField(
            key: ValueKey('section-description-${section.key}'),
            initialValue: section.description,
            enabled: on,
            maxLines: null,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
            ),
            onChanged: (v) => section.description = v,
          ),
          const SizedBox(height: Space.x2),
          for (final (fi, field) in section.fields.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x2),
              child: BrandCard(
                key: Key('question-${field.key}'),
                onTap: _readOnly ? null : () => _editField(section, field),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.x3,
                    Space.x2,
                    Space.x1,
                    Space.x2,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              field.label.isEmpty
                                  ? '(no label yet)'
                                  : field.label,
                              style: text.titleSmall,
                            ),
                            Text(
                              [
                                fieldTypeLabels[field.type] ?? field.type,
                                field.required ? 'required' : 'optional',
                                if (field.showIfField != null &&
                                    field.showIfValues.isNotEmpty)
                                  'shown sometimes',
                              ].join(' · '),
                              style: text.bodySmall?.copyWith(color: c.muted),
                            ),
                          ],
                        ),
                      ),
                      if (!_readOnly) ...[
                        IconButton(
                          key: Key('question-up-${field.key}'),
                          tooltip: 'Move “${field.label}” up',
                          onPressed: on && fi > 0
                              ? () => _move(section.fields, fi, -1)
                              : null,
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          key: Key('question-down-${field.key}'),
                          tooltip: 'Move “${field.label}” down',
                          onPressed: on && fi < section.fields.length - 1
                              ? () => _move(section.fields, fi, 1)
                              : null,
                          icon: const Icon(Icons.arrow_downward),
                        ),
                        IconButton(
                          key: Key('question-remove-${field.key}'),
                          tooltip: 'Remove “${field.label}”',
                          onPressed: on
                              ? () =>
                                    setState(() => section.fields.removeAt(fi))
                              : null,
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          if (!_readOnly)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: Key('question-add-$si'),
                onPressed: on ? () => _editField(section) : null,
                icon: const Icon(Icons.add),
                label: const Text('Add a question'),
              ),
            ),
        ],
        if (!_readOnly) ...[
          const SizedBox(height: Space.x4),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('section-add'),
              onPressed: on
                  ? () => setState(
                      () => f.sections.add(
                        BuilderSection(key: uniqueKey('section', f.usedKeys)),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.playlist_add),
              label: const Text('Add a section'),
            ),
          ),
          const SizedBox(height: Space.x4),
          FilledButton(
            key: const Key('form-save'),
            onPressed: on ? _save : null,
            child: Text(
              _busy
                  ? 'Saving…'
                  : f.id == null
                  ? 'Create the draft'
                  : f.status == 'PUBLISHED'
                  ? 'Save as version ${f.version + 1}'
                  : 'Save the draft',
            ),
          ),
          if (f.id != null && f.status == 'DRAFT') ...[
            const SizedBox(height: Space.x2),
            OutlinedButton(
              key: const Key('form-publish'),
              onPressed: on ? _publish : null,
              child: const Text('Save and publish…'),
            ),
          ],
          if (f.status == 'PUBLISHED') ...[
            const SizedBox(height: Space.x2),
            TextButton(
              key: const Key('form-retire'),
              onPressed: on ? _retire : null,
              child: const Text('Retire this form'),
            ),
          ],
        ],
        const SizedBox(height: Space.x6),
      ],
    );
  }
}

/// One question: its words, kind, limits, choices and when it shows.
class _FieldEditor extends StatefulWidget {
  const _FieldEditor({
    required this.field,
    required this.isNew,
    required this.choicesBefore,
    required this.otherKeys,
  });

  final BuilderField field;
  final bool isNew;
  final List<BuilderField> choicesBefore;
  final Set<String> otherKeys;

  @override
  State<_FieldEditor> createState() => _FieldEditorState();
}

class _FieldEditorState extends State<_FieldEditor> {
  late final BuilderField _f = widget.field;
  String? _problem;

  /// A question takes its key from its label until it is first saved.
  void _done() {
    if (_f.label.trim().isEmpty) {
      return setState(() => _problem = 'Write the question.');
    }
    if (widget.isNew) {
      _f.key = uniqueKey(keyFromLabel(_f.label), widget.otherKeys);
    }
    if (isChoiceType(_f.type)) {
      if (_f.options.length < 2 ||
          _f.options.any((o) => o.label.trim().isEmpty)) {
        return setState(
          () => _problem = 'Give at least 2 choices, each with words.',
        );
      }
      // A new choice takes its value from its words.
      final taken = <String>{};
      for (final o in _f.options) {
        if (o.value.isEmpty) {
          o.value = uniqueKey(keyFromLabel(o.label), [
            ...taken,
            ..._f.options.map((x) => x.value),
          ]);
        }
        taken.add(o.value);
      }
    }
    if (_f.type == 'file' && _f.accept.isEmpty) {
      return setState(() => _problem = 'Choose at least one file type.');
    }
    Navigator.pop(context, _f);
  }

  Widget _number(
    String key,
    String label,
    num? value,
    void Function(num?) set, {
    String? helper,
  }) => Padding(
    padding: const EdgeInsets.only(top: Space.x3),
    child: TextFormField(
      key: Key('question-$key'),
      initialValue: value == null ? '' : '$value',
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(labelText: label, helperText: helper),
      onChanged: (v) => set(num.tryParse(v.trim())),
    ),
  );

  Widget _day(
    String key,
    String label,
    String? value,
    void Function(String?) set,
  ) => Padding(
    padding: const EdgeInsets.only(top: Space.x3),
    child: TextFormField(
      key: Key('question-$key'),
      initialValue: value ?? '',
      keyboardType: TextInputType.datetime,
      decoration: InputDecoration(labelText: label, hintText: 'YYYY-MM-DD'),
      onChanged: (v) => set(
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v.trim()) ? v.trim() : null,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final f = _f;
    final target = widget.choicesBefore
        .where((c) => c.key == f.showIfField)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New question' : 'Question'),
        actions: [
          TextButton(
            key: const Key('question-done'),
            onPressed: _done,
            child: const Text('Done'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          if (_problem != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: Text(
                  _problem!,
                  key: const Key('question-problem'),
                  style: text.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ),
          TextFormField(
            key: const Key('question-label'),
            initialValue: f.label,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Question'),
            onChanged: (v) => f.label = v,
          ),
          TextFormField(
            key: const Key('question-help'),
            initialValue: f.help,
            maxLines: null,
            decoration: const InputDecoration(
              labelText: 'Help text (optional)',
            ),
            onChanged: (v) => f.help = v,
          ),
          const SizedBox(height: Space.x3),
          SearchableSelectField<String>(
            key: ValueKey('question-type-${f.type}'),
            label: 'Kind of answer',
            options: [
              for (final e in fieldTypeLabels.entries)
                SelectOption(e.key, e.value),
            ],
            value: f.type,
            onChanged: (v) => setState(() => f.changeType(v ?? f.type)),
          ),
          SwitchListTile(
            key: const Key('question-required'),
            contentPadding: EdgeInsets.zero,
            title: const Text('An answer is required'),
            value: f.required,
            onChanged: (v) => setState(() => f.required = v),
          ),
          if (isTextType(f.type)) ...[
            _number(
              'min-length',
              'Shortest answer (characters)',
              f.minLength,
              (v) => f.minLength = v?.toInt(),
            ),
            _number(
              'max-length',
              'Longest answer (characters)',
              f.maxLength,
              (v) => f.maxLength = v?.toInt(),
              helper:
                  'Up to ${f.type == 'short_text' ? shortTextCap : longTextCap}.',
            ),
          ],
          if (f.type == 'number') ...[
            _number('min', 'Smallest value', f.min, (v) => f.min = v),
            _number('max', 'Largest value', f.max, (v) => f.max = v),
          ],
          if (f.type == 'date') ...[
            _day('min-date', 'Earliest day', f.minDate, (v) => f.minDate = v),
            _day('max-date', 'Latest day', f.maxDate, (v) => f.maxDate = v),
          ],
          if (isChoiceType(f.type)) ...[
            const SizedBox(height: Space.x3),
            Text('Choices', style: text.titleSmall),
            for (final (i, o) in f.options.indexed)
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: ValueKey('option-$i-${f.options.length}-${o.value}'),
                      initialValue: o.label,
                      decoration: InputDecoration(labelText: 'Choice ${i + 1}'),
                      onChanged: (v) => o.label = v,
                    ),
                  ),
                  IconButton(
                    key: Key('option-remove-$i'),
                    tooltip: 'Remove choice ${i + 1}',
                    onPressed: () => setState(() => f.options.removeAt(i)),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('option-add'),
                onPressed: () =>
                    setState(() => f.options.add(BuilderOption('', ''))),
                icon: const Icon(Icons.add),
                label: const Text('Add a choice'),
              ),
            ),
            if (f.type == 'multiple_choice') ...[
              _number(
                'min',
                'Fewest choices',
                f.min,
                (v) => f.min = v?.toInt(),
              ),
              _number('max', 'Most choices', f.max, (v) => f.max = v?.toInt()),
            ],
          ],
          if (f.type == 'file') ...[
            const SizedBox(height: Space.x3),
            Text('File types taken', style: text.titleSmall),
            Wrap(
              spacing: Space.x2,
              children: [
                for (final e in fileTypeLabels.entries)
                  FilterChip(
                    key: Key('accept-${e.key}'),
                    label: Text(e.value),
                    selected: f.accept.contains(e.key),
                    onSelected: (on) => setState(
                      () => on ? f.accept.add(e.key) : f.accept.remove(e.key),
                    ),
                  ),
              ],
            ),
            _number(
              'max-files',
              'Most files',
              f.maxFiles,
              (v) => f.maxFiles = v?.toInt() ?? 1,
              helper: '1 to $maxFormFiles, each up to 10 MB.',
            ),
          ],
          if (widget.choicesBefore.isNotEmpty) ...[
            const SizedBox(height: Space.x4),
            SearchableSelectField<String>(
              key: ValueKey('question-show-if-${f.showIfField}'),
              label: 'Show this question',
              anyLabel: 'Always',
              helperText:
                  'Or only when an earlier question has a certain answer.',
              options: [
                for (final c in widget.choicesBefore)
                  SelectOption(
                    c.key,
                    'When “${c.label.isEmpty ? c.key : c.label}” is…',
                  ),
              ],
              value: target?.key,
              onChanged: (v) => setState(() {
                f.showIfField = v;
                f.showIfValues = [];
              }),
            ),
            if (target != null)
              Wrap(
                spacing: Space.x2,
                children: [
                  for (final o in target.options)
                    FilterChip(
                      key: Key('show-if-${o.value}'),
                      label: Text(o.label),
                      selected: f.showIfValues.contains(o.value),
                      onSelected: (on) => setState(
                        () => on
                            ? f.showIfValues.add(o.value)
                            : f.showIfValues.remove(o.value),
                      ),
                    ),
                ],
              ),
          ],
          const SizedBox(height: Space.x6),
        ],
      ),
    );
  }
}
