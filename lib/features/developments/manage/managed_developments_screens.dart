import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/badge.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/searchable_select.dart';
import '../../admin/kit/admin_countries.dart';
import '../../admin/reviews/development_reviews_data.dart';
import '../../listings/manage/listing_editor.dart' show EditorOptions;
import '../../workspace/workspace.dart';
import 'managed_developments.dart';

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.fields.isNotEmpty && failure.code == 'VALIDATION_FAILED'
    ? failure.fields.values.join(' ')
    : failure.message;

BadgeTone _tone(String moderation) => switch (moderation) {
  'PUBLISHED' => BadgeTone.success,
  'PENDING_REVIEW' => BadgeTone.accent,
  _ => BadgeTone.neutral,
};

/// The organisations of a property developer.
List<WorkOrganisation> developerOrganisations(Workspace workspace) => [
  for (final o in workspace.organisations)
    if (o.kind == 'DEVELOPER') o,
];

/// A developer's projects.
class MyDevelopmentsScreen extends StatefulWidget {
  const MyDevelopmentsScreen({super.key});

  @override
  State<MyDevelopmentsScreen> createState() => _MyDevelopmentsScreenState();
}

class _MyDevelopmentsScreenState extends State<MyDevelopmentsScreen> {
  Future<void>? _load;
  List<WorkOrganisation> _organisations = const [];
  WorkOrganisation? _org;
  List<MyDevelopment> _items = const [];

