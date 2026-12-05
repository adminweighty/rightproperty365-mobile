import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show countryName;
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_widgets.dart';
import 'reference_data.dart';
import 'setup_data.dart';

/// The roles that change every row, of every country.
const _everyRow = [
  PlatformRole.superAdmin,
  PlatformRole.platformAdmin,
  PlatformRole.contentAdmin,
];

/// The lists behind the site's drop-downs and filters: add, relabel,
/// reorder, deactivate and reactivate their rows.
class AdminReferenceScreen extends StatefulWidget {
  const AdminReferenceScreen({super.key});

  @override
  State<AdminReferenceScreen> createState() => _AdminReferenceScreenState();
}

class _AdminReferenceScreenState extends State<AdminReferenceScreen> {
  bool _started = false;
  bool _full = false;
  List<String> _own = const [];
  List<Country> _countries = const [];

  List<ReferenceSet>? _sets;
  Object? _setsError;
  String? _setCode;
  String? _market;

  List<ReferenceRow>? _rows;
  Object? _rowsError;
  List<ReferenceRow> _parents = const [];
  int _asked = 0;

  Outcome? _outcome;
  String? _editing;
  final Set<String> _busy = {};

  // "Add a row".
  final _label = TextEditingController();
  final _code = TextEditingController();
  final _position = TextEditingController();
  bool _codeEdited = false;
  String? _parent;
  Map<String, String> _addErrors = const {};
  Outcome? _addProblem;
  bool _adding = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!adminMay(context, AdminRoles.reference)) return;
    final api = adminApi(context);
    _full = adminMay(context, _everyRow);
    if (!_full) {
      ownMarketCodes(api).then((codes) {
        if (mounted) setState(() => _own = codes);
      });
    }
    adminCountries(api).then((list) {
      if (mounted) setState(() => _countries = list);
    }, onError: (Object _) {});
    _loadSets();
  }

  @override
  void dispose() {
    _label.dispose();
    _code.dispose();
    _position.dispose();
    super.dispose();
  }

  ReferenceAdmin get _repo => ReferenceAdmin(adminApi(context));

  ReferenceSet? get _set {
    for (final s in _sets ?? const <ReferenceSet>[]) {
      if (s.set == _setCode) return s;
    }
    return null;
  }

  Future<void> _loadSets() async {
    setState(() {
      _setsError = null;
      _sets = null;
    });
    try {
      final sets = await _repo.sets();
      if (mounted) setState(() => _sets = sets);
    } catch (e) {
      if (mounted) setState(() => _setsError = e);
    }
  }

  Future<void> _loadRows() async {
    final set = _set;
    if (set == null) return;
    final ask = ++_asked;
    final market = set.marketBound ? _market : null;
    setState(() {
      _rowsError = null;
      _rows = null;
      _editing = null;
    });
    try {
      final rows = await _repo.rows(set.set, market: market);
      final parentSet = set.parentSet;
      final parents = parentSet == null
          ? const <ReferenceRow>[]
          : await _repo.rows(parentSet, market: market);
      if (!mounted || ask != _asked) return;
      setState(() {
        _rows = sortRows(rows);
        _parents = sortRows(parents);
      });
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() => _rowsError = e);
    }
  }

  void _chooseSet(String? code) {
    setState(() {
      _setCode = code;
      if (!(_set?.marketBound ?? false)) _market = null;
      _outcome = null;
      _resetAdd();
    });
    _loadRows();
  }

  void _chooseMarket(String? code) {
    setState(() {
      _market = code;
      _outcome = null;
      _resetAdd();
    });
    _loadRows();
  }

  void _resetAdd() {
    _label.clear();
    _code.clear();
    _position.clear();
    _codeEdited = false;
    _parent = null;
    _addErrors = const {};
    _addProblem = null;
  }

  bool _mayChange(ReferenceRow row) =>
      _full || (row.marketCode != null && _own.contains(row.marketCode));

  bool get _mayAdd {
    final set = _set;
    if (set == null || !set.creatable) return false;
    if (!set.marketBound) return _full;
    final market = _market;
    return market != null && (_full || _own.contains(market));
  }

  String _countryLabel(String code) {
    for (final c in _countries) {
      if (c.code == code) return c.name;
    }
    return countryName(code);
  }

  String? _parentLabel(String? code) {
    if (code == null) return null;
    for (final p in _parents) {
      if (p.code == code) return p.label;
    }
    return code;
  }

  // Adding.

  Future<void> _add() async {
    final set = _set!;
    final errors = <String, String>{
      'label': ?checkLabel(_label.text),
      'code': ?checkCode(_code.text),
      'sort_order': ?checkPosition(_position.text),
      if (set.parentSet != null && _parent == null)
        'parent_code': 'Choose what this row belongs to.',
    };
    setState(() {
      _addErrors = errors;
      _addProblem = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _adding = true);
    final label = _label.text.trim();
    try {
      await _repo.add(
        set.set,
        code: _code.text.trim(),
        label: label,
        sortOrder: _position.text.trim().isEmpty
            ? null
            : int.parse(_position.text.trim()),
        marketCode: set.marketBound ? _market : null,
        parentCode: set.parentSet != null ? _parent : null,
      );
      if (!mounted) return;
      setState(() {
        _adding = false;
        _resetAdd();
        _outcome = done('“$label” was added.');
      });
      _loadRows();
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _adding = false;
        if (f.code == 'REFERENCE_ITEM_EXISTS') {
          _addErrors = {'code': referenceMessage(f)};
          return;
        }
        final fields = referenceFieldErrors(f);
        final market = fields.remove('market_code');
        if (fields.isNotEmpty) _addErrors = fields;
        if (market != null) {
          _addProblem = failed(market);
        } else if (fields.isEmpty) {
          _addProblem = _problemOutcome(f);
        }
      });
    }
  }

  Outcome _problemOutcome(ApiFailure f) {
    final known = referenceMessage(f) != f.message;
    return failureOutcome(f, message: referenceMessage(f), trace: !known);
  }

  // Changing a row.

  Future<ApiFailure?> _save(
    ReferenceRow row,
    Map<String, dynamic> changes,
  ) async {
    final set = _set!;
    try {
      final saved = await _repo.edit(set.set, row.code, changes);
      if (!mounted) return null;
      setState(() {
        _editing = null;
        _outcome = done(
          '“${saved.label.isEmpty ? row.label : saved.label}” was saved.',
        );
      });
      _loadRows();
      return null;
    } on ApiFailure catch (f) {
      return f;
    }
  }

  void _notFound(ApiFailure f) {
    setState(() => _outcome = warned(referenceMessage(f)));
    _loadRows();
  }

  Future<void> _deactivate(ReferenceRow row) async {
    final set = _set!;
    ApiFailure? missing;
    final closed = await showReasonDialog(
      context,
      title: 'Deactivate “${row.label}”?',
      body:
          'It is no longer offered, and new listings, profiles and requests '
          'cannot choose it, from now on. Nothing is deleted: what already '
          'uses it keeps it, and you can reactivate it at any time.',
      confirmLabel: 'Deactivate',
      busyLabel: 'Deactivating…',
      danger: true,
      onConfirm: (_) async {
        try {
          await _repo.deactivate(set.set, row.code);
          return null;
        } on ApiFailure catch (f) {
          if (f.code == 'REFERENCE_ITEM_NOT_FOUND') {
            missing = f;
            return null;
          }
          final known = referenceMessage(f) != f.message;
          return DialogProblem(
            known || f.traceId == null
                ? referenceMessage(f)
                : '${f.message} Reference: ${f.traceId}',
          );
        }
      },
    );
    if (!mounted || !closed) return;
    final f = missing;
    if (f != null) {
      _notFound(f);
      return;
    }
    setState(
      () => _outcome = done(
        '“${row.label}” is no longer offered. Listings and profiles that use '
        'it keep it.',
      ),
    );
    _loadRows();
  }

  Future<void> _reactivate(ReferenceRow row) async {
    final set = _set!;
    setState(() {
      _busy.add(row.code);
      _outcome = null;
    });
    try {
      await _repo.reactivate(set.set, row.code);
      if (!mounted) return;
      setState(() {
        _busy.remove(row.code);
        _outcome = done('“${row.label}” is offered again.');
      });
      _loadRows();
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() => _busy.remove(row.code));
      if (f.code == 'REFERENCE_ITEM_NOT_FOUND') {
        _notFound(f);
      } else {
        setState(() => _outcome = _problemOutcome(f));
      }
    }
  }

  // The page.

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.reference)) {
      return const AdminPageFrame(
        title: 'Reference data',
        children: [
          RoleNoAccess(what: 'the reference data', roles: AdminRoles.reference),
        ],
      );
    }
    final set = _set;
    return AdminPageFrame(
      title: 'Reference data',
      onRefresh: () async {
        await _loadSets();
        await _loadRows();
      },
      children: [
        const AdminIntro(
          'Reference data',
          'The lists behind the site’s drop-downs and filters: property '
              'types, features, places and more. Nothing is ever deleted. A '
              'row you deactivate stops being offered, and what already uses '
              'it keeps it.',
        ),
        if (!_full)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x4),
            child: Notice(
              'You can change the rows of '
              '${_own.isEmpty ? 'no countries' : _own.join(', ')} only.',
              tone: Tone.info,
            ),
          ),
        OutcomeNotice(_outcome),
        if (_setsError != null)
          LoadError(_setsError!, onRetry: _loadSets)
        else if (_sets == null)
          const LoadingBlock('Loading the sets')
        else ...[
          SearchableSelectField<String>(
            key: const Key('reference-set'),
            label: 'Set',
            anyLabel: 'Choose a set…',
            value: _setCode,
            options: [
              for (final s in _sets!)
                if (s.creatable)
                  SelectOption(s.set, s.label, group: 'Rows can be added'),
              for (final s in _sets!)
                if (!s.creatable)
                  SelectOption(
                    s.set,
                    s.label,
                    group: 'Relabel and reorder only',
                  ),
            ],
            onChanged: _chooseSet,
          ),
          const SizedBox(height: Space.x3),
          if (set != null && set.marketBound)
            KeyedSubtree(
              key: ValueKey('market-of-${set.set}'),
              child: SearchableSelectField<String>(
                key: const Key('reference-market'),
                label: 'Country',
                anyLabel: 'Every country',
                value: _market,
                options: _countryOptions(),
                onChanged: _chooseMarket,
              ),
            ),
          const SizedBox(height: Space.x4),
          if (set == null)
            const EmptyBlock('Choose a set to see its rows')
          else
            ..._rowsPart(set),
        ],
      ],
    );
  }

  List<SelectOption<String>> _countryOptions() {
    final list = [..._countries];
    if (!_full) {
      list.sort((a, b) {
        final ownA = _own.contains(a.code) ? 0 : 1;
        final ownB = _own.contains(b.code) ? 0 : 1;
        return ownA != ownB ? ownA - ownB : a.name.compareTo(b.name);
      });
    }
    return countryOptions(list);
  }

  List<Widget> _rowsPart(ReferenceSet set) {
    final rows = _rows;
    return [
      if (set.creatable && set.marketBound && _market == null)
        _note(
          'Choose a country above to add a row to '
          '${set.label.toLowerCase()}.',
        ),
      if (!_full && !set.marketBound)
        _note(
          'These rows belong to no country, so only Super, Platform and '
          'Content Admins can change them.',
        ),
      if (!set.creatable)
        _note(
          'The codes of this set decide how the site works, so rows cannot '
          'be added. You can relabel, reorder, deactivate and reactivate '
          'them.',
        ),
      if (_rowsError != null)
        LoadError(_rowsError!, onRetry: _loadRows)
      else if (rows == null)
        const LoadingBlock('Loading the rows')
      else ...[
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: MetaText(rowCountText(rows)),
        ),
        if (rows.isEmpty)
          EmptyBlock(
            'No rows here',
            body: _market != null
                ? 'Choose another country, or add the first row.'
                : null,
          ),
        for (final row in rows) _rowCard(set, row),
        if (_mayAdd) _addCard(set),
      ],
    ];
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: Text(text),
  );

  Widget _rowCard(ReferenceSet set, ReferenceRow row) {
    final may = _mayChange(row);
    final belongs = _parentLabel(row.parentCode);
    final busy = _busy.contains(row.code);
    return AdminSection(
      key: Key('reference-row-${row.code}'),
      title: row.label,
      children: [
        if (!row.active || row.marketCode != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x2),
            child: Wrap(
              spacing: Space.x1,
              runSpacing: Space.x1,
              children: [
                if (!row.active)
                  const ToneBadge('Inactive', tone: Tone.warning),
                if (row.marketCode != null) ToneBadge(row.marketCode!),
              ],
            ),
          ),
        MetaText(
          'Code ${row.code} · position ${row.sortOrder}'
          '${belongs == null ? '' : ' · belongs to $belongs'}',
        ),
        if ((row.description ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.x1),
            child: Text(row.description!),
          ),
        const SizedBox(height: Space.x3),
        if (!may)
          MetaText(
            row.marketCode == null
                ? 'Shared by every country: you cannot change it.'
                : 'Another market: you cannot change it.',
          )
        else if (_editing == row.code)
          _RowEditor(
            key: Key('reference-edit-${row.code}'),
            row: row,
            set: set,
            parents: _parents,
            onSave: (changes) => _save(row, changes),
            onCancel: () => setState(() => _editing = null),
          )
        else
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              OutlinedButton(
                key: Key('reference-edit-open-${row.code}'),
                onPressed: () => setState(() => _editing = row.code),
                child: const Text('Edit'),
              ),
              if (row.active)
                OutlinedButton(
                  key: Key('reference-deactivate-${row.code}'),
                  onPressed: () => _deactivate(row),
                  child: const Text('Deactivate'),
                )
              else
                OutlinedButton(
                  key: Key('reference-reactivate-${row.code}'),
                  onPressed: busy ? null : () => _reactivate(row),
                  child: Text(busy ? 'Reactivating…' : 'Reactivate'),
                ),
            ],
          ),
      ],
    );
  }

  Widget _addCard(ReferenceSet set) {
    final market = set.marketBound ? _market : null;
    final parentSet = set.parentSet;
    return AdminSection(
      key: const Key('reference-add'),
      title: 'Add a row',
      children: [
        Text(
          'It is offered on the site at once'
          '${market == null ? '' : ' for ${_countryLabel(market)}'}. Rows '
          'are never deleted; you can deactivate one later.',
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('reference-add-label'),
          controller: _label,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: 'Label',
            errorText: _addErrors['label'],
            errorMaxLines: 3,
          ),
          onChanged: (value) {
            if (!_codeEdited) _code.text = suggestCode(value);
          },
        ),
        TextField(
          key: const Key('reference-add-code'),
          controller: _code,
          maxLength: 80,
          decoration: InputDecoration(
            labelText: 'Code',
            helperText:
                'Lower-case letters, digits and hyphens. It can never change.',
            helperMaxLines: 3,
            errorText: _addErrors['code'],
            errorMaxLines: 3,
          ),
          onChanged: (_) => _codeEdited = true,
        ),
        if (parentSet != null) ...[
          const SizedBox(height: Space.x2),
          SearchableSelectField<String>(
            key: const Key('reference-add-parent'),
            label: 'Belongs to (${referenceSetLabel(parentSet).toLowerCase()})',
            anyLabel: 'Choose…',
            value: _parent,
            options: [
              for (final p in _parents)
                if (p.active)
                  SelectOption(
                    p.code,
                    p.marketCode == null
                        ? p.label
                        : '${p.label} · ${p.marketCode}',
                    keywords: p.code,
                  ),
            ],
            onChanged: (value) => setState(() => _parent = value),
          ),
          if (_addErrors['parent_code'] != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.x1),
              child: Text(
                _addErrors['parent_code']!,
                style: TextStyle(color: context.colors.danger),
              ),
            ),
          const SizedBox(height: Space.x3),
        ],
        TextField(
          key: const Key('reference-add-position'),
          controller: _position,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          decoration: InputDecoration(
            labelText: 'Position (optional)',
            helperText: 'Lower comes first.',
            errorText: _addErrors['sort_order'],
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x4),
        OutcomeNotice(_addProblem),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('reference-add-submit'),
            onPressed: _adding ? null : _add,
            child: Text(_adding ? 'Adding…' : 'Add the row'),
          ),
        ),
      ],
    );
  }
}

