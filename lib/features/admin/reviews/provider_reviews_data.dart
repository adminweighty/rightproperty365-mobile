import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// The most characters a moderation reason may have.
const moderationReasonMax = 500;

/// The moderation actions, in the order their buttons show.
const moderationActions = ['PUBLISH', 'HIDE', 'REJECT', 'REMOVE_REPLY'];

const _statusLabels = {
  'PENDING': 'Waiting to be checked',
  'PUBLISHED': 'Published',
  'HIDDEN': 'Hidden',
  'REJECTED': 'Rejected',
};

/// A review status in words; an unknown code in sentence case.
String reviewStatusText(String code) =>
    _statusLabels[code] ?? sentenceFromCode(code);

/// The colour of a review status.
Tone reviewStatusTone(String code) => switch (code) {
  'PENDING' => Tone.warning,
  'PUBLISHED' => Tone.success,
  'REJECTED' => Tone.danger,
  _ => Tone.neutral,
};

/// Whether [action] needs a reason: all but publishing.
bool moderationNeedsReason(String action) => action != 'PUBLISH';

/// The button of [action] on a review in [status].
String moderationVerb(String action, String status) => switch (action) {
  'PUBLISH' => status == 'PUBLISHED' ? 'Keep published' : 'Publish',
  'HIDE' => 'Hide',
  'REJECT' => 'Reject',
  _ => 'Remove the reply',
};

/// What became of the review, for "The review by X is …".
String moderationDone(String action, String status) => switch (action) {
  'PUBLISH' => status == 'PUBLISHED' ? 'kept published' : 'published',
  'HIDE' => 'hidden',
  'REJECT' => 'rejected',
  _ => 'left without its reply',
};

/// What an action does, for its confirm dialog.
const moderationExplained = {
  'PUBLISH':
      "It appears on the provider's profile and counts towards their "
      'average. Any open reports are closed.',
  'HIDE':
      "It leaves the provider's profile and the average. The reviewer is "
      'told the reason.',
  'REJECT': 'It is never published. The reviewer is told the reason.',
  'REMOVE_REPLY':
      "The provider's reply leaves the profile, and they cannot write "
      'another. The review stays as it is.',
};

/// What is wrong with a reason for [action], or null when it can be sent.
String? moderationReasonProblem(String action, String reason) {
  final length = reason.trim().runes.length;
  if (moderationNeedsReason(action) && length == 0) {
    return 'Give the reason. The reviewer is told it.';
  }
  if (length > moderationReasonMax) return 'Use at most 500 characters.';
  return null;
}

/// "12 of 500 characters", or how many too many.
String reasonCounterWords(String reason) {
  final length = reason.trim().runes.length;
  if (length > moderationReasonMax) {
    return '$length of $moderationReasonMax characters: '
        '${length - moderationReasonMax} too many';
  }
  return '$length of $moderationReasonMax characters';
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
int? _int(Object? v) =>
    v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
Map<String, dynamic>? _obj(Object? v) => v is Map<String, dynamic> ? v : null;
Object? _first(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    if (j[k] != null) return j[k];
  }
  return null;
}

/// "Chipo D." from a full name; "A customer" for none or an email.
String publicReviewerName(String? name) {
  final n = (name ?? '').trim();
  if (n.isEmpty || n.contains('@')) return 'A customer';
  final words = n.split(RegExp(r'\s+'));
  if (words.length == 1) return words.single;
  return '${words.first} ${words.last[0].toUpperCase()}.';
}

/// A report on a review.
class ReviewReport {
  const ReviewReport({
    this.id,
    required this.reason,
    this.status,
    this.createdAt,
  });

  static ReviewReport? fromJson(Object? json) {
    final j = _obj(json);
    final reason = j == null ? null : _str(j['reason']);
    if (j == null || reason == null) return null;
    return ReviewReport(
      id: _str(j['id']),
      reason: reason,
      status: _str(j['status']),
      createdAt: _str(_first(j, ['created_at', 'at'])),
    );
  }

  final String? id;
  final String reason;
  final String? status;
  final String? createdAt;

  /// An open report: OPEN, or no status at all.
  bool get open => status == null || status == 'OPEN';
}

/// A review of a service provider, as a moderator sees it.
class ModeratedReview {
  const ModeratedReview({
    required this.id,
    required this.rating,
    this.text = '',
    this.status = 'PUBLISHED',
    this.statusLabel,
    this.reviewerName = 'A customer',
    this.reviewerKind,
    this.authorName,
    this.reviewerUserId,
    this.createdAt,
    this.publishedAt,
    this.replyText,
    this.replyRemoved = false,
    this.replyRemovedAt,
    this.replyRemovedReason,
    this.profileName,
    this.profileKind,
    this.profileSlug,
    this.basisKind,
    this.basisReference,
    this.reports = const [],
    this.reportCount = 0,
    this.moderationReason,
    this.moderationAt,
    this.moderationBy,
    this.apiActions,
  });

