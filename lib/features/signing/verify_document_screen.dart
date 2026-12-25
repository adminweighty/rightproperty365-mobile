import 'package:crypto/crypto.dart' show sha256;
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/brand.dart';
import '../admin/kit/admin_format.dart' show formatWhen;

/// "RPA-2026-000123".
final agreementReference = RegExp(r'^RPA-\d{4}-\d{6,}$');

String cleanReference(String raw) =>
    raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');

/// What the public check says about a completed document (`/v1/verify`).
/// It never carries names or the document itself.
class Verification {
  const Verification({
    this.match,
    this.document,
    this.reference = '',
    this.status = '',
    this.completedAt,
    this.originalSha256 = '',
    this.finalSha256 = '',
    this.signatures = 0,
    this.statement = '',
  });

  factory Verification.fromJson(Map<String, dynamic> json) => Verification(
    match: json['match'] as bool?,
    document: json['document'] as String?,
    reference: json['reference'] as String? ?? '',
    status: json['status'] as String? ?? '',
    completedAt: json['completed_at'] as String?,
    originalSha256: json['original_sha256'] as String? ?? '',
    finalSha256: json['final_sha256'] as String? ?? '',
    signatures: (json['signatures'] as num?)?.toInt() ?? 0,
    statement: json['statement'] as String? ?? '',
  );

  /// For an uploaded file only.
  final bool? match;

  /// FINAL or ORIGINAL, when an uploaded file matches.
  final String? document;
  final String reference;
  final String status;
  final String? completedAt;
  final String originalSha256;
  final String finalSha256;
  final int signatures;
  final String statement;
}

sealed class _Answer {}

class _Missing extends _Answer {
  _Missing(this.reference);
  final String reference;
}

class _NoMatch extends _Answer {
  _NoMatch(this.fileName, this.fingerprint);
  final String fileName;
  final String fingerprint;
}

class _Found extends _Answer {
  _Found(this.data, {this.fromFile = false});
  final Verification data;
  final bool fromFile;
}

/// Is this reference, or this PDF, a document completed on
/// RightProperty365? Open to everyone, signed in or not.
class VerifyDocumentScreen extends StatefulWidget {
  const VerifyDocumentScreen({super.key, this.reference});

  /// Checked as soon as the screen opens (`/verify?reference=`).
  final String? reference;

  @override
  State<VerifyDocumentScreen> createState() => _VerifyDocumentScreenState();
}

