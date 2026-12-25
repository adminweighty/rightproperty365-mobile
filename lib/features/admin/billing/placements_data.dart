import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// The listing a placement is for.
class PlacementListing {
  const PlacementListing({
    required this.id,
    required this.title,
    required this.reference,
    this.slug = '',
    this.marketCode = '',
  });

  factory PlacementListing.fromJson(Map<String, dynamic>? json) {
    final j = json ?? const {};
    return PlacementListing(
      id: j['id'] as String? ?? '',
      slug: j['slug'] as String? ?? '',
      title: j['title'] as String? ?? '',
      reference: j['reference'] as String? ?? '',
      marketCode: j['market_code'] as String? ?? '',
    );
  }

  final String id;
  final String slug;
  final String title;
  final String reference;
  final String marketCode;
}

/// A paid placement: a listing shown as "Featured" or "Sponsored" for a
/// period.
class Placement {
  const Placement({
    required this.id,
    required this.listing,
    required this.kind,
    required this.label,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.subscriptionId,
    this.note,
    this.grantedBy = '',
    this.grantedAt = '',
    this.endedAt,
    this.endReason,
  });

  factory Placement.fromJson(Map<String, dynamic> j) {
    final kind = j['kind'] as String? ?? '';
    return Placement(
      id: j['id'] as String? ?? '',
      listing: PlacementListing.fromJson(j['listing'] as Map<String, dynamic>?),
      kind: kind,
      label: j['label'] as String? ?? placementKindLabel(kind),
      startsAt: j['starts_at'] as String? ?? '',
      endsAt: j['ends_at'] as String? ?? '',
      status: j['status'] as String? ?? '',
      subscriptionId: j['subscription_id'] as String?,
      note: j['note'] as String?,
      grantedBy: j['granted_by'] as String? ?? '',
      grantedAt: j['granted_at'] as String? ?? '',
      endedAt: j['ended_at'] as String?,
      endReason: j['end_reason'] as String?,
    );
  }

  final String id;
  final PlacementListing listing;

  /// FEATURED or SPONSORED.
  final String kind;

  /// The word shown, such as "Featured".
  final String label;
  final String startsAt;
  final String endsAt;

  /// ACTIVE, SCHEDULED or ENDED.
  final String status;
  final String? subscriptionId;
  final String? note;
  final String grantedBy;
  final String grantedAt;
  final String? endedAt;
  final String? endReason;

  /// When it stops: the end, or the moment it was ended if earlier.
  String get stopsAt {
    final ended = DateTime.tryParse(endedAt ?? '');
    final ends = DateTime.tryParse(endsAt);
    if (ended != null && (ends == null || ended.isBefore(ends))) {
      return endedAt!;
    }
    return endsAt;
  }
}

/// The kinds of placement, in the order offered.
const placementKinds = [
  (value: 'FEATURED', label: 'Featured'),
  (value: 'SPONSORED', label: 'Sponsored'),
];

/// "Featured" for FEATURED.
String placementKindLabel(String kind) {
  for (final k in placementKinds) {
    if (k.value == kind) return k.label;
  }
  return sentenceFromCode(kind);
}

/// The status chips, in order.
const placementStatuses = [
  (value: 'ACTIVE', label: 'Active'),
  (value: 'SCHEDULED', label: 'Scheduled'),
  (value: 'ENDED', label: 'Ended'),
];

/// A status's words and tone.
(String, Tone) placementStatus(String status) => switch (status) {
  'ACTIVE' => ('Active', Tone.success),
  'SCHEDULED' => ('Scheduled', Tone.info),
  'ENDED' => ('Ended', Tone.neutral),
  _ => (sentenceFromCode(status), Tone.neutral),
};

/// The words for a failure: fixed wording for known codes, else the API's
/// message.
String placementErrorText(Object error) {
  if (error is! ApiFailure) return 'Something went wrong. Please try again.';
  return switch (error.code) {
    'PLACEMENT_OVERLAP' =>
      'This listing already has a placement in that period. End it first, or '
          'choose other dates.',
    'PLACEMENT_LIMIT' =>
      "The subscription's featured listings are all in use in that period.",
    'LISTING_NOT_PUBLISHED' =>
      'Only a published listing can be given a placement.',
    'PLACEMENT_ENDED' => 'This placement has already ended.',
    'PLACEMENT_NOT_FOUND' ||
    'LISTING_NOT_FOUND' => 'Not found, or not in your markets.',
    _ => error.message,
  };
}

/// A moment as RFC 3339 in UTC without milliseconds:
/// `2027-01-15T08:30:00Z`.
String rfc3339Utc(DateTime at) {
  final u = at.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${isoDay(u)}T${two(u.hour)}:${two(u.minute)}:${two(u.second)}Z';
}

/// The paid placements API for administrators.
class PlacementsAdmin {
  const PlacementsAdmin(this.api);
  final ApiClient api;

  /// One page; [status] null means every status.
  Future<Paged<Placement>> list({int page = 1, String? status}) async {
    final r = await api.get(
      withQuery('/v1/admin/placements', {'page': page, 'status': status}),
    );
    return Paged.fromJson(r.body, Placement.fromJson);
  }

  /// The public listing with [reference], or null.
  Future<PlacementListing?> findListing(String reference) async {
    final r = await api.get(
      withQuery('/v1/listings', {
        'reference': reference.trim(),
        'page_size': 1,
      }),
    );
    final items = r.body['items'] as List? ?? const [];
    if (items.isEmpty || items.first is! Map<String, dynamic>) return null;
    return PlacementListing.fromJson(items.first as Map<String, dynamic>);
  }

  /// Gives a listing a placement. [endsAt] is sent even when empty.
  Future<Placement> grant({
    required String listingId,
    required String kind,
    String? startsAt,
    required String endsAt,
    String? subscriptionId,
    String? note,
  }) async {
    final r = await api.postJson('/v1/admin/placements', {
      'listing_id': listingId,
      'kind': kind,
      if (startsAt != null && startsAt.isNotEmpty) 'starts_at': startsAt,
      'ends_at': endsAt,
      if (subscriptionId != null && subscriptionId.isNotEmpty)
        'subscription_id': subscriptionId,
      if (note != null && note.isNotEmpty) 'note': note,
    });
    return Placement.fromJson(
      r.body['placement'] as Map<String, dynamic>? ?? const {},
    );
  }

  /// Ends an active placement now, or cancels a scheduled one.
  Future<Placement> end(String id, String reason) async {
    final r = await api.postJson('/v1/admin/placements/$id/end', {
      'reason': reason,
    });
    return Placement.fromJson(
      r.body['placement'] as Map<String, dynamic>? ?? const {},
    );
  }
}
