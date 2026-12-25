import '../../../core/api/api_client.dart';
import '../../../core/branch.dart';

/// Where a published listing is in its publication period (API 0.45.0,
/// `expiry` on the managed listing and on list rows).
enum ExpiryState {
  active('ACTIVE'),
  expiringSoon('EXPIRING_SOON'),
  expired('EXPIRED');

  const ExpiryState(this.wire);
  final String wire;

  static ExpiryState from(Object? wire) => values.firstWhere(
    (s) => s.wire == wire,
    orElse: () => ExpiryState.active,
  );
}

/// A listing's publication period. Null on a listing never published.
class ListingExpiry {
  const ListingExpiry({
    required this.expiresAt,
    required this.daysLeft,
    required this.state,
    required this.relistNo,
  });

  static ListingExpiry? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final at = DateTime.tryParse(json['expires_at'] as String? ?? '');
    if (at == null) return null;
    return ListingExpiry(
      expiresAt: at,
      daysLeft: (json['days_left'] as num?)?.toInt() ?? 0,
      state: ExpiryState.from(json['state']),
      relistNo: (json['relist_no'] as num?)?.toInt() ?? 1,
    );
  }

  final DateTime expiresAt;

  /// Whole days left, rounded up; 0 once expired.
  final int daysLeft;
  final ExpiryState state;

  /// The publication cycle: 1 for the first publication.
  final int relistNo;
}

/// "Published" from "PUBLISHED", as the API labels statuses.
String listingStatusLabel(String status) {
  if (status.isEmpty) return '';
  final words = status.toLowerCase().replaceAll('_', ' ');
  return words[0].toUpperCase() + words.substring(1);
}

/// What the advertiser may do to a listing's publication from the app (API
/// 0.48.0 for all but relist). Offered only when `actions` lists it.
enum ListingAction {
  resume(
    'resume',
    'resume',
    'Resume',
    'Resume listing',
    'It shows in search again until its period ends.',
    'Listing resumed.',
  ),
  pause(
    'pause',
    'pause',
    'Pause',
    'Pause listing',
    'It is hidden from search and keeps its place in your package; the 90 '
        'days keep running.',
    'Listing paused.',
  ),
  markSold(
    'mark_sold',
    'mark-sold',
    'Mark as sold',
    'Mark as sold',
    'It is hidden from search and frees a place in your package. The public '
        'page says Sold for 30 days. You can relist it later.',
    'Marked as sold.',
  ),
  markLet(
    'mark_let',
    'mark-let',
    'Mark as let',
    'Mark as let',
    'It is hidden from search and frees a place in your package. The public '
        'page says Let for 30 days. You can relist it later.',
    'Marked as let.',
  ),
  close(
    'close',
    'close',
    'Close listing',
    'Close listing',
    'It is withdrawn from search and frees a place in your package. You can '
        'relist it later.',
    'Listing closed.',
  );

  const ListingAction(
    this.wire,
    this.path,
    this.label,
    this.confirmTitle,
    this.confirmBody,
    this.done,
  );

  /// As in `actions`.
  final String wire;

  /// The route under `/v1/me/listings/{id}/`.
  final String path;
  final String label;
  final String confirmTitle;
  final String confirmBody;
  final String done;
}

const quotaHiddenLabel = 'Hidden from the public';
const quotaHiddenText =
    'Your account has more active listings than its package allows, so '
    'this one is not shown. Nothing was deleted: it comes back as soon as '
    'there is room. Archive a listing you no longer need, or move to a '
    'larger package.';

/// One of the caller's listings in their list (`GET /v1/me/listings`).
class MyListing {
  const MyListing({
    required this.id,
    required this.slug,
    required this.reference,
    required this.title,
    required this.status,
    this.city,
    this.expiry,
    this.canEdit = true,
    this.branch,
    this.quotaHidden = false,
  });

  factory MyListing.fromJson(Map<String, dynamic> json) => MyListing(
    id: json['id'] as String,
    slug: json['slug'] as String? ?? '',
    reference: json['reference'] as String? ?? '',
    title: json['title'] as String? ?? 'Untitled listing',
    status: json['status'] as String? ?? '',
    city: switch (json['city']) {
      final String s => s,
      {'name': final String s} => s,
      _ => null,
    },
    expiry: ListingExpiry.fromJson(json['expiry']),
    canEdit: json['can_edit'] != false,
    branch: branchName(json['branch']),
    quotaHidden: json['quota_hidden'] == true,
  );

  /// Not shown to the public because the account has more active listings
  /// than its package allows (API 0.74.0). Its status does not change.
  final bool quotaHidden;

  final String id;
  final String slug;
  final String reference;
  final String title;
  final String status;
  final String? city;

  /// The organisation branch it is tied to (API 0.57.0).
  final String? branch;
  final ListingExpiry? expiry;
  final bool canEdit;

