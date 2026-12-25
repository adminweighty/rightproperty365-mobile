import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// What visitors can report about a listing.
const reportReasonLabels = {
  'FRAUD': 'Looks like a scam',
  'MISLEADING': 'Misleading details or photos',
  'ALREADY_SOLD_OR_LET': 'Already sold or let',
  'WRONG_PRICE': 'Wrong price',
  'DUPLICATE': 'Listed more than once',
  'OFFENSIVE': 'Offensive',
  'OTHER': 'Something else',
};

/// A report reason in words; an unknown code as it came.
String reportReasonText(String code) => reportReasonLabels[code] ?? code;

/// A scam report stands out; every other reason is a warning.
Tone reportReasonTone(String code) =>
    code == 'FRAUD' ? Tone.danger : Tone.warning;

/// The listing a report is about.
class ReportedListing {
  const ReportedListing({
    required this.id,
    this.slug = '',
    this.title = '',
    this.reference = '',
    this.status = '',
    this.marketCode = '',
    this.openReports = 0,
  });

  factory ReportedListing.fromJson(Map<String, dynamic>? json) {
    final j = json ?? const {};
    return ReportedListing(
      id: j['id'] as String? ?? '',
      slug: j['slug'] as String? ?? '',
      title: j['title'] as String? ?? '',
      reference: j['reference'] as String? ?? '',
      status: j['status'] as String? ?? '',
      marketCode: j['market_code'] as String? ?? '',
      openReports: (j['open_reports'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String slug;
  final String title;
  final String reference;

  /// The listing's status code.
  final String status;
  final String marketCode;

  /// Open reports on this listing.
  final int openReports;

  /// "published", "pending review".
  String get statusWords => status.toLowerCase().replaceAll('_', ' ');
}

/// What a visitor reported about a listing, and what was decided.
class ListingReport {
  const ListingReport({
    required this.id,
    required this.listing,
    required this.reason,
    this.note,
    this.reporter = '',
    this.status = 'OPEN',
    this.createdAt = '',
    this.decidedBy,
    this.decidedAt,
    this.decisionNote,
  });

  factory ListingReport.fromJson(Map<String, dynamic> j) {
    String? str(Object? v) => v is String && v.isNotEmpty ? v : null;
    return ListingReport(
      id: j['id'] as String? ?? '',
      listing: ReportedListing.fromJson(
        j['listing'] is Map<String, dynamic>
            ? j['listing'] as Map<String, dynamic>
            : null,
      ),
      reason: j['reason'] as String? ?? '',
      note: str(j['note']),
      reporter: j['reporter'] as String? ?? '',
      status: j['status'] as String? ?? 'OPEN',
      createdAt: j['created_at'] as String? ?? '',
      decidedBy: str(j['decided_by']),
      decidedAt: str(j['decided_at']),
      decisionNote: str(j['decision_note']),
    );
  }

  final String id;
  final ReportedListing listing;

  /// The reason code.
  final String reason;

  /// The reporter's own words.
  final String? note;
  final String reporter;

  /// OPEN, DISMISSED or ACTIONED.
  final String status;
  final String createdAt;
  final String? decidedBy;
  final String? decidedAt;
  final String? decisionNote;

  bool get open => status == 'OPEN';

  /// "Dismissed by Tariro on 3 Dec 2026: duplicate report".
  String get decisionText {
    final verb = status == 'DISMISSED' ? 'Dismissed' : 'Acted on';
    return '$verb by ${decidedBy ?? 'a moderator'}'
        '${decidedAt == null ? '' : ' on ${formatWhen(decidedAt)}'}'
        '${decisionNote == null ? '' : ': $decisionNote'}';
  }
}

/// A decision on a report: dismiss, warn or unpublish.
enum ReportDecision {
  dismiss('dismiss', 'note'),
  warn('warn', 'message'),
  unpublish('unpublish', 'reason');

  const ReportDecision(this.path, this.field);

  /// The route under `/v1/admin/listing-reports/{id}/`.
  final String path;

  /// The body key of the text.
  final String field;
}

/// The reported listings API for administrators.
class ListingReportsAdmin {
  ListingReportsAdmin(this._api);

  final ApiClient _api;

  static const _base = '/v1/admin/listing-reports';

  /// One page of reports; [status] null for every report.
  Future<Paged<ListingReport>> list({String? status, int page = 1}) async {
    final body = (await _api.get(
      withQuery(_base, {'page': page, 'status': status}),
    )).body;
    return Paged.fromJson(body, ListingReport.fromJson);
  }

  /// Decides [id]; [text] is always sent, perhaps empty.
  Future<ListingReport?> decide(
    String id,
    ReportDecision decision,
    String text,
  ) async {
    final body = (await _api.postJson(
      '$_base/${Uri.encodeComponent(id)}/${decision.path}',
      {decision.field: text.trim()},
    )).body;
    final report = body['report'];
    return report is Map<String, dynamic>
        ? ListingReport.fromJson(report)
        : null;
  }
}