class _VerifyDocumentScreenState extends State<VerifyDocumentScreen> {
  late final _reference = TextEditingController(
    text: switch (cleanReference(widget.reference ?? '')) {
      final r when agreementReference.hasMatch(r) => r,
      _ => '',
    },
  );
  String? _referenceError;
  String? _problem;
  String? _busy;
  _Answer? _answer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reference.text.isNotEmpty) _checkReference();
  }

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  String _plain(ApiFailure f) => f.isNetwork
      ? 'We could not reach the service. Check your connection and try again.'
      : f.status == 429
      ? 'Too many checks from here. Wait a minute and try again.'
      : f.fields['file'] ?? f.message;

  Future<void> _checkReference() async {
    final clean = cleanReference(_reference.text);
    final error = clean.isEmpty
        ? 'Enter the reference, like RPA-2026-000123.'
        : !agreementReference.hasMatch(clean)
        ? 'A reference looks like RPA-2026-000123.'
        : null;
    setState(() {
      _referenceError = error;
      _problem = null;
    });
    if (error != null) return;
    final api = AppScope.of(context).api;
    setState(() => _busy = 'reference');
    _Answer? answer;
    String? problem;
    try {
      answer = _Found(
        Verification.fromJson(
          (await api.get('/v1/verify/${Uri.encodeComponent(clean)}')).body,
        ),
      );
    } on ApiFailure catch (failure) {
      if (failure.status == 404) {
        answer = _Missing(clean);
      } else {
        problem = _plain(failure);
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _answer = answer ?? _answer;
      _problem = problem;
    });
  }

  Future<void> _checkFile() async {
    final services = AppScope.of(context);
    final file = await services.pickApplicationFile(
      camera: false,
      accept: const ['pdf'],
    );
    if (file == null || !mounted) return;
    if (!file.name.toLowerCase().endsWith('.pdf')) {
      setState(() => _problem = 'Choose the PDF you were sent.');
      return;
    }
    setState(() {
      _busy = 'file';
      _problem = null;
    });
    _Answer? answer;
    String? problem;
    final fingerprint = sha256.convert(file.bytes).toString();
    try {
      final data = Verification.fromJson(
        (await services.api.postFile(
          '/v1/verify',
          field: 'file',
          bytes: file.bytes,
          fileName: file.name,
          contentType: 'application/pdf',
        )).body,
      );
      answer = data.match == false
          ? _NoMatch(file.name, fingerprint)
          : _Found(data, fromFile: true);
    } on ApiFailure catch (failure) {
      if (failure.status == 404) {
        answer = _NoMatch(file.name, fingerprint);
      } else {
        problem = _plain(failure);
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _answer = answer ?? _answer;
      _problem = problem;
    });
  }

  Widget _result(BuildContext context, _Answer answer) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    Widget card(IconData icon, Color color, String title, List<Widget> body) =>
        Semantics(
          liveRegion: true,
          container: true,
          child: BrandCard(
            key: const Key('verify-result'),
            child: Padding(
              padding: const EdgeInsets.all(Space.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(child: Icon(icon, color: color)),
                      const SizedBox(width: Space.x2),
                      Expanded(child: Text(title, style: text.titleMedium)),
                    ],
                  ),
                  const SizedBox(height: Space.x2),
                  ...body,
                ],
              ),
            ),
          ),
        );
    Widget fact(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: Space.x2),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.bodySmall?.copyWith(color: c.muted)),
            SelectableText(value, style: text.bodyMedium),
          ],
        ),
      ),
    );
    switch (answer) {
      case _Missing(:final reference):
        return card(
          Icons.help_outline,
          c.warning,
          'No completed document has the reference $reference',
          [
            Text(
              'Check the reference on the audit report, the last page of '
              'the PDF. A document that is still out for signature, or was '
              'cancelled or declined, cannot be checked here.',
              style: text.bodyMedium,
            ),
          ],
        );
      case _NoMatch(:final fileName, :final fingerprint):
        return card(
          Icons.cancel_outlined,
          c.danger,
          'This file does not match any completed document',
          [
            Text(
              '$fileName is not, byte for byte, a document completed on '
              'RightProperty365. It may have been changed, printed and '
              'scanned, or saved again by another program. Ask the sender '
              'for the copy they emailed.',
              style: text.bodyMedium,
            ),
            fact('SHA-256 of your file', fingerprint),
          ],
        );
      case _Found(:final data, :final fromFile):
        return card(
          Icons.check_circle_outline,
          c.success,
          !fromFile
              ? 'This reference is a completed document'
              : data.document == 'ORIGINAL'
              ? 'This file is the original of a completed document'
              : 'This file is a completed document, unchanged',
          [
            Text(
              !fromFile
                  ? 'Compare the fingerprint below with your copy, or '
                        'choose the PDF to have it checked for you. We '
                        'never show names or the document here.'
                  : data.document == 'ORIGINAL'
                  ? 'It is the document as it was sent, before anyone '
                        'signed. The signed copy has a different '
                        'fingerprint, listed below.'
                  : 'Its SHA-256 fingerprint is the one recorded when '
                        'everybody had signed, so not a single byte has '
                        'changed since.',
              style: text.bodyMedium,
            ),
            fact('Reference', data.reference),
            if (data.completedAt != null)
              fact('Completed', formatWhen(data.completedAt)),
            fact('Signatures and approvals', '${data.signatures}'),
            fact('SHA-256 of the final PDF', data.finalSha256),
            fact('SHA-256 of the original', data.originalSha256),
            if (data.statement.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.x3),
                child: Text(data.statement, style: text.bodySmall),
              ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Check a signed document')),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          Text(
            'Find out whether a document was completed on RightProperty365 '
            'and has not been changed since.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x4),
          const SectionHeading('Check a reference'),
          const SizedBox(height: Space.x2),
          TextField(
            key: const Key('verify-reference'),
            controller: _reference,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Reference',
              helperText:
                  'On the audit report, the last page of the signed PDF.',
              helperMaxLines: 3,
              errorText: _referenceError,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _checkReference(),
          ),
          const SizedBox(height: Space.x2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              key: const Key('verify-check'),
              onPressed: _busy == null ? _checkReference : null,
              child: Text(_busy == 'reference' ? 'Checking…' : 'Check'),
            ),
          ),
          const SizedBox(height: Space.x5),
          const SectionHeading('Check a PDF'),
          const SizedBox(height: Space.x2),
          Text(
            'Choose the PDF you were sent. It is compared with our record '
            'and is not kept.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('verify-file'),
              onPressed: _busy == null ? _checkFile : null,
              icon: const Icon(Icons.upload_file_outlined),
              label: Text(_busy == 'file' ? 'Checking…' : 'Choose a PDF'),
            ),
          ),
          if (_problem != null) ...[
            const SizedBox(height: Space.x3),
            Semantics(
              liveRegion: true,
              child: Text(
                _problem!,
                key: const Key('verify-problem'),
                style: text.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
          if (_answer != null) ...[
            const SizedBox(height: Space.x5),
            _result(context, _answer!),
          ],
        ],
      ),
    );
  }
}
