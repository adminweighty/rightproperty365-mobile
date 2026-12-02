import '../../../core/api/api_client.dart';
import '../accounts/users_data.dart'
    show auditActionLabels, auditTargetLabels, uuidPattern;
import '../admin_data.dart' show titleFromCode;
import '../kit/admin_format.dart';

// ---------------------------------------------------------------------------
// Email delivery
// ---------------------------------------------------------------------------

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
String _str(Object? v) => v is String ? v : (v == null ? '' : '$v');
String? _opt(Object? v) => v is String && v.isNotEmpty ? v : null;

/// What happened to the email accepted in one period.
class EmailCounts {
  const EmailCounts({
    this.accepted = 0,
    this.delivered = 0,
    this.delayed = 0,
    this.bounced = 0,
    this.complained = 0,
    this.suppressed = 0,
    this.failed = 0,
    this.bounceRate,
    this.complaintRate,
  });

  factory EmailCounts.fromJson(Map<String, dynamic> j) => EmailCounts(
    accepted: _int(j['accepted']),
    delivered: _int(j['delivered']),
    delayed: _int(j['delayed']),
    bounced: _int(j['bounced']),
    complained: _int(j['complained']),
    suppressed: _int(j['suppressed']),
    failed: _int(j['failed']),
    bounceRate: _opt(j['bounce_rate']),
    complaintRate: _opt(j['complaint_rate']),
  );

  final int accepted, delivered, delayed, bounced, complained, suppressed;
  final int failed;

  /// A fraction as a decimal string ("0.0123"); null when nothing was
  /// accepted.
  final String? bounceRate, complaintRate;
}

/// Spike kinds in words.
const emailAlertLabels = {
  'BOUNCE_SPIKE': 'Bounce spike',
  'COMPLAINT_SPIKE': 'Spam complaints spike',
};

/// A bounce or spam-complaint spike.
class EmailAlert {
  const EmailAlert({
    required this.id,
    required this.kind,
    this.windowStart = '',
    this.windowEnd = '',
    this.events = 0,
    this.accepted = 0,
    this.createdAt = '',
  });

  factory EmailAlert.fromJson(Map<String, dynamic> j) => EmailAlert(
    id: _str(j['id']),
    kind: _str(j['kind']),
    windowStart: _str(j['window_start']),
    windowEnd: _str(j['window_end']),
    events: _int(j['events']),
    accepted: _int(j['accepted']),
    createdAt: _str(j['created_at']),
  );

  final String id, kind, windowStart, windowEnd, createdAt;
  final int events, accepted;

  String get label => emailAlertLabels[kind] ?? sentenceFromCode(kind);
}