/// The inline form that relabels and reorders one row.
class _RowEditor extends StatefulWidget {
  const _RowEditor({
    super.key,
    required this.row,
    required this.set,
    required this.parents,
    required this.onSave,
    required this.onCancel,
  });

  final ReferenceRow row;
  final ReferenceSet set;
  final List<ReferenceRow> parents;
  final Future<ApiFailure?> Function(Map<String, dynamic> changes) onSave;
  final VoidCallback onCancel;

  @override
  State<_RowEditor> createState() => _RowEditorState();
}

class _RowEditorState extends State<_RowEditor> {
  late final _label = TextEditingController(text: widget.row.label);
  late final _position = TextEditingController(text: '${widget.row.sortOrder}');
  late final _singular = TextEditingController(
    text: widget.row.singularLabel ?? '',
  );
  late final _description = TextEditingController(
    text: widget.row.description ?? '',
  );
  late String? _parent = widget.row.parentCode;
  Map<String, String> _errors = const {};
  Outcome? _problem;
  bool _saving = false;

  @override
  void dispose() {
    _label.dispose();
    _position.dispose();
    _singular.dispose();
    _description.dispose();
    super.dispose();
  }

  bool get _wordsShown =>
      widget.set.set == 'directory_kinds' ||
      widget.row.singularLabel != null ||
      widget.row.description != null;