  Future<void> _read() async {
    final services = AppScope.of(context);
    _organisations = developerOrganisations(await services.workspace.load());
    _org =
        _organisations.where((o) => o.id == _org?.id).firstOrNull ??
        _organisations.firstOrNull;
    _items = _org == null
        ? const []
        : await services.managedDevelopments.list(_org!.id);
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

  Future<void> _open(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ManageDevelopmentScreen(organisation: _org!, id: id),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _new() async {
    final created = await showDialog<MyDevelopment>(
      context: context,
      builder: (_) => _NewProjectDialog(organisation: _org!),
    );
    if (created != null && mounted) await _open(created.project.id);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final org = _org;
    return Scaffold(
      appBar: AppBar(title: const Text('Development projects')),
      floatingActionButton: org != null && org.role != 'STAFF'
          ? FloatingActionButton.extended(
              key: const Key('development-new'),
              onPressed: _new,
              icon: const Icon(Icons.add),
              label: const Text('New project'),
            )
          : null,
      body: AsyncView<void>(
        future: _load!,
        onRetry: _reload,
        builder: (context, _) {
          if (org == null) {
            return const MessageView(
              key: Key('developments-none'),
              icon: Icons.domain_outlined,
              title: 'Projects are for property developers',
              body:
                  'Development projects belong to a Property Developer '
                  'organisation. Apply for the Property Developer role under '
                  'Verification, or ask your developer’s principal to add '
                  'you to their team.',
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
                  key: const Key('developments-organisation'),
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
                'Nothing is public until our team approves it.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Space.x3),
              if (_items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x5),
                  child: Text(
                    'No projects yet.',
                    key: const Key('developments-empty'),
                    style: text.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final d in _items)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: BrandCard(
                    key: Key('development-${d.project.id}'),
                    onTap: () => _open(d.project.id),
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
                              Text(d.project.name, style: text.titleMedium),
                              AppBadge(
                                moderationLabel(d.project.moderationStatus),
                                tone: _tone(d.project.moderationStatus),
                              ),
                            ],
                          ),
                          Text(
                            [
                              constructionLabel(d.project.status),
                              d.project.marketName.isEmpty
                                  ? d.project.marketCode
                                  : d.project.marketName,
                              '${d.project.phases.length} '
                                  '${d.project.phases.length == 1 ? 'phase' : 'phases'}',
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

class _NewProjectDialog extends StatefulWidget {
  const _NewProjectDialog({required this.organisation});

  final WorkOrganisation organisation;

  @override
  State<_NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends State<_NewProjectDialog> {
  final _name = TextEditingController();
  late String? _market = widget.organisation.marketCode.isEmpty
      ? null
      : widget.organisation.marketCode;
  List<Country> _countries = const [];
  bool _started = false;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    adminCountries(AppScope.of(context).api).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      return setState(() => _error = "Enter the project's name.");
    }
    if (name.length > 120) {
      return setState(
        () => _error = 'Keep the name to 120 characters or fewer.',
      );
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      navigator.pop(
        await AppScope.of(context).managedDevelopments
            .create(widget.organisation.id, name: name, market: _market),
      );
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = failure.fields['name'] ?? _plain(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New development project'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Start with the name and the country. You add the details, '
            'photos, phases and unit types next, then submit the project '
            'for review.',
          ),
          TextField(
            key: const Key('development-name'),
            controller: _name,
            maxLength: 120,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Project name',
              helperText: 'As buyers know it, such as Borrowdale Heights.',
              errorText: _error,
              errorMaxLines: 5,
            ),
          ),
          SearchableSelectField<String>(
            key: ValueKey('development-market-${_countries.length}'),
            label: 'Country',
            options: countryOptions(_countries),
            value: _market,
            onChanged: (v) => setState(() => _market = v),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('development-create'),
        onPressed: _busy ? null : _create,
        child: Text(_busy ? 'Creating…' : 'Create'),
      ),
    ],
  );
}

/// One project: its details, phases, unit types and photos; submit for
/// review, withdraw, delete.
class ManageDevelopmentScreen extends StatefulWidget {
  const ManageDevelopmentScreen({
    super.key,
    required this.organisation,
    required this.id,
  });

  final WorkOrganisation organisation;
  final String id;

  @override
  State<ManageDevelopmentScreen> createState() =>
      _ManageDevelopmentScreenState();
}

class _ManageDevelopmentScreenState extends State<ManageDevelopmentScreen> {
  Future<void>? _load;
  late MyDevelopment _d;
  EditorOptions? _options;
  final _name = TextEditingController();
  final _completion = TextEditingController();
  final _summary = TextEditingController();
  final _description = TextEditingController();
  final _cityName = TextEditingController();
  final _youtube = TextEditingController();
  String _status = 'PLANNED';
  String? _city;
  bool _busy = false;
  Map<String, String> _errors = const {};
  ({String message, bool ok})? _note;

  ManagedDevelopmentsRepository get _repo =>
      AppScope.of(context).managedDevelopments;
  String get _org => widget.organisation.id;
  ManagedDevelopment get _p => _d.project;

  Future<void> _read() async {
    final services = AppScope.of(context);
    services.listingEditor.options().then((o) {
      if (mounted) setState(() => _options = o);
    }, onError: (Object _) {});
    _fill(await services.managedDevelopments.get(_org, widget.id));
  }

  void _fill(MyDevelopment d) {
    _d = d;
    final p = d.project;
    _name.text = p.name;
    _completion.text = p.completion?.value ?? '';
    _summary.text = p.summary;
    _description.text = p.description;
    _cityName.text = p.cityName ?? '';
    _youtube.text = d.youtubeUrl ?? '';
    _status = p.status.code.isEmpty ? 'PLANNED' : p.status.code;
    _city = p.city?.code;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _completion,
      _summary,
      _description,
      _cityName,
      _youtube,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _run(
    Future<MyDevelopment> Function() action,
    String done,
  ) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final d = await action();
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _fill(d);
        _note = (message: done, ok: true);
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

  /// Only what changed is sent.
  Future<void> _saveDetails() async {
    final p = _p;
    final name = _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final completion = completionWire(_completion.text);
    final youtube = _youtube.text.trim();
    final errors = {
      if (name.isEmpty) 'name': "Enter the project's name.",
      if (completion == null)
        'completion':
            'Enter a quarter such as 2027-Q3, or a date such as 2027-06-30.',
      if (_summary.text.trim().length > 300)
        'summary': 'Keep the summary to 300 characters.',
      if (youtube.isNotEmpty && Uri.tryParse(youtube)?.hasScheme != true)
        'youtube': 'Paste the full address of the YouTube video.',
    };
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    final cityName = _cityName.text.trim();
    final fields = <String, dynamic>{
      if (name != p.name) 'name': name,
      if (_status != p.status.code) 'status': _status,
      if (completion != (p.completion?.value ?? ''))
        'completion_estimate': completion!.isEmpty ? null : completion,
      if (_summary.text.trim() != p.summary) 'summary': _summary.text.trim(),
      if (_description.text.trim() != p.description)
        'description': _description.text.trim(),
      if (_city != p.city?.code) 'city': _city,
      if (cityName != (p.cityName ?? ''))
        'city_name': cityName.isEmpty ? null : cityName,
      if (youtube != (_d.youtubeUrl ?? ''))
        'youtube_url': youtube.isEmpty ? null : youtube,
    };
    if (fields.isEmpty) {
      return setState(() => _note = (message: 'Nothing to save.', ok: true));
    }
    await _run(() => _repo.update(_org, widget.id, fields), 'Saved.');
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
              key: const Key('development-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _delete() async {
    if (!await _confirm(
          'Delete this project?',
          'The project, its phases, unit types and photos are deleted. '
              'This cannot be undone.',
          'Delete',
        ) ||
        !mounted) {
      return;
    }
    final navigator = Navigator.of(context);
    try {
      await _repo.delete(_org, widget.id);
      navigator.pop();
    } on ApiFailure catch (failure) {
      if (mounted) {
        setState(() => _note = (message: _plain(failure), ok: false));
      }
    }
  }

  Future<void> _phase([Phase? phase]) async {
    final saved =
        await showDialog<({String name, String status, String? completion})>(
          context: context,
          builder: (_) => _PhaseDialog(phase: phase),
        );
    if (saved == null || !mounted) return;
    await _run(
      () => _repo.savePhase(
        _org,
        widget.id,
        phaseId: phase?.id,
        name: saved.name,
        status: saved.status,
        completion: saved.completion,
      ),
      phase == null ? 'Phase added.' : 'Phase saved.',
    );
  }

  Future<void> _unitType(Phase phase, [UnitType? unit]) async {
    final draft = await Navigator.of(context).push<UnitTypeDraft>(
      MaterialPageRoute(
        builder: (_) => _UnitTypeScreen(
          draft: unit == null ? UnitTypeDraft() : UnitTypeDraft.of(unit),
          isNew: unit == null,
          currencies: _options?.currenciesOf(_p.marketCode) ?? const [],
        ),
      ),
    );
    if (draft == null || !mounted) return;
    await _run(
      () => _repo.saveUnitType(
        _org,
        widget.id,
        phaseId: phase.id,
        unitTypeId: unit?.id,
        draft: draft,
      ),
      unit == null ? 'Unit type added.' : 'Unit type saved.',
    );
  }

  Future<void> _addPhoto(bool camera) async {
    final file = await AppScope.of(
      context,
    ).pickApplicationFile(camera: camera, accept: const ['jpg', 'png', 'webp']);
    if (file == null || !mounted) return;
    await _run(
      () => _repo.addPhoto(_org, widget.id, file),
      'Photo added. Say what it shows: a review needs a description of '
      'every photo.',
    );
  }

  Future<void> _describe(DevelopmentPhoto photo) async {
    final alt = TextEditingController(text: photo.alt);
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('What does this photo show?'),
        content: TextField(
          key: const Key('development-photo-alt'),
          controller: alt,
          maxLength: 200,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Description',
            helperText: 'Read aloud to people who cannot see the photo.',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('development-photo-alt-save'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    await _run(
      () => _repo.describePhoto(_org, widget.id, photo.id, alt.text),
      'Description saved.',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Development project')),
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
    final p = _p;
    final on = _d.canEdit && !_busy;
    final cities = _options?.citiesOf(p.marketCode) ?? const [];
    final website =
        '${AppConfig.webBaseUrl}/agent/developments/${Uri.encodeComponent(p.id)}'
        '?org=${Uri.encodeQueryComponent(_org)}';
    return ListView(
      padding: const EdgeInsets.all(Space.x4),
      children: [
        Text(p.name, style: text.titleLarge),
        const SizedBox(height: Space.x1),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppBadge(
              moderationLabel(p.moderationStatus),
              key: const Key('development-status'),
              tone: _tone(p.moderationStatus),
            ),
            Text(
              p.marketName.isEmpty ? p.marketCode : p.marketName,
              style: text.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: Space.x2),
        Text(
          switch (p.moderationStatus) {
            'PENDING_REVIEW' =>
              'Waiting for our team to review it. To change it, withdraw '
                  'it to a draft first.',
            'PUBLISHED' =>
              'Published. To change it, withdraw it to a draft; it leaves '
                  'the website until it is approved again.',
            'REJECTED' =>
              'Not approved${p.reviewReason == null ? '.' : ': ${p.reviewReason}'} '
                  'Change it and submit it again.',
            _ => 'A draft: only your organisation sees it.',
          },
          key: const Key('development-state'),
          style: text.bodyMedium,
        ),
        if (!_d.canEdit && p.moderationStatus == 'DRAFT')
          Text(
            'You can read this project but not change it.',
            style: text.bodyMedium,
          ),
        if (_note case final note?) ...[
          const SizedBox(height: Space.x3),
          Semantics(
            liveRegion: true,
            child: Text(
              note.message,
              key: const Key('development-note'),
              style: text.bodyLarge?.copyWith(
                color: note.ok ? null : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        const SizedBox(height: Space.x4),
        const SectionHeading('Details'),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('development-name-field'),
          controller: _name,
          enabled: on,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: 'Project name',
            errorText: _errors['name'],
          ),
        ),
        SearchableSelectField<String>(
          key: ValueKey('development-construction-$_status'),
          label: 'Stage',
          enabled: on,
          options: [
            for (final e in constructionStatuses.entries)
              SelectOption(e.key, e.value),
          ],
          value: _status,
          onChanged: (v) => setState(() => _status = v ?? _status),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('development-completion'),
          controller: _completion,
          enabled: on,
          decoration: InputDecoration(
            labelText: 'Completion estimate (optional)',
            helperText:
                'A quarter such as 2027-Q3, or a date such as 2027-06-30.',
            helperMaxLines: 2,
            errorText: _errors['completion'],
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('development-summary'),
          controller: _summary,
          enabled: on,
          maxLength: 300,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: 'Summary',
            helperText: 'One or two sentences, shown on the project card.',
            errorText: _errors['summary'],
            alignLabelWithHint: true,
          ),
        ),
        TextField(
          key: const Key('development-description'),
          controller: _description,
          enabled: on,
          minLines: 4,
          maxLines: 12,
          decoration: const InputDecoration(
            labelText: 'Description',
            helperText:
                'No phone numbers, email addresses or links: buyers reach '
                'you through enquiries.',
            helperMaxLines: 3,
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: Space.x3),
        if (cities.isNotEmpty) ...[
          SearchableSelectField<String>(
            key: ValueKey('development-city-$_city-${cities.length}'),
            label: 'City or town',
            anyLabel: 'Not in the list',
            enabled: on,
            options: [for (final x in cities) SelectOption(x.code, x.label)],
            value: _city,
            onChanged: (v) => setState(() => _city = v),
          ),
          const SizedBox(height: Space.x3),
        ],
        if (cities.isEmpty || _city == null)
          TextField(
            key: const Key('development-city-name'),
            controller: _cityName,
            enabled: on,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Town or area name'),
          ),
        TextField(
          key: const Key('development-youtube'),
          controller: _youtube,
          enabled: on,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: 'YouTube video (optional)',
            errorText: _errors['youtube'],
          ),
        ),
        const SizedBox(height: Space.x3),
        if (_d.canEdit)
          FilledButton.tonal(
            key: const Key('development-save'),
            onPressed: on ? _saveDetails : null,
            child: const Text('Save details'),
          ),
        const SizedBox(height: Space.x5),
        const SectionHeading('Phases and unit types'),
        const SizedBox(height: Space.x2),
        if (p.phases.isEmpty)
          Text(
            'A review needs at least one phase with one unit type.',
            style: text.bodyMedium,
          ),
        for (final phase in p.phases)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: BrandCard(
              key: Key('phase-${phase.id}'),
              child: Padding(
                padding: const EdgeInsets.all(Space.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(phase.name, style: text.titleSmall),
                    Text(
                      [
                        constructionLabel(phase.status),
                        if (phase.completion != null)
                          completionLabel(phase.completion!),
                      ].join(' · '),
                      style: text.bodySmall?.copyWith(color: c.muted),
                    ),
                    for (final u in phase.unitTypes)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.x2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(u.line, style: text.bodyMedium),
                            ),
                            if (_d.canEdit) ...[
                              IconButton(
                                key: Key('unit-edit-${u.id}'),
                                tooltip: 'Change ${u.name}',
                                onPressed: on
                                    ? () => _unitType(phase, u)
                                    : null,
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                key: Key('unit-remove-${u.id}'),
                                tooltip: 'Remove ${u.name}',
                                onPressed: on
                                    ? () => _run(
                                        () => _repo.deleteUnitType(
                                          _org,
                                          widget.id,
                                          u.id,
                                        ),
                                        '${u.name} removed.',
                                      )
                                    : null,
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (_d.canEdit)
                      Wrap(
                        spacing: Space.x1,
                        children: [
                          TextButton(
                            key: Key('unit-add-${phase.id}'),
                            onPressed: on ? () => _unitType(phase) : null,
                            child: const Text('Add a unit type'),
                          ),
                          TextButton(
                            key: Key('phase-edit-${phase.id}'),
                            onPressed: on ? () => _phase(phase) : null,
                            child: const Text('Change phase'),
                          ),
                          TextButton(
                            key: Key('phase-remove-${phase.id}'),
                            onPressed: on
                                ? () async {
                                    if (await _confirm(
                                          'Remove ${phase.name}?',
                                          'Its unit types are removed too.',
                                          'Remove',
                                        ) &&
                                        mounted) {
                                      await _run(
                                        () => _repo.deletePhase(
                                          _org,
                                          widget.id,
                                          phase.id,
                                        ),
                                        '${phase.name} removed.',
                                      );
                                    }
                                  }
                                : null,
                            child: const Text('Remove phase'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (_d.canEdit)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('phase-add'),
              onPressed: on ? () => _phase() : null,
              icon: const Icon(Icons.add),
              label: const Text('Add a phase'),
            ),
          ),
        const SizedBox(height: Space.x5),
        const SectionHeading('Photos'),
        const SizedBox(height: Space.x2),
        Text(
          'The first photo is the cover. JPEG, PNG or WebP, up to 10 MB '
          'each. Every photo needs a description.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Space.x2),
        for (final (i, photo) in p.photos.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.md),
                  child: SizedBox(
                    width: 96,
                    height: 72,
                    child: Image.network(
                      photo.url,
                      fit: BoxFit.cover,
                      semanticLabel: photo.alt.isEmpty
                          ? 'Photo ${i + 1}'
                          : photo.alt,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: c.sunken,
                        child: const Icon(Icons.image_outlined),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Space.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        photo.alt.isEmpty ? 'No description yet' : photo.alt,
                        key: Key('development-photo-${photo.id}'),
                        style: text.bodyMedium,
                      ),
                      if (i == 0) const AppBadge('Cover'),
                      if (_d.canEdit)
                        Wrap(
                          spacing: Space.x1,
                          children: [
                            TextButton(
                              key: Key(
                                'development-photo-describe-${photo.id}',
                              ),
                              onPressed: on ? () => _describe(photo) : null,
                              child: const Text('Describe'),
                            ),
                            if (i > 0)
                              TextButton(
                                key: Key('development-photo-cover-${photo.id}'),
                                onPressed: on
                                    ? () => _run(
                                        () =>
                                            _repo.orderPhotos(_org, widget.id, [
                                              photo.id,
                                              for (final x in p.photos)
                                                if (x.id != photo.id) x.id,
                                            ]),
                                        'Cover photo changed.',
                                      )
                                    : null,
                                child: const Text('Make cover'),
                              ),
                            TextButton(
                              key: Key('development-photo-remove-${photo.id}'),
                              onPressed: on
                                  ? () => _run(
                                      () => _repo.deletePhoto(
                                        _org,
                                        widget.id,
                                        photo.id,
                                      ),
                                      'Photo removed.',
                                    )
                                  : null,
                              child: const Text('Remove'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (_d.canEdit)
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              OutlinedButton.icon(
                key: const Key('development-photo-add'),
                onPressed: on ? () => _addPhoto(false) : null,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Add a photo'),
              ),
              OutlinedButton.icon(
                key: const Key('development-photo-camera'),
                onPressed: on ? () => _addPhoto(true) : null,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take a photo'),
              ),
            ],
          ),
        const SizedBox(height: Space.x5),
        const SectionHeading('More on the website'),
        const SizedBox(height: Space.x2),
        Text(
          'The map pin and suburb, amenities, investment highlights, the '
          'web address, linking your listings to unit types and the '
          'project’s enquiries are on the website.',
          style: text.bodyMedium,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('development-website'),
            onPressed: () => AppScope.of(context).openLink(Uri.parse(website)),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open this project on the website'),
          ),
        ),
        if (p.linkedListings.isNotEmpty)
          Text(
            '${p.linkedListings.length} linked '
            '${p.linkedListings.length == 1 ? 'listing' : 'listings'}.',
            style: text.bodySmall,
          ),
        const SizedBox(height: Space.x4),
        if (_d.actions.contains('submit'))
          FilledButton.icon(
            key: const Key('development-submit'),
            onPressed: _busy
                ? null
                : () => _run(
                    () => _repo.submit(_org, widget.id),
                    'Submitted. Our team reviews it before it is public.',
                  ),
            icon: const Icon(Icons.send_outlined),
            label: const Text('Submit for review'),
          ),
        if (_d.actions.contains('withdraw')) ...[
          const SizedBox(height: Space.x2),
          OutlinedButton(
            key: const Key('development-withdraw'),
            onPressed: _busy
                ? null
                : () async {
                    if (await _confirm(
                          'Withdraw to a draft?',
                          p.moderationStatus == 'PUBLISHED'
                              ? 'The project leaves the website until it '
                                    'is submitted and approved again.'
                              : 'It leaves the review queue. Submit it '
                                    'again when it is ready.',
                          'Withdraw',
                        ) &&
                        mounted) {
                      await _run(
                        () => _repo.withdraw(_org, widget.id),
                        'Withdrawn: it is a draft again.',
                      );
                    }
                  },
            child: const Text('Withdraw to a draft'),
          ),
        ],
        if (_d.actions.contains('delete')) ...[
          const SizedBox(height: Space.x2),
          TextButton.icon(
            key: const Key('development-delete'),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete this project'),
          ),
        ],
        const SizedBox(height: Space.x6),
      ],
    );
  }
}

class _PhaseDialog extends StatefulWidget {
  const _PhaseDialog({this.phase});

  final Phase? phase;

  @override
  State<_PhaseDialog> createState() => _PhaseDialogState();
}

class _PhaseDialogState extends State<_PhaseDialog> {
  late final _name = TextEditingController(text: widget.phase?.name);
  late final _completion = TextEditingController(
    text: widget.phase?.completion?.value,
  );
  late String _status = (widget.phase?.status.code ?? '').isEmpty
      ? 'PLANNED'
      : widget.phase!.status.code;
  Map<String, String> _errors = const {};

  @override
  void dispose() {
    _name.dispose();
    _completion.dispose();
    super.dispose();
  }

  void _done() {
    final completion = completionWire(_completion.text);
    final errors = {
      if (_name.text.trim().isEmpty) 'name': 'Name the phase.',
      if (completion == null)
        'completion': 'A quarter such as 2027-Q3, or a date.',
    };
    if (errors.isNotEmpty) return setState(() => _errors = errors);
    Navigator.pop(context, (
      name: _name.text,
      status: _status,
      completion: completion!.isEmpty ? null : completion,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.phase == null ? 'Add a phase' : 'Change phase'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('phase-name'),
            controller: _name,
            maxLength: 120,
            decoration: InputDecoration(
              labelText: 'Name',
              helperText: 'Such as Phase 1 or The Gardens.',
              errorText: _errors['name'],
            ),
          ),
          SearchableSelectField<String>(
            key: ValueKey('phase-status-$_status'),
            label: 'Stage',
            options: [
              for (final e in constructionStatuses.entries)
                SelectOption(e.key, e.value),
            ],
            value: _status,
            onChanged: (v) => setState(() => _status = v ?? _status),
          ),
          TextField(
            key: const Key('phase-completion'),
            controller: _completion,
            decoration: InputDecoration(
              labelText: 'Completion estimate (optional)',
              helperText: '2027-Q3 or 2027-06-30.',
              errorText: _errors['completion'],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('phase-save'),
        onPressed: _done,
        child: const Text('Save'),
      ),
    ],
  );
}

class _UnitTypeScreen extends StatefulWidget {
  const _UnitTypeScreen({
    required this.draft,
    required this.isNew,
    required this.currencies,
  });

  final UnitTypeDraft draft;
  final bool isNew;
  final List<String> currencies;

  @override
  State<_UnitTypeScreen> createState() => _UnitTypeScreenState();
}

class _UnitTypeScreenState extends State<_UnitTypeScreen> {
  late final UnitTypeDraft _u = widget.draft;
  Map<String, String> _errors = const {};

  @override
  void initState() {
    super.initState();
    if (_u.currency == null && widget.currencies.isNotEmpty) {
      _u.currency = widget.currencies.first;
    }
  }

  void _done() {
    final errors = _u.problems();
    if (errors.isNotEmpty) return setState(() => _errors = errors);
    Navigator.pop(context, _u);
  }

  Widget _field(
    String key,
    String label,
    Object? value,
    void Function(String) set, {
    String? error,
    String? helper,
    bool number = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: TextFormField(
      key: Key('unit-$key'),
      initialValue: value == null ? '' : '$value',
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        errorText: error,
        errorMaxLines: 3,
      ),
      onChanged: (v) => set(v.trim()),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final u = _u;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New unit type' : 'Unit type'),
        actions: [
          TextButton(
            key: const Key('unit-done'),
            onPressed: _done,
            child: const Text('Done'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          _field(
            'name',
            'Name',
            u.name,
            (v) => u.name = v,
            number: false,
            error: _errors['name'],
            helper: 'Such as 2-bedroom apartment.',
          ),
          _field(
            'bedrooms',
            'Bedrooms (0 for a studio)',
            u.bedrooms,
            (v) => u.bedrooms = int.tryParse(v),
          ),
          _field(
            'bathrooms',
            'Bathrooms',
            u.bathrooms,
            (v) => u.bathrooms = int.tryParse(v),
          ),
          _field(
            'size-min',
            'Smallest size (m²)',
            u.sizeMin,
            (v) => u.sizeMin = num.tryParse(v),
            error: _errors['size'],
          ),
          _field(
            'size-max',
            'Largest size (m²)',
            u.sizeMax,
            (v) => u.sizeMax = num.tryParse(v),
          ),
          SwitchListTile(
            key: const Key('unit-on-request'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Price on request'),
            value: u.onRequest,
            onChanged: (v) => setState(() => u.onRequest = v),
          ),
          if (!u.onRequest) ...[
            _field(
              'price-from',
              'Price from',
              u.priceFrom,
              (v) => u.priceFrom = v,
              error: _errors['price_from'],
            ),
            _field(
              'price-to',
              'Price to (optional)',
              u.priceTo,
              (v) => u.priceTo = v,
              error: _errors['price_to'],
            ),
            if (widget.currencies.isNotEmpty)
              SearchableSelectField<String>(
                key: ValueKey('unit-currency-${u.currency}'),
                label: 'Currency',
                options: [
                  for (final x in widget.currencies) SelectOption(x, x),
                ],
                value: u.currency,
                onChanged: (v) => setState(() => u.currency = v),
              )
            else
              _field(
                'currency',
                'Currency',
                u.currency,
                (v) => u.currency = v.toUpperCase(),
                number: false,
                error: _errors['currency'],
                helper: 'Three letters, such as USD.',
              ),
            const SizedBox(height: Space.x3),
          ],
          _field(
            'total',
            'Units in total',
            u.unitsTotal,
            (v) => u.unitsTotal = int.tryParse(v),
            error: _errors['units'],
          ),
          _field(
            'available',
            'Units still available',
            u.unitsAvailable,
            (v) => u.unitsAvailable = int.tryParse(v),
          ),
        ],
      ),
    );
  }
}