  /// Reads the API's review, accepting its aliases. Null without an id or a
  /// rating.
  static ModeratedReview? fromJson(Object? json) {
    final j = _obj(json);
    if (j == null) return null;
    final id = _str(j['id']);
    final rating = _int(_first(j, ['rating', 'stars']));
    if (id == null || rating == null) return null;
    final reviewer = _obj(j['reviewer']);
    final kind = _str(reviewer?['kind']);
    final apiName =
        _str(j['reviewer_name']) ??
        _str(reviewer?['public_name']) ??
        _str(reviewer?['name']);
    final name = kind != null || _str(j['reviewer_name']) != null
        ? (apiName ?? 'A customer')
        : publicReviewerName(apiName);
    final can = _obj(j['can']) ?? const <String, dynamic>{};
    const canKeys = {
      'publish': 'PUBLISH',
      'hide': 'HIDE',
      'reject': 'REJECT',
      'remove_reply': 'REMOVE_REPLY',
    };
    List<String>? actions;
    if (canKeys.keys.any((k) => can[k] is bool)) {
      actions = [
        for (final e in canKeys.entries)
          if (can[e.key] == true) e.value,
      ];
    } else if (can['actions'] is List) {
      actions = [
        for (final a in can['actions'] as List)
          if (a is String) a,
      ];
    }
    final reports = [
      for (final r in (j['reports'] is List ? j['reports'] as List : const []))
        ?ReviewReport.fromJson(r),
    ];
    final reply = _obj(j['reply']);
    final removed = j['reply_removed'];
    final removedMap = _obj(removed);
    final profile = _obj(j['profile']);
    final basis = _obj(j['basis']);
    final moderation = _obj(j['moderation']);
    final author = _obj(j['author']);
    return ModeratedReview(
      id: id,
      rating: rating.clamp(1, 5),
      text: _str(j['text']) ?? '',
      status: _str(j['status']) ?? 'PUBLISHED',
      statusLabel: _str(j['status_label']),
      reviewerName: name,
      reviewerKind: kind,
      authorName: _str(reviewer?['author_name']) ?? _str(author?['name']),
      reviewerUserId: _str(reviewer?['user_id']) ?? _str(author?['user_id']),
      createdAt: _str(j['created_at']),
      publishedAt: _str(j['published_at']),
      replyText: reply == null ? null : _str(reply['text']),
      replyRemoved: removedMap != null || removed == true,
      replyRemovedAt: _str(removedMap?['at']),
      replyRemovedReason: _str(removedMap?['reason']),
      profileName: _str(profile?['name']),
      profileKind: _str(profile?['kind']),
      profileSlug: _str(profile?['slug']),
      basisKind: basis != null ? _str(basis['kind']) : _str(j['basis_kind']),
      basisReference: basis == null
          ? null
          : _str(_first(basis, ['reference', 'label'])),
      reports: reports,
      reportCount:
          _int(_first(j, ['open_reports', 'report_count'])) ??
          reports.where((r) => r.open).length,
      moderationReason: _str(moderation?['reason']),
      moderationAt: _str(moderation?['at']),
      moderationBy: _str(_obj(moderation?['by'])?['name']),
      apiActions: actions,
    );
  }

  final String id;

  /// 1 to 5 stars.
  final int rating;
  final String text;
  final String status;
  final String? statusLabel;

  /// As the public sees the reviewer.
  final String reviewerName;

  /// CUSTOMER, ORGANISATION or DIRECT_OWNER.
  final String? reviewerKind;
  final String? authorName;
  final String? reviewerUserId;
  final String? createdAt;
  final String? publishedAt;
  final String? replyText;
  final bool replyRemoved;
  final String? replyRemovedAt;
  final String? replyRemovedReason;
  final String? profileName;
  final String? profileKind;
  final String? profileSlug;
  final String? basisKind;
  final String? basisReference;

  /// Only in the answer for one review.
  final List<ReviewReport> reports;

  /// Open reports.
  final int reportCount;
  final String? moderationReason;
  final String? moderationAt;
  final String? moderationBy;

  /// What the API allows, when it says.
  final List<String>? apiActions;

  String get statusText => statusLabel ?? reviewStatusText(status);

