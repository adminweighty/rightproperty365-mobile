import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/brand.dart';
import '../applications/applications_repository.dart' show ChosenFile;
import 'contacts_repository.dart';
import 'contacts_tools.dart';

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.status == 403
    ? 'Only the owner and managers of the organisation can do this.'
    : failure.fields.isNotEmpty
    ? failure.fields.values.join(' ')
    : failure.message;

/// Saves the book as a CSV through the phone's "save as" screen.
Future<void> exportContactBook(BuildContext context, ContactBook book) async {
  final services = AppScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  try {
    final bytes = await services.contactTools.export(book.id);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final saved = await services.saveFile(
      name: 'contacts-$today.csv',
      bytes: Uint8List.fromList(bytes),
      mimeType: 'text/csv',
    );
    if (saved) {
      say(
        'Saved. The file holds people’s contact details: keep it somewhere '
        'safe.',
      );
    }
  } on ApiFailure catch (failure) {
    say(_plain(failure));
  }
}

/// Import from a CSV: choose the file, see what each row would do, then
/// import the new ones. Nothing is saved before "Import".
class ContactImportScreen extends StatefulWidget {
  const ContactImportScreen({super.key, required this.book});

  final ContactBook book;

  @override
  State<ContactImportScreen> createState() => _ContactImportScreenState();
}

class _ContactImportScreenState extends State<ContactImportScreen> {
  ChosenFile? _file;
  ImportReport? _preview;
  ImportReport? _done;
  bool _busy = false;
  String? _problem;

