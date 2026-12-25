/// Moving contacts in and out of a book, and merging duplicates (API
/// 0.31.0). Import and export are for the owner and managers; the API
/// decides and records each export.
library;

import 'dart:typed_data';

import '../../core/api/api_client.dart';
import '../applications/applications_repository.dart' show ChosenFile;

const maxContactImportBytes = 5 * 1024 * 1024;

/// The columns an import reads, in any order; only the name is required.
const contactImportColumns = [
  'name',
  'type',
  'stage',
  'emails',
  'phones',
  'tags',
  'source',
  'marketing_granted',
  'marketing_source',
  'last_contact_at',
  'notes',
];

/// One row of the file: what would happen to it, or what is wrong.
class ImportRow {
  const ImportRow({
    required this.row,
    required this.status,
    this.name = '',
    this.problem,
  });

  factory ImportRow.fromJson(Map<String, dynamic> json) {
    final errors = json['errors'];
    final earlier = json['duplicate_of_row'];
    return ImportRow(
      row: (json['row'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? '',
      name: json['name'] as String? ?? '',
      problem: switch (json['status']) {
        'ERROR' =>
          errors is Map
              ? errors.entries.map((e) => '${e.key}: ${e.value}').join('; ')
              : errors is List
              ? errors.join('; ')
              : json['message'] as String? ?? 'This row cannot be read.',
        'DUPLICATE' =>
          earlier is num
              ? 'The same person as row $earlier.'
              : 'Already in your contacts.',
        _ => null,
      },
    );
  }

  /// The row number in the file, the header being row 1.
  final int row;

  /// CREATE, DUPLICATE or ERROR.
  final String status;
  final String name;
  final String? problem;
}

class ImportReport {
  const ImportReport({
    required this.dryRun,
    this.create = 0,
    this.duplicate = 0,
    this.error = 0,
    this.created,
    this.rows = const [],
  });

  factory ImportReport.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] as Map<String, dynamic>? ?? const {};
    int n(String key) => (summary[key] as num?)?.toInt() ?? 0;
    return ImportReport(
      dryRun: json['dry_run'] == true,
      create: n('create'),
      duplicate: n('duplicate'),
      error: n('error'),
      created:
          (summary['created'] as num?)?.toInt() ??
          (json['created'] as num?)?.toInt(),
      rows: [
        for (final r in (json['rows'] as List?) ?? const [])
          if (r is Map<String, dynamic>) ImportRow.fromJson(r),
      ],
    );
  }

  final bool dryRun;

  /// Rows that are (or were) new contacts.
  final int create;
  final int duplicate;
  final int error;

  /// Set on a real run: how many contacts were made.
  final int? created;
  final List<ImportRow> rows;

  /// The rows that will not be imported, in file order.
  List<ImportRow> get skipped => [
    for (final r in rows)
      if (r.problem != null) r,
  ];
}

class ContactToolsRepository {
  ContactToolsRepository(this._api);

  final ApiClient _api;

  String _base(String book) =>
      '/v1/agent/organisations/${Uri.encodeComponent(book)}/contacts';

  /// Reads a CSV of at most 5,000 rows. With [dryRun] nothing is saved: the
  /// answer says what each row would do. A real run creates only the rows
  /// that are new and valid, and never overwrites a contact.
  Future<ImportReport> import(
    String book,
    ChosenFile file, {
    required bool dryRun,
  }) async {
    if (!file.name.toLowerCase().endsWith('.csv')) {
      throw const ApiFailure(
        status: 400,
        code: 'UNSUPPORTED_FILE_TYPE',
        message: 'Choose a CSV file (a spreadsheet saved as .csv).',
      );
    }
    if (file.bytes.length > maxContactImportBytes) {
      throw const ApiFailure(
        status: 400,
        code: 'FILE_TOO_LARGE',
        message: 'That file is larger than 5 MB. Split it and import in parts.',
      );
    }
    return ImportReport.fromJson(
      (await _api.postFile(
        '${_base(book)}/import${dryRun ? '?dry_run=true' : ''}',
        field: 'file',
        bytes: file.bytes,
        fileName: file.name,
        contentType: 'text/csv',
      )).body,
    );
  }

  /// Every contact of the book as a CSV. Recorded in the activity log.
  Future<Uint8List> export(String book) =>
      _api.getBytes('${_base(book)}/export.csv');

  /// Moves everything from [mergeIds] onto [keepId]; the others stay as
  /// markers pointing at it. Cannot be undone.
  Future<void> merge(String book, String keepId, List<String> mergeIds) =>
      _api.postJson('${_base(book)}/merge', {
        'keep_id': keepId,
        'merge_ids': mergeIds,
      });
}
