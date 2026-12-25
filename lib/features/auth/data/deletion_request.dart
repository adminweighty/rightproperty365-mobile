import '../../../core/api/api_client.dart';

/// A tracked request to delete the account (API 0.73.0).
class DeletionRequest {
  const DeletionRequest({
    required this.reference,
    required this.status,
    this.requestedAt,
    this.rejectionReason,
  });

  factory DeletionRequest.fromJson(Map<String, dynamic> json) =>
      DeletionRequest(
        reference: json['reference'] as String? ?? '',
        status: json['status'] as String? ?? 'REQUESTED',
        requestedAt: json['requested_at'] as String?,
        rejectionReason: json['rejection_reason'] as String?,
      );

  /// `DEL-XXXX-XXXX-XXXX-XXXX`: also the key of its public status page.
  final String reference;

  /// REQUESTED, VERIFYING, PROCESSING, COMPLETED, REJECTED or WITHDRAWN.
  final String status;
  final String? requestedAt;
  final String? rejectionReason;

  /// Still being dealt with: it can be withdrawn.
  bool get open =>
      status == 'REQUESTED' || status == 'VERIFYING' || status == 'PROCESSING';

  /// The website's words for each status.
  String get statusLabel => switch (status) {
    'REQUESTED' => 'Requested',
    'VERIFYING' => 'Checking it is you',
    'PROCESSING' => 'Being deleted',
    'COMPLETED' => 'Deleted',
    'REJECTED' => 'Not carried out',
    'WITHDRAWN' => 'Withdrawn',
    _ => status,
  };
}

/// The newest request, and what is kept after a deletion, in plain
/// sentences.
typedef DeletionState = ({DeletionRequest? request, List<String> retained});

/// The public page of a request: what is kept and why.
String deletionStatusPath(String reference) =>
    '/account-deletion/${Uri.encodeComponent(reference)}';

class DeletionRequests {
  DeletionRequests(this._api);

  final ApiClient _api;

  static const _path = '/v1/me/deletion-request';

  Future<DeletionState> read() async {
    final body = (await _api.get(_path)).body;
    final request = body['request'];
    return (
      request: request is Map<String, dynamic>
          ? DeletionRequest.fromJson(request)
          : null,
      retained: [
        for (final line in (body['retained'] as List?) ?? const [])
          if (line is String && line.trim().isNotEmpty) line,
      ],
    );
  }

  /// Asks the team to delete the account, for someone who cannot do it
  /// themself. Throws [ApiFailure]: 409 `DELETION_REQUEST_OPEN`.
  Future<DeletionRequest> ask(String note) async => DeletionRequest.fromJson(
    (await _api.postJson(_path, {
          if (note.trim().isNotEmpty) 'note': note.trim(),
        })).body['request']
        as Map<String, dynamic>,
  );

  Future<void> withdraw() => _api.delete(_path);
}