  Future<void> _send(ChosenFile file, {required bool dryRun}) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final report = await AppScope.of(context).contactTools
          .import(widget.book.id, file, dryRun: dryRun);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _file = file;
        if (dryRun) {
          _preview = report;
        } else {
          _done = report;
        }
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = _plain(failure);
      });
    }
  }

  Future<void> _choose() async {
    final file = await AppScope.of(context)
        .pickApplicationFile(camera: false, accept: const ['csv']);
    if (file == null || !mounted) return;
    setState(() {
      _preview = null;
      _done = null;
    });
    await _send(file, dryRun: true);
  }

  String _count(int n, String one, [String? many]) =>
      '$n ${n == 1 ? one : many ?? '${one}s'}';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    final preview = _preview;
    final done = _done;
    return Scaffold(
      appBar: AppBar(title: const Text('Import contacts')),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          Text(
            'A CSV file (a spreadsheet saved as .csv) of up to 5,000 rows, '
            'with a header row. Only the name column is required. The '
            'columns read are: ${contactImportColumns.join(', ')}. Several '
            'emails, phones or tags in one cell are separated by ";".',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x2),
          Text(
            'Import only people who expect to hear from you. A contact that '
            'is already in the book is never overwritten.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x3),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('import-choose'),
              onPressed: _busy ? null : _choose,
              icon: const Icon(Icons.upload_file_outlined),
              label: Text(_file == null ? 'Choose a file' : 'Choose another'),
            ),
          ),
          if (_busy) ...[
            const SizedBox(height: Space.x3),
            Semantics(
              liveRegion: true,
              child: Text('Reading the file…', style: text.bodyMedium),
            ),
          ],
          if (_problem != null) ...[
            const SizedBox(height: Space.x3),
            Semantics(
              liveRegion: true,
              child: Text(
                _problem!,
                key: const Key('import-problem'),
                style: text.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
          if (done != null) ...[
            const SizedBox(height: Space.x4),
            Semantics(
              liveRegion: true,
              child: Text(
                '${_count(done.created ?? done.create, 'contact')} imported '
                'from ${_file!.name}.',
                key: const Key('import-done'),
                style: text.titleMedium,
              ),
            ),
            if (done.duplicate + done.error > 0)
              Text(
                '${_count(done.duplicate + done.error, 'row')} left out.',
                style: text.bodyMedium,
              ),
            const SizedBox(height: Space.x3),
            FilledButton(
              key: const Key('import-finish'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Back to contacts'),
            ),
          ] else if (preview != null) ...[
            const SizedBox(height: Space.x4),
            Text(_file!.name, style: text.titleMedium),
            Text(
              [
                '${_count(preview.create, 'new contact')} to import',
                if (preview.duplicate > 0)
                  '${_count(preview.duplicate, 'duplicate')} left out',
                if (preview.error > 0)
                  '${_count(preview.error, 'row')} with a problem',
              ].join(' · '),
              key: const Key('import-summary'),
              style: text.bodyLarge,
            ),
            const SizedBox(height: Space.x3),
            FilledButton(
              key: const Key('import-run'),
              onPressed: _busy || preview.create == 0
                  ? null
                  : () => _send(_file!, dryRun: false),
              child: Text(
                preview.create == 0
                    ? 'Nothing to import'
                    : 'Import ${_count(preview.create, 'contact')}',
              ),
            ),
            if (preview.skipped.isNotEmpty) ...[
              const SizedBox(height: Space.x4),
              const SectionHeading('Rows left out'),
              const SizedBox(height: Space.x2),
              for (final r in preview.skipped.take(100))
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x2),
                  child: Text(
                    'Row ${r.row}${r.name.isEmpty ? '' : ' (${r.name})'}: '
                    '${r.problem}',
                    style: text.bodyMedium,
                  ),
                ),
              if (preview.skipped.length > 100)
                Text(
                  'And ${preview.skipped.length - 100} more.',
                  style: text.bodySmall?.copyWith(color: c.muted),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Chooses the duplicate to merge into [keep], then merges after a
/// confirmation. Pops true when it is done.
class MergeContactScreen extends StatefulWidget {
  const MergeContactScreen({super.key, required this.book, required this.keep});

  final ContactBook book;
  final Contact keep;

  @override
  State<MergeContactScreen> createState() => _MergeContactScreenState();
}

class _MergeContactScreenState extends State<MergeContactScreen> {
  final _search = TextEditingController();
  Timer? _wait;
  List<Contact>? _found;
  String? _problem;
  bool _busy = false;
  int _asked = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_found == null && _asked == 0) _find();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final ask = ++_asked;
    try {
      final page = await AppScope.of(context).contacts
          .list(widget.book.id, query: _search.text);
      if (!mounted || ask != _asked) return;
      setState(() {
        _problem = null;
        _found = [
          for (final c in page.items)
            if (c.id != widget.keep.id && c.mergedInto == null) c,
        ];
      });
    } on ApiFailure catch (failure) {
      if (mounted && ask == _asked) setState(() => _problem = _plain(failure));
    }
  }

  Future<void> _merge(Contact other) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Merge ${other.name} into ${widget.keep.name}?'),
        content: Text(
          'The notes, reminders, history, emails, phones and listings of '
          '${other.name} move onto ${widget.keep.name}. ${other.name} is '
          'then kept only as a marker. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('merge-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Merge'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await AppScope.of(context).contactTools
          .merge(widget.book.id, widget.keep.id, [other.id]);
      navigator.pop(true);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = _plain(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final found = _found;
    return Scaffold(
      appBar: AppBar(title: const Text('Merge a duplicate')),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          Text(
            'Choose the contact that is the same person as '
            '${widget.keep.name}. Everything on it moves onto '
            '${widget.keep.name}.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x3),
          TextField(
            key: const Key('merge-search'),
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'Search by name, email or phone',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) {
              _wait?.cancel();
              _wait = Timer(const Duration(milliseconds: 350), _find);
            },
          ),
          if (_problem != null) ...[
            const SizedBox(height: Space.x3),
            Semantics(
              liveRegion: true,
              child: Text(
                _problem!,
                key: const Key('merge-problem'),
                style: text.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
          const SizedBox(height: Space.x3),
          if (found == null && _problem == null)
            const Center(child: CircularProgressIndicator())
          else if (found != null && found.isEmpty)
            Text('No other contact matches.', style: text.bodyLarge),
          for (final c in found ?? const <Contact>[])
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x2),
              child: BrandCard(
                key: Key('merge-${c.id}'),
                onTap: _busy ? null : () => _merge(c),
                child: Padding(
                  padding: const EdgeInsets.all(Space.x3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name, style: text.titleSmall),
                      Text(
                        [...c.emails, ...c.phones].join(' · '),
                        style: text.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