/// One email that bounced, was marked as spam or was refused.
class EmailProblem {
  const EmailProblem({
    this.kind = '',
    this.status = '',
    this.deliveryState,
    this.bounceType,
    this.reason,
    this.recipient = '',
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory EmailProblem.fromJson(Map<String, dynamic> j) => EmailProblem(
    kind: _str(j['kind']),
    status: _str(j['status']),
    deliveryState: _opt(j['delivery_state']),
    bounceType: _opt(j['bounce_type']),
    reason: _opt(j['reason']),
    recipient: _str(j['recipient']),
    createdAt: _str(j['created_at']),
    updatedAt: _str(j['updated_at']),
  );

  final String kind, status, recipient, createdAt, updatedAt;
  final String? deliveryState, bounceType, reason;

  /// "Marked as spam", "Bounced (permanent)" and so on.
  String get whatHappened {
    if (deliveryState == 'COMPLAINED') return 'Marked as spam';
    if (deliveryState == 'BOUNCED') {
      final permanent = RegExp(
        'permanent|hard',
        caseSensitive: false,
      ).hasMatch(bounceType ?? '');
      return permanent ? 'Bounced (permanent)' : 'Bounced (temporary)';
    }
    if (reason == 'suppressed') return 'Not sent: address suppressed';
    return 'Refused by the provider';
  }
}

/// `GET /v1/admin/email-deliveries`.
class EmailDeliveryOverview {
  const EmailDeliveryOverview({
    this.webhookConfigured = false,
    this.last24h = const EmailCounts(),
    this.last7d = const EmailCounts(),
    this.alerts = const [],
    this.problems = const [],
  });

  factory EmailDeliveryOverview.fromJson(Map<String, dynamic> j) =>
      EmailDeliveryOverview(
        webhookConfigured: j['webhook_configured'] == true,
        last24h: EmailCounts.fromJson(
          (j['last_24h'] as Map<String, dynamic>?) ?? const {},
        ),
        last7d: EmailCounts.fromJson(
          (j['last_7d'] as Map<String, dynamic>?) ?? const {},
        ),
        alerts: [
          for (final a in (j['alerts'] as List?) ?? const [])
            if (a is Map<String, dynamic>) EmailAlert.fromJson(a),
        ],
        problems: [
          for (final p in (j['problems'] as List?) ?? const [])
            if (p is Map<String, dynamic>) EmailProblem.fromJson(p),
        ],
      );

  final bool webhookConfigured;
  final EmailCounts last24h, last7d;
  final List<EmailAlert> alerts;
  final List<EmailProblem> problems;
}

/// Suppression reasons in words.
const suppressionReasonLabels = {
  'HARD_BOUNCE': 'Address bounced permanently',
  'COMPLAINT': 'Marked our email as spam',
};

/// An address we stopped emailing, known only by its hash.
class EmailSuppression {
  const EmailSuppression({
    required this.hash,
    this.reason = '',
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory EmailSuppression.fromJson(Map<String, dynamic> j) => EmailSuppression(
    hash: _str(j['hash']),
    reason: _str(j['reason']),
    createdAt: _str(j['created_at']),
    updatedAt: _str(j['updated_at']),
  );

  final String hash, reason, createdAt, updatedAt;

  /// The first 12 characters of the hash.
  String get fingerprint => hash.length > 12 ? hash.substring(0, 12) : hash;

  String get reasonLabel =>
      suppressionReasonLabels[reason] ?? sentenceFromCode(reason);
}

/// "1.2%": a rate sent as a fraction. 0 and 10% or more have no decimal;
/// a missing or unreadable rate is "–".
String rateText(String? rate) {
  final value = double.tryParse(rate ?? '');
  if (value == null || value.isNaN || value.isInfinite) return '–';
  final percent = value * 100;
  if (percent == 0 || percent.abs() >= 10) return '${percent.round()}%';
  return '${percent.toStringAsFixed(1)}%';
}

/// "saved-search-alert" → "Saved search alert".
String emailKindLabel(String kind) {
  final words = kind.replaceAll(RegExp('[-_]+'), ' ').trim();
  if (words.isEmpty) return 'Email';
  return words[0].toUpperCase() + words.substring(1);
}

/// The email delivery requests.
class EmailDeliveriesAdmin {
  const EmailDeliveriesAdmin(this.api);
  final ApiClient api;

  static const _base = '/v1/admin/email-deliveries';

  Future<EmailDeliveryOverview> overview() async =>
      EmailDeliveryOverview.fromJson((await api.get(_base)).body);

  /// One address looked up, or the latest 200 when [email] is empty.
  Future<List<EmailSuppression>> suppressions({String? email}) async {
    final body = (await api.get(
      withQuery('$_base/suppressions', {'email': email}),
    )).body;
    return [
      for (final s in (body['items'] as List?) ?? const [])
        if (s is Map<String, dynamic>) EmailSuppression.fromJson(s),
    ];
  }

  /// Clears a suppression. False when it was already cleared (404).
  Future<bool> clear(String hash, String reason) async {
    try {
      await api.deleteJson('$_base/suppressions/${Uri.encodeComponent(hash)}', {
        'reason': reason.trim(),
      });
      return true;
    } on ApiFailure catch (f) {
      if (f.status == 404) return false;
      rethrow;
    }
  }
}

// ---------------------------------------------------------------------------
// Upload scanning
// ---------------------------------------------------------------------------

/// File kinds the scanner checks, in words.
const scanKindLabels = {
  'ONBOARDING_DOCUMENT': 'Verification document',
  'APPLICATION_FILE': 'Application file',
  'LEDGER_ATTACHMENT': 'Books attachment',
  'AGREEMENT_DOCUMENT': 'Agreement PDF',
};

/// A file kind in words; "File" when none is given.
String scanKindLabel(String kind) =>
    kind.isEmpty ? 'File' : (scanKindLabels[kind] ?? sentenceFromCode(kind));

/// After this many minutes a waiting file is a warning.
const pendingAlertMinutes = 15;

/// One file being checked, or one removed as unsafe.
class FileScanItem {
  const FileScanItem({
    required this.id,
    this.kind = '',
    this.status = '',
    this.signature,
    this.sizeBytes,
    this.attempts = 0,
    this.lastError,
    this.nextAttemptAt,
    this.uploadedAt,
    this.scannedAt,
    this.uploader,
  });

  factory FileScanItem.fromJson(Map<String, dynamic> j) => FileScanItem(
    id: _str(j['id']),
    kind: _str(j['kind']),
    status: _str(j['status']),
    signature: _opt(j['signature']),
    sizeBytes: (j['size_bytes'] as num?)?.toInt(),
    attempts: _int(j['attempts']),
    lastError: _opt(j['last_error']),
    nextAttemptAt: _opt(j['next_attempt_at']),
    uploadedAt: _opt(j['uploaded_at']),
    scannedAt: _opt(j['scanned_at']),
    uploader: _uploader(j['uploaded_by'] ?? j['uploader']),
  );

  static String? _uploader(Object? v) => switch (v) {
    final String s when s.trim().isNotEmpty => s.trim(),
    final Map<String, dynamic> m =>
      _opt(m['name']?.toString().trim()) ?? _opt(m['email']?.toString().trim()),
    _ => null,
  };

  final String id, kind, status;
  final String? signature, lastError, nextAttemptAt, uploadedAt, scannedAt;
  final int? sizeBytes;
  final int attempts;

  /// Who uploaded it, when the API says.
  final String? uploader;

  String get kindLabel => scanKindLabel(kind);
}

/// `GET /v1/admin/file-scans`, read tolerantly.
class FileScanReport {
  const FileScanReport({
    required this.fetchedAt,
    this.scanner = '',
    this.counts = const {},
    this.oldestPendingAt,
    this.pending = const [],
    this.infected = const [],
    this.processCounts = const [],
  });

  factory FileScanReport.fromJson(Map<String, dynamic> j, DateTime fetchedAt) {
    final counts = j['counts'];
    final process = j['process_counts'];
    List<FileScanItem> items(Object? list) => [
      for (final i in (list is List ? list : const []))
        if (i is Map<String, dynamic> && _str(i['id']).isNotEmpty)
          FileScanItem.fromJson(i),
    ];
    return FileScanReport(
      fetchedAt: fetchedAt,
      scanner: _str(j['scanner']).trim().toLowerCase(),
      counts: {
        if (counts is Map)
          for (final e in counts.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
      },
      oldestPendingAt: _opt(j['oldest_pending_at']),
      pending: items(j['pending']),
      infected: items(j['infected']),
      processCounts: _ordered({
        if (process is Map)
          for (final e in process.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
      }),
    );
  }

  static const _knownProcess = [
    'sync.CLEAN',
    'sync.INFECTED',
    'sync.ERROR',
    'async.CLEAN',
    'async.INFECTED',
    'async.ERROR',
  ];

  static List<(String, int)> _ordered(Map<String, int> counts) => [
    for (final k in _knownProcess)
      if (counts.containsKey(k)) (k, counts[k]!),
    for (final k
        in counts.keys.where((k) => !_knownProcess.contains(k)).toList()
          ..sort())
      (k, counts[k]!),
  ];

  final DateTime fetchedAt;

  /// Lower-cased; empty or "none" when scanning is off.
  final String scanner;
  final Map<String, int> counts;
  final String? oldestPendingAt;
  final List<FileScanItem> pending, infected;

  /// `(key, files)`, the six known keys first, then the rest sorted.
  final List<(String, int)> processCounts;

  bool get scanning => scanner.isNotEmpty && scanner != 'none';

  /// "ClamAV", else as sent.
  String get scannerName => scanner == 'clamav' ? 'ClamAV' : scanner;

  int count(String status) => counts[status] ?? 0;

  bool get anyCount => counts.values.any((n) => n > 0);

  /// Whether any listed file names its uploader.
  bool get showsUploader =>
      [...pending, ...infected].any((i) => i.uploader != null);

  /// How long the oldest waiting file has waited, at fetch time.
  Duration? get oldestWait {
    final at = DateTime.tryParse(oldestPendingAt ?? '');
    if (at == null) return null;
    final wait = fetchedAt.toUtc().difference(at.toUtc());
    return wait.isNegative ? Duration.zero : wait;
  }
}

/// "Images checked on upload: clean".
String processLabel(String key) {
  final dot = key.indexOf('.');
  if (dot < 0) return sentenceFromCode(key);
  final source = key.substring(0, dot);
  final outcome = key.substring(dot + 1);
  final sourceText = switch (source) {
    'sync' => 'Images checked on upload',
    'async' => 'Documents checked by this process',
    _ => sentenceFromCode(source),
  };
  final outcomeText = switch (outcome) {
    'CLEAN' => 'clean',
    'INFECTED' => 'unsafe, refused',
    'ERROR' => 'could not be checked',
    _ => outcome.toLowerCase().replaceAll('_', ' '),
  };
  return '$sourceText: $outcomeText';
}

/// "12 bytes", "3 KB", "1.5 MB", "24 MB"; null is "Unknown size".
String sizeText(int? bytes) {
  if (bytes == null) return 'Unknown size';
  if (bytes < 1024) return plural(bytes, 'byte');
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  final mb = bytes / (1024 * 1024);
  return mb < 10 ? '${mb.toStringAsFixed(1)} MB' : '${mb.round()} MB';
}

/// "under a minute", "5 minutes", "2 hours 3 minutes", "1 day 4 hours".
String waitText(Duration wait) {
  final minutes = wait.inMinutes;
  if (minutes < 1) return 'under a minute';
  if (minutes < 60) return plural(minutes, 'minute');
  final hours = wait.inHours;
  if (hours < 24) {
    return '${plural(hours, 'hour')} ${plural(minutes % 60, 'minute')}';
  }
  return '${plural(wait.inDays, 'day')} ${plural(hours % 24, 'hour')}';
}

/// The upload scanning request.
class FileScansAdmin {
  const FileScansAdmin(this.api);
  final ApiClient api;

  Future<FileScanReport> report({DateTime? now}) async {
    final body = (await api.get('/v1/admin/file-scans')).body;
    return FileScanReport.fromJson(body, now ?? DateTime.now().toUtc());
  }
}

// ---------------------------------------------------------------------------
// Audit log
// ---------------------------------------------------------------------------

/// Records per page of the audit log.
const auditPageSize = 25;

/// The longest `target_id` the page accepts.
const auditTargetIdMax = 200;

/// "What was changed" filter labels.
const auditTargetFilterLabels = {
  'USER': 'Accounts',
  'SUBSCRIPTION_PLAN': 'Plans',
  'SUBSCRIPTION': 'Subscriptions',
  'REFERENCE_ITEM': 'Reference data',
};

/// One record of the audit log, with the administrator who acted.
class AuditRecord {
  const AuditRecord({
    required this.id,
    required this.action,
    required this.targetType,
    required this.targetId,
    this.actorUserId,
    this.actorName = '',
    this.targetLabel = '',
    this.reason = '',
    this.before,
    this.after,
    this.at = '',
  });

  factory AuditRecord.fromJson(Map<String, dynamic> j) => AuditRecord(
    id: _str(j['id']),
    action: _str(j['action']),
    targetType: _str(j['target_type']),
    targetId: _str(j['target_id']),
    actorUserId: _opt(j['actor_user_id']),
    actorName: _str(j['actor_name']),
    targetLabel: _str(j['target_label']),
    reason: _str(j['reason']),
    before: j['before'] as Map<String, dynamic>?,
    after: j['after'] as Map<String, dynamic>?,
    at: _str(j['at']),
  );

  final String id, action, targetType, targetId, actorName, targetLabel;
  final String reason, at;

  /// Null when the system acted.
  final String? actorUserId;
  final Map<String, dynamic>? before, after;

  String get actionLabel => auditActionLabels[action] ?? titleFromCode(action);
  String get targetBadge =>
      auditTargetLabels[targetType] ?? titleFromCode(targetType);

  /// "the system" when no name is given.
  String get actorText => actorName.isEmpty ? 'the system' : actorName;
  String get targetText => targetLabel.isEmpty ? targetId : targetLabel;

  /// Whether "What changed" has anything to show.
  bool get hasChanges =>
      (before?.isNotEmpty ?? false) || (after?.isNotEmpty ?? false);
}

/// The audit log's filters; null means any.
typedef AuditFilters = ({
  String? targetType,
  String? targetId,
  String? action,
  String? actorUserId,
});

/// No filter at all.
const AuditFilters noAuditFilters = (
  targetType: null,
  targetId: null,
  action: null,
  actorUserId: null,
);

/// [filters] with unknown or malformed values dropped.
AuditFilters cleanAuditFilters(AuditFilters filters) {
  String? keep(String? v, bool Function(String) ok) {
    final t = v?.trim() ?? '';
    return t.isNotEmpty && ok(t) ? t : null;
  }

  return (
    targetType: keep(filters.targetType, auditTargetLabels.containsKey),
    targetId: keep(filters.targetId, (v) => v.length <= auditTargetIdMax),
    action: keep(filters.action, auditActionLabels.containsKey),
    actorUserId: keep(filters.actorUserId, uuidPattern.hasMatch),
  );
}

/// The audit log request.
class AuditAdmin {
  const AuditAdmin(this.api);
  final ApiClient api;

  Future<Paged<AuditRecord>> list(AuditFilters f, int page) async {
    final body = (await api.get(
      withQuery('/v1/admin/audit', {
        'target_type': f.targetType,
        'target_id': f.targetId,
        'action': f.action,
        'actor_user_id': f.actorUserId,
        'page': page,
        'page_size': auditPageSize,
      }),
    )).body;
    return Paged.fromJson(body, AuditRecord.fromJson);
  }
}