  /// The actions a moderator may take: the API's, else by the rules.
  List<String> get actions {
    final allowed = apiActions;
    if (allowed != null) {
      return [
        for (final a in moderationActions)
          if (allowed.contains(a)) a,
      ];
    }
    return [
      for (final a in moderationActions)
        if (switch (a) {
          'PUBLISH' =>
            status == 'PENDING' ||
                status == 'HIDDEN' ||
                (status == 'PUBLISHED' && reportCount > 0),
          'HIDE' => status == 'PUBLISHED',
          'REJECT' => status == 'PENDING',
          _ => replyText != null,
        })
          a,
    ];
  }

  /// "A customer", "An organisation" or "A landlord".
  String get kindText => switch (reviewerKind) {
    'ORGANISATION' => 'An organisation',
    'DIRECT_OWNER' => 'A landlord',
    _ => 'A customer',
  };

  /// "Maintenance request MR-1", "Enquiry EN-2", or null.
  String? get basisText {
    final kind = basisKind;
    if (kind == null) return null;
    final ref = basisReference == null ? '' : ' $basisReference';
    return switch (kind) {
      'MAINTENANCE' || 'MAINTENANCE_REQUEST' => 'Maintenance request$ref',
      'ENQUIRY' || 'BUSINESS_ENQUIRY' => 'Enquiry$ref',
      _ => null,
    };
  }
}

/// One page of the moderation queue, with the queue counters.
class ReviewPage {
  const ReviewPage({
    this.items = const [],
    this.page = 1,
    this.pageSize = 20,
    this.total = 0,
    this.totalPages = 1,
    this.counts = const {},
  });

  factory ReviewPage.fromJson(Map<String, dynamic> j) {
    final raw = _first(j, ['items', 'reviews']);
    final items = [
      for (final i in (raw is List ? raw : const []))
        ?ModeratedReview.fromJson(i),
    ];
    final pageSize = _int(j['page_size']) ?? 20;
    final total = _int(j['total']) ?? items.length;
    final size = pageSize < 1 ? 1 : pageSize;
    final pages = (total + size - 1) ~/ size;
    final counts = <String, int>{};
    final rawCounts = _obj(_first(j, ['counts', 'queue_counts']));
    for (final e in (rawCounts ?? const <String, dynamic>{}).entries) {
      final n = _int(e.value);
      if (n != null) counts[e.key.toUpperCase()] = n;
    }
    return ReviewPage(
      items: items,
      page: _int(j['page']) ?? 1,
      pageSize: pageSize,
      total: total,
      totalPages: _int(j['total_pages']) ?? (pages < 1 ? 1 : pages),
      counts: counts,
    );
  }

  final List<ModeratedReview> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  /// PENDING and REPORTED.
  final Map<String, int> counts;
}

/// The review moderation API for administrators.
class ReviewModerationAdmin {
  ReviewModerationAdmin(this._api);

  final ApiClient _api;

  static const _base = '/v1/admin/reviews';

  /// A queue: NEW, REPORTED or ALL; [status] chosen on Reported and All.
  Future<ReviewPage> list({
    String queue = 'NEW',
    String? status,
    int page = 1,
  }) async {
    final body = (await _api.get(
      withQuery(_base, {
        'view': queue == 'ALL' ? 'all' : 'queue',
        'status': queue == 'NEW' ? 'PENDING' : status,
        'reported': queue == 'REPORTED' ? 'true' : null,
        'page': page,
        'page_size': 20,
      }),
    )).body;
    return ReviewPage.fromJson(body);
  }

  /// One review with its reports.
  Future<ModeratedReview> get(String id) async =>
      _review((await _api.get('$_base/${Uri.encodeComponent(id)}')).body);

  /// Publishes, hides, rejects or removes the reply.
  Future<ModeratedReview> moderate(
    String id,
    String action,
    String reason,
  ) async {
    final path = switch (action) {
      'PUBLISH' => 'publish',
      'HIDE' => 'hide',
      'REJECT' => 'reject',
      _ => 'remove-reply',
    };
    final text = reason.trim();
    return _review(
      (await _api.postJson(
        '$_base/${Uri.encodeComponent(id)}/$path',
        text.isEmpty && action == 'PUBLISH' ? {} : {'reason': text},
      )).body,
    );
  }

  static ModeratedReview _review(Map<String, dynamic> body) {
    final review = ModeratedReview.fromJson(body['review'] ?? body);
    if (review == null) {
      throw const ApiFailure(
        status: 0,
        code: 'UNEXPECTED_ANSWER',
        message: 'Something went wrong on our side. Please try again.',
      );
    }
    return review;
  }
}
