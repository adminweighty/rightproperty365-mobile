import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/searchable_select.dart';
import 'onboarding.dart';

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.message;

BadgeTone _tone(String status) => switch (status) {
  'APPROVED' => BadgeTone.success,
  'SUBMITTED' || 'CHANGES_REQUESTED' => BadgeTone.accent,
  _ => BadgeTone.neutral,
};

String _listOf(List<String> items) => items.length < 2
    ? items.firstOrNull ?? ''
    : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

/// The person's verification applications, one per role that needs one.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  Future<({List<OnboardingApplication> applications, OnboardingLists lists})>?
  _load;

  Future<({List<OnboardingApplication> applications, OnboardingLists lists})>
  _read() async {
    final repo = AppScope.of(context).onboarding;
    final lists = repo.lists();
    return (applications: await repo.mine(), lists: await lists);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  void _reload() => setState(() {
    _load = _read();
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Role verification')),
      body: AsyncView(
        future: _load!,
        onRetry: _reload,
        builder: (context, loaded) {
          if (loaded.applications.isEmpty) {
            return const MessageView(
              key: Key('verification-none'),
              icon: Icons.verified_user_outlined,
              title: 'Nothing to verify',
              body:
                  'None of your roles needs verification. Roles that list or '
                  'manage property, or belong to an agency, are verified '
                  'before they give access.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              Text(
                'Give your details and documents for each role. Our '
                'verification team checks them; the role gives access once '
                'it is approved. Your documents are private.',
                style: text.bodyMedium?.copyWith(color: c.muted),
              ),
              const SizedBox(height: Space.x4),
              for (final a in loaded.applications)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: BrandCard(
                    key: Key('verification-${a.role}'),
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
                              Text(a.roleLabel, style: text.titleMedium),
                              AppBadge(a.statusLabel, tone: _tone(a.status)),
                            ],
                          ),
                          const SizedBox(height: Space.x2),
                          for (final line in _lines(a, loaded.lists.of(a.role)))
                            Text(line, style: text.bodyMedium),
                          const SizedBox(height: Space.x2),
                          FilledButton.tonal(
                            key: Key('verification-open-${a.role}'),
                            onPressed: () async {
                              await context.push(
                                Routes.verificationRole(a.role),
                              );
                              if (mounted) _reload();
                            },
                            child: Text(a.actionLabel),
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

  static List<String> _lines(OnboardingApplication a, RoleRequirements? role) {
    final fields = [
      for (final name in a.missingFields) fieldSpec(name).label.toLowerCase(),
    ];
    final documents = [
      for (final code in a.missingDocuments)
        role?.documents
                .where((d) => d.code == code)
                .firstOrNull
                ?.label
                .toLowerCase() ??
            code,
    ];
    return [
      if (a.status == 'DRAFT' && a.canSubmit)
        'Everything needed is there. Check it and submit it for review.',
      if (a.canEdit && fields.isNotEmpty)
        'Details still needed: ${_listOf(fields)}.',
      if (a.canEdit && documents.isNotEmpty)
        'Documents still needed: ${_listOf(documents)}.',
      if (a.status == 'SUBMITTED')
        'With our verification team. We will tell you when it is decided.',
      if (a.approved) 'Approved. This role is active.',
      if (a.reason case final reason?)
        a.status == 'REJECTED'
            ? 'Not approved: $reason'
            : 'Our team asked: $reason',
    ];
  }
}

/// One role's application: its details, its documents and "Submit for
/// review".
class VerificationFormScreen extends StatefulWidget {
  const VerificationFormScreen({super.key, required this.role});

  /// The role code, for example `SERVICE_PROVIDER`.
  final String role;

  @override
  State<VerificationFormScreen> createState() => _VerificationFormScreenState();
}

class _VerificationFormScreenState extends State<VerificationFormScreen> {
  Future<void>? _load;
  late OnboardingLists _lists;
  RoleRequirements? _role;
  OnboardingApplication? _application;
  final _text = <String, TextEditingController>{};
  final _picked = <String, String?>{};
  int _picks = 0;
  bool _busy = false;
  String? _documentBusy;
  Map<String, String> _errors = const {};
  ({String message, bool ok})? _note;

  OnboardingRepository get _repo => AppScope.of(context).onboarding;

  Future<void> _read() async {
    final lists = _repo.lists();
    final mine = await _repo.mine();
    _lists = await lists;
    _role = _lists.of(widget.role);
    final application = mine.where((a) => a.role == widget.role).firstOrNull;
    if (application != null) _fill(application);
    // The title names the role once it is known.
    if (mounted) setState(() {});
  }

  void _fill(OnboardingApplication application) {
    _application = application;
    for (final f in _role?.fields ?? const <({String name, bool required})>[]) {
      final value = fieldText(application.details, f.name);
      switch (fieldSpec(f.name).kind) {
        case FieldKind.country ||
            FieldKind.city ||
            FieldKind.trade ||
            FieldKind.agency:
          _picked[f.name] = value.isEmpty ? null : value;
        default:
          (_text[f.name] ??= TextEditingController()).text = value;
      }
    }
    _picks++;
  }

  Future<void> _refresh() async {
    final mine = await _repo.mine();
    final application = mine.where((a) => a.role == widget.role).firstOrNull;
    if (!mounted || application == null) return;
    // Only the documents and the state: what was typed is kept.
    setState(() => _application = application);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// The names the form asks for now, in the API's order.
  List<({String name, bool required})> _asked() {
    final role = _role!;
    final city = _lists.cityField(role, _picked['country']);
    return [
      for (final f in role.fields)
        if (f.name != 'city' && f.name != 'city_name' || f.name == city) f,
    ];
  }

  Map<String, Object?> _details() {
    final role = _role!;
    final city = _lists.cityField(role, _picked['country']);
    return {
      for (final f in role.fields)
        f.name: switch (f.name) {
          // Exactly one of the two is kept.
          'city' || 'city_name' when f.name != city => null,
          _ => switch (fieldSpec(f.name).kind) {
            FieldKind.country ||
            FieldKind.city ||
            FieldKind.trade ||
            FieldKind.agency => _picked[f.name],
            _ => fieldValue(f.name, _text[f.name]?.text ?? ''),
          },
        },
    };
  }

  Map<String, String> _fieldErrors(ApiFailure failure) => {
    for (final e in failure.fields.entries)
      e.key.replaceFirst('details.', ''): e.value,
  };

  Future<bool> _save({bool quiet = false}) async {
    final details = _details();
    final found = <String, String>{};
    for (final name in const ['areas', 'services']) {
      if (details[name] case final List<dynamic> l when l.length > 12) {
        found[name] = 'Give at most 12, separated by commas.';
      }
    }
    if (found.isNotEmpty) {
      setState(() {
        _errors = found;
        _note = (message: 'Check the fields marked below.', ok: false);
      });
      return false;
    }
    setState(() {
      _busy = true;
      _errors = const {};
      _note = null;
    });
    try {
      final saved = await _repo.save(widget.role, details);
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _fill(saved);
        _note = quiet ? null : (message: 'Saved.', ok: true);
      });
      return true;
    } on ApiFailure catch (failure) {
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _errors = _fieldErrors(failure);
        _note = (
          message: failure.fields.isEmpty
              ? _plain(failure)
              : 'Check the fields marked below.',
          ok: false,
        );
      });
      return false;
    }
  }

  Future<void> _submit() async {
    if (!await _save(quiet: true) || !mounted) return;
    setState(() => _busy = true);
    try {
      final sent = await _repo.submit(widget.role);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _fill(sent);
        _note = (
          message:
              'Submitted. Our verification team will check it and tell you '
              'the result.',
          ok: true,
        );
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errors = _fieldErrors(failure);
        _note = (
          message: failure.fields.isEmpty
              ? _plain(failure)
              : 'Something is still missing. See the notes below.',
          ok: false,
        );
      });
    }
  }

  Future<void> _document(
    String code,
    Future<void> Function() action,
    String done,
  ) async {
    setState(() {
      _documentBusy = code;
      _note = null;
    });
    try {
      await action();
      await _refresh();
      if (!mounted) return;
      setState(() {
        _documentBusy = null;
        _errors = {..._errors}..remove('documents.$code');
        _note = (message: done, ok: true);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _documentBusy = null;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  Future<void> _upload(RequiredDocument doc, {required bool camera}) async {
    final file = await AppScope.of(
      context,
    ).pickApplicationFile(camera: camera, accept: const ['pdf', 'jpg', 'png']);
    if (file == null || !mounted) return;
    await _document(
      doc.code,
      () => _repo.upload(widget.role, doc.code, file),
      '${doc.label} added.',
    );
  }

  Future<void> _remove(RequiredDocument doc, OnboardingDocument held) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${held.fileName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('document-remove-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _document(
      doc.code,
      () => _repo.remove(widget.role, held.id),
      '${doc.label} removed.',
    );
  }

  Future<void> _saveCopy(OnboardingDocument held) async {
    final services = AppScope.of(context);
    try {
      final Uint8List bytes = await _repo.file(widget.role, held.id);
      await services.saveFile(
        name: held.fileName,
        bytes: bytes,
        mimeType: held.contentType,
      );
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() => _note = (message: _plain(failure), ok: false));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_role?.label ?? 'Role verification')),
    body: AsyncView<void>(
      future: _load!,
      onRetry: () => setState(() {
        _load = _read();
      }),
      builder: (context, _) => _application == null || _role == null
          ? const MessageView(
              key: Key('verification-not-found'),
              icon: Icons.verified_user_outlined,
              title: 'No application for this role',
              body:
                  'This role is not one of yours, or it needs no '
                  'verification.',
            )
          : _form(context, _application!, _role!),
    ),
  );

  Widget _form(
    BuildContext context,
    OnboardingApplication a,
    RoleRequirements role,
  ) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    // A refused application is edited to start a new one.
    final editable = a.canEdit || a.canReapply;
    final on = editable && !_busy;
    return ListView(
      padding: const EdgeInsets.all(Space.x4),
      children: [
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x1,
          children: [
            AppBadge(
              a.statusLabel,
              key: const Key('verification-status'),
              tone: _tone(a.status),
            ),
          ],
        ),
        if (a.reason case final reason?) ...[
          const SizedBox(height: Space.x3),
          Container(
            key: const Key('verification-reason'),
            padding: const EdgeInsets.all(Space.x3),
            decoration: BoxDecoration(
              color: c.warningSoft,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Text(
              a.status == 'REJECTED'
                  ? 'Not approved: $reason'
                  : 'Our team asked: $reason',
              style: text.bodyMedium,
            ),
          ),
        ],
        if (!editable) ...[
          const SizedBox(height: Space.x3),
          Text(
            a.approved
                ? 'Approved. This role is active.'
                : 'With our verification team. It cannot be changed while '
                      'it is being checked.',
            key: const Key('verification-read-only'),
            style: text.bodyMedium,
          ),
        ],
        if (_note case final note?) ...[
          const SizedBox(height: Space.x3),
          Semantics(
            liveRegion: true,
            child: Text(
              note.message,
              key: const Key('verification-note'),
              style: text.bodyLarge?.copyWith(
                color: note.ok ? null : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        const SizedBox(height: Space.x4),
        const SectionHeading('Your details'),
        const SizedBox(height: Space.x3),
        if (_role!.has('country') &&
            (_picked['country'] ?? '').isEmpty &&
            (role.has('city') || role.has('city_name')))
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x2),
            child: Text(
              'Choose the country first; the city comes next.',
              style: text.bodySmall?.copyWith(color: c.muted),
            ),
          ),
        for (final f in _asked()) _field(f.name, f.required, on),
        if (editable)
          FilledButton.tonal(
            key: const Key('verification-save'),
            onPressed: on ? _save : null,
            child: Text(_busy ? 'Working…' : 'Save'),
          ),
        const SizedBox(height: Space.x5),
        const SectionHeading('Documents'),
        const SizedBox(height: Space.x2),
        Text(
          'PDF, JPEG or PNG, up to 10 MB each. Only you and our '
          'verification team can see them, unless a document says it is '
          'shown publicly.',
          style: text.bodySmall?.copyWith(color: c.muted),
        ),
        const SizedBox(height: Space.x3),
        for (final doc in role.documents) _documentCard(doc, a, on),
        if (editable) ...[
          const SizedBox(height: Space.x3),
          FilledButton.icon(
            key: const Key('verification-submit'),
            onPressed: on ? _submit : null,
            icon: const Icon(Icons.send_outlined),
            label: Text(
              a.status == 'CHANGES_REQUESTED'
                  ? 'Save and resubmit'
                  : 'Save and submit for review',
            ),
          ),
        ],
        const SizedBox(height: Space.x6),
      ],
    );
  }

  Widget _field(String name, bool required, bool on) {
    final spec = fieldSpec(name);
    final label = required ? spec.label : '${spec.label} (optional)';
    final choices = _lists.optionsOf(spec.kind, country: _picked['country']);
    final Widget control = switch (spec.kind) {
      FieldKind.country ||
      FieldKind.city ||
      FieldKind.trade ||
      FieldKind.agency => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SearchableSelectField<String>(
            key: ValueKey('verification-$name-$_picks'),
            label: label,
            enabled: on,
            helperText: spec.kind == FieldKind.agency && choices.isEmpty
                ? 'No verified agencies to choose from yet.'
                : spec.hint,
            options: [
              for (final o in choices)
                SelectOption(
                  o.value,
                  o.label,
                  keywords: spec.kind == FieldKind.country ? o.value : '',
                ),
            ],
            value: choices.any((o) => o.value == _picked[name])
                ? _picked[name]
                : null,
            onChanged: (v) => setState(() {
              _picked[name] = v;
              if (name == 'country') {
                _picked['city'] = null;
                _text['city_name']?.clear();
                _picks++;
              }
            }),
          ),
          if (_errors[name] case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: Space.x1, left: Space.x3),
              child: Text(
                problem,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      _ => TextField(
        key: Key('verification-$name'),
        controller: _text[name] ??= TextEditingController(),
        enabled: on,
        maxLength: spec.maxLength,
        minLines: spec.kind == FieldKind.textarea ? 4 : 1,
        maxLines: spec.kind == FieldKind.textarea ? 10 : 1,
        keyboardType: spec.kind == FieldKind.phone ? TextInputType.phone : null,
        textCapitalization: spec.kind == FieldKind.phone
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          helperText: spec.hint,
          helperMaxLines: 4,
          errorText: _errors[name],
          errorMaxLines: 4,
          alignLabelWithHint: spec.kind == FieldKind.textarea,
        ),
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: control,
    );
  }

  Widget _documentCard(RequiredDocument doc, OnboardingApplication a, bool on) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    final held = a.document(doc.code);
    final free = on && _documentBusy == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: BrandCard(
        key: Key('document-${doc.code}'),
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
                  Text(doc.label, style: text.titleSmall),
                  AppBadge(
                    held != null
                        ? 'Added'
                        : doc.required
                        ? 'Needed'
                        : 'Optional',
                    tone: held != null ? BadgeTone.success : BadgeTone.neutral,
                  ),
                ],
              ),
              if (doc.description.isNotEmpty)
                Text(
                  doc.description,
                  style: text.bodySmall?.copyWith(color: c.muted),
                ),
              if (held != null) ...[
                const SizedBox(height: Space.x2),
                Text(
                  [
                    held.fileName,
                    held.sizeText,
                    if (held.scanStatus == 'PENDING') 'being checked',
                  ].join(' · '),
                  key: Key('document-file-${doc.code}'),
                  style: text.bodyMedium,
                ),
              ],
              if (_errors['documents.${doc.code}'] case final problem?)
                Text(
                  problem,
                  key: Key('document-error-${doc.code}'),
                  style: text.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              Wrap(
                spacing: Space.x1,
                children: [
                  if (on || held == null) ...[
                    TextButton.icon(
                      key: Key('document-choose-${doc.code}'),
                      onPressed: free
                          ? () => _upload(doc, camera: false)
                          : null,
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(
                        _documentBusy == doc.code
                            ? 'Working…'
                            : held == null
                            ? 'Choose a file'
                            : 'Replace',
                      ),
                    ),
                    TextButton.icon(
                      key: Key('document-camera-${doc.code}'),
                      onPressed: free ? () => _upload(doc, camera: true) : null,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Take a photo'),
                    ),
                  ],
                  if (held != null) ...[
                    TextButton(
                      key: Key('document-save-${doc.code}'),
                      onPressed: () => _saveCopy(held),
                      child: const Text('Save a copy'),
                    ),
                    if (on)
                      TextButton(
                        key: Key('document-remove-${doc.code}'),
                        onPressed: free ? () => _remove(doc, held) : null,
                        child: const Text('Remove'),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