  bool get _parentShown =>
      widget.set.parentSet != null && widget.parents.isNotEmpty;

  Map<String, dynamic> _changes() {
    final row = widget.row;
    final label = _label.text.trim();
    final position = _position.text.trim();
    return {
      if (label != row.label) 'label': label,
      if (position.isNotEmpty && int.parse(position) != row.sortOrder)
        'sort_order': int.parse(position),
      if (_wordsShown && _singular.text.trim() != (row.singularLabel ?? ''))
        'singular_label': _singular.text.trim(),
      if (_wordsShown && _description.text.trim() != (row.description ?? ''))
        'description': _description.text.trim(),
      if (_parentShown && _parent != null && _parent != row.parentCode)
        'parent_code': _parent,
    };
  }

  Future<void> _save() async {
    final errors = <String, String>{
      'label': ?checkLabel(_label.text),
      'sort_order': ?checkPosition(_position.text),
    };
    setState(() {
      _errors = errors;
      _problem = null;
    });
    if (errors.isNotEmpty) return;
    final changes = _changes();
    if (changes.isEmpty) {
      widget.onCancel();
      return;
    }
    setState(() => _saving = true);
    final f = await widget.onSave(changes);
    if (!mounted || f == null) return;
    setState(() {
      _saving = false;
      final fields = referenceFieldErrors(f);
      if (fields.isNotEmpty) {
        _errors = fields;
      } else {
        final known = referenceMessage(f) != f.message;
        _problem = failureOutcome(
          f,
          message: referenceMessage(f),
          trace: !known,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final parentSet = widget.set.parentSet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('reference-edit-label'),
          controller: _label,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: 'Label',
            errorText: _errors['label'],
            errorMaxLines: 3,
          ),
        ),
        TextField(
          key: const Key('reference-edit-position'),
          controller: _position,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          decoration: InputDecoration(
            labelText: 'Position',
            helperText: 'Lower comes first.',
            errorText: _errors['sort_order'],
            errorMaxLines: 3,
          ),
        ),
        if (_wordsShown) ...[
          const SizedBox(height: Space.x2),
          TextField(
            key: const Key('reference-edit-singular'),
            controller: _singular,
            maxLength: 120,
            decoration: InputDecoration(
              labelText: 'Singular label (optional)',
              errorText: _errors['singular_label'],
              errorMaxLines: 3,
            ),
          ),
          TextField(
            key: const Key('reference-edit-description'),
            controller: _description,
            maxLength: 500,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: 'Description (optional)',
              errorText: _errors['description'],
              errorMaxLines: 3,
            ),
          ),
        ],
        if (_parentShown) ...[
          const SizedBox(height: Space.x2),
          SearchableSelectField<String>(
            key: const Key('reference-edit-parent'),
            label: 'Belongs to (${referenceSetLabel(parentSet!)})',
            value: _parent,
            options: [
              for (final p in widget.parents)
                if (p.active || p.code == widget.row.parentCode)
                  SelectOption(p.code, p.label, keywords: p.code),
            ],
            onChanged: (value) => setState(() => _parent = value),
          ),
          if (_errors['parent_code'] != null)
            Text(
              _errors['parent_code']!,
              style: TextStyle(color: context.colors.danger),
            ),
        ],
        const SizedBox(height: Space.x2),
        MetaText(
          'The code (${widget.row.code}) never changes: listings and '
          'profiles keep using it.',
        ),
        const SizedBox(height: Space.x3),
        OutcomeNotice(_problem),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            FilledButton(
              key: const Key('reference-edit-save'),
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save changes'),
            ),
            TextButton(
              key: const Key('reference-edit-cancel'),
              onPressed: _saving ? null : widget.onCancel,
              child: const Text('Cancel'),
            ),
          ],
        ),
      ],
    );
  }
}
