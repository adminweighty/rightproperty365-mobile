import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';

String _text(Object? v) => v is String ? v : '';
String? _maybe(Object? v) => v is String && v.isNotEmpty ? v : null;
int _int(Object? v) => v is num ? v.toInt() : 0;
Map<String, dynamic> _map(Object? v) =>
    v is Map<String, dynamic> ? v : const {};
List<Map<String, dynamic>> _maps(Object? v) => [
  for (final x in (v is List ? v : const []))
    if (x is Map<String, dynamic>) x,
];

/// "PROPERTY_VIEWING" as "Property Viewing".
String titleCaseCode(String code) => code
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

/// A customer request about a listing that had nobody to receive it.
class RoutingException {
  const RoutingException({
    required this.requestId,
    required this.reference,
    required this.listingId,
    this.listing,
    required this.requestType,
    required this.message,
    required this.preferredContactMethod,
    required this.contactName,
    required this.contactEmail,
    this.contactPhone,
    this.stay,
    required this.createdAt,
    required this.state,
    this.statusLabel,
    this.resolvedAt,
    this.resolutionNote,
  });

  factory RoutingException.fromJson(Map<String, dynamic> json) {
    final listing = json['listing'];
    final contact = _map(json['contact']);
    final stay = json['stay'];
    return RoutingException(
      requestId: _text(json['request_id']),
      reference: _text(json['reference']),
      listingId: _text(json['listing_id']),
      listing: listing is Map<String, dynamic>
          ? (
              slug: _text(listing['slug']),
              title: _text(listing['title']),
              reference: _text(listing['reference']),
            )
          : null,
      requestType: _text(json['request_type']),
      message: _text(json['message']),
      preferredContactMethod: _text(json['preferred_contact_method']),
      contactName: _text(contact['name']),
      contactEmail: _text(contact['email']),
      contactPhone: _maybe(contact['phone']),
      stay: stay is Map<String, dynamic>
          ? (
              checkIn: _text(stay['check_in']),
              checkOut: _text(stay['check_out']),
              nights: _int(stay['nights']),
              guests: _int(stay['guests']),
            )
          : null,
      createdAt: _text(json['created_at']),
      state: _maybe(json['state']) ?? 'OPEN',
      statusLabel: _maybe(json['status_label']),
      resolvedAt: _maybe(json['resolved_at']),
      resolutionNote: _maybe(json['resolution_note']),
    );
  }

  final String requestId, reference, listingId;

  /// Null when the listing has no public page.
  final ({String slug, String title, String reference})? listing;
  final String requestType, message, preferredContactMethod;
  final String contactName, contactEmail;
  final String? contactPhone;
  final ({String checkIn, String checkOut, int nights, int guests})? stay;
  final String createdAt;

  /// OPEN or RESOLVED.
  final String state;

  /// "Unable to route" or "Dealt with" (API 0.78.0); null from an older
  /// server.
  final String? statusLabel;
  final String? resolvedAt, resolutionNote;

  bool get open => state == 'OPEN';

  /// "17–20 Nov 2026 · 3 nights · 2 guests".
  String? get stayText {
    final s = stay;
    if (s == null) return null;
    final a = parseDay(s.checkIn), b = parseDay(s.checkOut);
    final days =
        a != null && b != null && a.year == b.year && a.month == b.month
        ? '${a.day}–${formatDay(s.checkOut)}'
        : '${formatDay(s.checkIn)} – ${formatDay(s.checkOut)}';
    return '$days · ${plural(s.nights, 'night')} · ${plural(s.guests, 'guest')}';
  }
}

/// A member of an organisation who can receive a request.
typedef CandidateMember = ({String userId, String name, String role});

/// An organisation that can receive a request.
typedef RoutingCandidate = ({
  String organisationId,
  String name,
  String kind,
  List<CandidateMember> members,
});

/// The states the list can show.
const routingStates = [
  (value: 'OPEN', label: 'Still open'),
  (value: 'RESOLVED', label: 'Dealt with'),
  (value: 'ALL', label: 'All'),
];

/// The routing exception requests of the API.
class RoutingExceptionsAdmin {
  const RoutingExceptionsAdmin(this.api);
  final ApiClient api;

  /// `GET /v1/admin/routing-exceptions`, 20 a page.
  Future<Paged<RoutingException>> list({
    required String state,
    int page = 1,
  }) async {
    final r = await api.get(
      withQuery('/v1/admin/routing-exceptions', {
        'state': state,
        'page': page,
        'page_size': 20,
      }),
    );
    return Paged.fromJson(r.body, RoutingException.fromJson);
  }

  /// The organisations that could receive the request.
  Future<List<RoutingCandidate>> candidates(String requestId) async {
    final r = await api.get(
      '/v1/admin/routing-exceptions/$requestId/candidates',
    );
    return [
      for (final o in _maps(r.body['organisations']))
        (
          organisationId: _text(o['organisation_id']),
          name: _text(o['name']),
          kind: _text(o['kind']),
          members: [
            for (final m in _maps(o['members']))
              (
                userId: _text(m['user_id']),
                name: _text(m['name']),
                role: _text(m['role']),
              ),
          ],
        ),
    ];
  }

  /// Sends the request to an organisation, or one of its people.
  Future<RoutingException> assign(
    String requestId, {
    required String organisationId,
    String? userId,
    required String note,
  }) async {
    final r = await api.postJson(
      '/v1/admin/routing-exceptions/$requestId/assign',
      {'organisation_id': organisationId, 'user_id': userId, 'note': note},
    );
    return RoutingException.fromJson(_map(r.body['request']));
  }

  /// Records that it was dealt with.
  Future<RoutingException> resolve(String requestId, String note) async {
    final r = await api.postJson(
      '/v1/admin/routing-exceptions/$requestId/resolve',
      {if (note.isNotEmpty) 'note': note},
    );
    return RoutingException.fromJson(_map(r.body['request']));
  }
}