  String get statusLabel => listingStatusLabel(status);
}

/// One listing as its advertiser manages it (`GET /v1/me/listings/{id}`):
/// its state and what can be done with it. The content is edited on the
/// listing editor.
class ManagedListing {
  const ManagedListing({
    required this.id,
    required this.slug,
    required this.reference,
    required this.title,
    required this.status,
    required this.statusLabel,
    required this.public,
    required this.actions,
    this.expiry,
    this.publishedAt,
    this.branch,
    this.quotaHidden = false,
  });

  factory ManagedListing.fromJson(Map<String, dynamic> json) {
    final content = json['content'] as Map<String, dynamic>? ?? const {};
    final status = json['status'] as String? ?? '';
    return ManagedListing(
      id: json['id'] as String,
      slug: json['slug'] as String? ?? '',
      reference: json['reference'] as String? ?? '',
      title: content['title'] as String? ?? 'Untitled listing',
      status: status,
      statusLabel:
          json['status_label'] as String? ?? listingStatusLabel(status),
      public: json['public'] == true,
      actions: {
        for (final a in (json['actions'] as List?) ?? const []) a as String,
      },
      expiry: ListingExpiry.fromJson(json['expiry']),
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
      branch: branchName(json['branch']),
      quotaHidden: json['quota_hidden'] == true,
    );
  }

  final String id;
  final String slug;
  final String reference;
  final String title;
  final String status;
  final String statusLabel;

  /// The public sees the listing now.
  final bool public;

  /// Hidden while the account is over its package's limit (API 0.74.0).
  final bool quotaHidden;

  /// What the caller may do now, for example `relist` or `pause`.
  final Set<String> actions;

  /// The lifecycle actions allowed now, in the order they are offered.
  List<ListingAction> get lifecycleActions => [
    for (final a in ListingAction.values)
      if (actions.contains(a.wire)) a,
  ];
  final ListingExpiry? expiry;
  final DateTime? publishedAt;

  /// The organisation branch it is tied to (API 0.57.0).
  final String? branch;

  bool get canRelist => actions.contains('relist');

  /// A relist waiting for review: published before (the last cycle shows as
  /// expired) and now in review.
  bool get relistInReview =>
      status == 'PENDING_REVIEW' && expiry?.state == ExpiryState.expired;
}

/// The caller's listings (`/v1/me/listings`).
class MyListingsRepository {
  MyListingsRepository(this._api);

  final ApiClient _api;

  String _path(String id) => '/v1/me/listings/${Uri.encodeComponent(id)}';

  /// Null when the caller manages no listings (403). [expiry] filters to
  /// expiring or expired listings, [status] to one status (for example
  /// PAUSED or SOLD).
  Future<({List<MyListing> items, int total})?> list({
    ExpiryState? expiry,
    String? status,
  }) async {
    try {
      final query = {
        'page_size': '50',
        'expiry': ?expiry?.wire,
        'status': ?status,
      };
      final body = (await _api.get(
        Uri(path: '/v1/me/listings', queryParameters: query).toString(),
      )).body;
      return (
        items: [
          for (final item in (body['items'] as List?) ?? const [])
            MyListing.fromJson(item as Map<String, dynamic>),
        ],
        total: (body['total'] as num?)?.toInt() ?? 0,
      );
    } on ApiFailure catch (failure) {
      if (failure.status == 403) return null;
      rethrow;
    }
  }

  Future<ManagedListing> get(String id) async {
    try {
      return ManagedListing.fromJson(
        (await _api.get(_path(id))).body['listing'] as Map<String, dynamic>,
      );
    } on ApiFailure catch (failure) {
      throw failure.status == 404
          ? failure.withMessage(
              'This listing is not in your listings. It may have been deleted '
              'or moved to another account.',
            )
          : failure;
    }
  }

  /// The managed listing, whether sent under `listing` or bare.
  static ManagedListing _managed(ApiResponse response) =>
      ManagedListing.fromJson(switch (response.body['listing']) {
        final Map<String, dynamic> l => l,
        _ => response.body,
      });

  /// Relists a listing that is not live. The answer carries the status it
  /// now has: `PENDING_REVIEW`, or `PUBLISHED` at once where the server
  /// approves automatically (API 0.65.0). Never assume which.
  Future<ManagedListing> relist(String id) async =>
      _managed(await _api.postJson('${_path(id)}/relist', const {}));

  /// Pauses, resumes, marks sold or let, or closes the listing.
  Future<ManagedListing> apply(String id, ListingAction action) async {
    try {
      return _managed(
        await _api.postJson('${_path(id)}/${action.path}', const {}),
      );
    } on ApiFailure catch (failure) {
      throw failure.code == 'LISTING_STATE_CONFLICT'
          ? failure.withMessage(
              'This listing has changed since you opened it. Refresh and try '
              'again.',
            )
          : failure;
    }
  }
}
