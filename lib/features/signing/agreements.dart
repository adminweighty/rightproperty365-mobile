import 'dart:typed_data';
import 'dart:ui' show Size;

import '../../core/api/api_client.dart';
import '../applications/applications_repository.dart' show ChosenFile;

const maxAgreementPdfBytes = 20 * 1024 * 1024;
const maxAgreementRecipients = 20;

/// A kind of field a recipient fills in, with the size it is placed at (PDF
/// points) and the smallest it may be, as on the website (`lib/signing.ts`).
enum FieldType {
  signature('SIGNATURE', 'Signature', 180, 40, signerOnly: true),
  initials('INITIALS', 'Initials', 60, 30, signerOnly: true),
  stamp('STAMP', 'Stamp', 113, 113, min: 57, signerOnly: true),
  dateSigned('DATE_SIGNED', 'Date signed', 110, 20),
  name('NAME', 'Name', 160, 20),
  text('TEXT', 'Text', 160, 22),
  checkbox('CHECKBOX', 'Checkbox', 16, 16);

  const FieldType(
    this.wire,
    this.label,
    this.width,
    this.height, {
    this.min = 6,
    this.signerOnly = false,
  });

  final String wire;
  final String label;
  final double width;
  final double height;
  final double min;

  /// An approver approves without signing.
  final bool signerOnly;

  static FieldType from(String? wire) =>
      values.firstWhere((t) => t.wire == wire, orElse: () => text);
}

const recipientRoleLabels = {
  'SIGNER': 'Signs',
  'APPROVER': 'Approves',
  'CC': 'Gets a copy',
};

const reminderLabels = {
  'NONE': 'No reminders',
  'DAILY': 'Every day',
  'EVERY_3_DAYS': 'Every 3 days',
  'WEEKLY': 'Every week',
};

const agreementStatusLabels = {
  'DRAFT': 'Draft',
  'OUT_FOR_SIGNATURE': 'Out for signature',
  'COMPLETED': 'Completed',
  'DECLINED': 'Declined',
  'CANCELLED': 'Cancelled',
  'EXPIRED': 'Expired',
};

const recipientStatusLabels = {
  'WAITING': 'Waiting for their turn',
  'ACTIVE': 'Asked',
  'SIGNED': 'Signed',
  'APPROVED': 'Approved',
  'DECLINED': 'Declined',
  'CC': 'Gets a copy',
};

/// The lists of an agreement the sender sees.
const agreementViews = [
  (wire: 'WAITING_FOR_YOU', label: 'Waiting for you'),
  (wire: 'WAITING_FOR_OTHERS', label: 'Waiting for others'),
  (wire: 'COMPLETED', label: 'Completed'),
  (wire: 'DRAFTS', label: 'Drafts'),
];

class AgreementRecipient {
  const AgreementRecipient({
    this.id,
    required this.name,
    required this.email,
    this.role = 'SIGNER',
    this.order = 1,
    this.status = 'WAITING',
    this.declineReason,
  });

  factory AgreementRecipient.fromJson(Map<String, dynamic> json) =>
      AgreementRecipient(
        id: json['id'] as String?,
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        role: json['role'] as String? ?? 'SIGNER',
        order: (json['order'] as num?)?.toInt() ?? 1,
        status: json['status'] as String? ?? 'WAITING',
        declineReason: json['decline_reason'] as String?,
      );

  /// Null for one not saved yet.
  final String? id;
  final String name;
  final String email;
  final String role;
  final int order;
  final String status;
  final String? declineReason;

  bool get fillsIn => role != 'CC';
  String get roleLabel => recipientRoleLabels[role] ?? role;
  String get statusLabel => recipientStatusLabels[status] ?? status;

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'name': name.trim(),
    'email': email.trim(),
    'role': role,
    'order': order,
  };
}

class AgreementField {
  const AgreementField({
    required this.recipientId,
    required this.type,
    required this.page,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.required = true,
    this.label,
  });

  factory AgreementField.fromJson(Map<String, dynamic> json) {
    double n(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return AgreementField(
      recipientId: json['recipient_id'] as String? ?? '',
      type: FieldType.from(json['type'] as String?),
      page: (json['page'] as num?)?.toInt() ?? 1,
      x: n('x'),
      y: n('y'),
      w: n('w'),
      h: n('h'),
      required: json['required'] != false,
      label: json['label'] as String?,
    );
  }

  final String recipientId;
  final FieldType type;

  /// From 1.
  final int page;

  /// PDF points from the top-left of the page.
  final double x;
  final double y;
  final double w;
  final double h;
  final bool required;
  final String? label;

  /// Moved or resized, kept on [page] and no smaller than the type allows.
  AgreementField placed(
    Size page, {
    double? x,
    double? y,
    double? w,
    double? h,
  }) {
    final width = (w ?? this.w).clamp(type.min, page.width).toDouble();
    final height = (h ?? this.h).clamp(type.min, page.height).toDouble();
    double two(double v) => (v * 100).roundToDouble() / 100;
    return AgreementField(
      recipientId: recipientId,
      type: type,
      page: this.page,
      x: two((x ?? this.x).clamp(0, page.width - width).toDouble()),
      y: two((y ?? this.y).clamp(0, page.height - height).toDouble()),
      w: two(width),
      h: two(height),
      required: required,
      label: label,
    );
  }

  Map<String, dynamic> toJson() => {
    'recipient_id': recipientId,
    'type': type.wire,
    'page': page,
    'x': x,
    'y': y,
    'w': w,
    'h': h,
    if (!required) 'required': false,
    'label': ?label,
  };
}

/// A document sent, or being prepared, for signature.
class Agreement {
  const Agreement({
    required this.id,
    required this.reference,
    required this.name,
    required this.status,
    this.message = '',
    this.source = 'UPLOAD',
    this.organisationName,
    this.expiresAt,
    this.reminderFrequency = 'NONE',
    this.fileName,
    this.pages = const [],
    this.scanStatus,
    this.recipients = const [],
    this.fields = const [],
    this.waitingForYou = false,
    this.canEdit = false,
    this.canSend = false,
    this.canCancel = false,
    this.sentAt,
    this.completedAt,
    this.cancelReason,
  });

  factory Agreement.fromJson(Map<String, dynamic> json) {
    final document = json['document'];
    final organisation = json['organisation'];
    return Agreement(
      id: json['id'] as String,
      reference: json['reference'] as String? ?? '',
      name: json['name'] as String? ?? '',
      message: json['message'] as String? ?? '',
      status: json['status'] as String? ?? 'DRAFT',
      source: json['source'] as String? ?? 'UPLOAD',
      organisationName: organisation is Map
          ? organisation['name'] as String?
          : null,
      expiresAt: DateTime.tryParse(json['expires_at'] as String? ?? ''),
      reminderFrequency: json['reminder_frequency'] as String? ?? 'NONE',
      fileName: document is Map ? document['file_name'] as String? : null,
      pages: [
        for (final p in document is Map ? document['pages'] as List? ?? [] : [])
          if (p is Map)
            Size(
              (p['width'] as num?)?.toDouble() ?? 595,
              (p['height'] as num?)?.toDouble() ?? 842,
            ),
      ],
      scanStatus: document is Map ? document['scan_status'] as String? : null,
      recipients: [
        for (final r in (json['recipients'] as List?) ?? const [])
          if (r is Map<String, dynamic>) AgreementRecipient.fromJson(r),
      ]..sort((a, b) => a.order.compareTo(b.order)),
      fields: [
        for (final f in (json['fields'] as List?) ?? const [])
          if (f is Map<String, dynamic>) AgreementField.fromJson(f),
      ],
      waitingForYou: json['waiting_for_you'] == true,
      canEdit: json['can_edit'] == true,
      canSend: json['can_send'] == true,
      canCancel: json['can_cancel'] == true,
      sentAt: json['sent_at'] as String?,
      completedAt: json['completed_at'] as String?,
      cancelReason: json['cancel_reason'] as String?,
    );
  }

  final String id;
  final String reference;
  final String name;
  final String message;
  final String status;

  /// `UPLOAD`, or `LEASE` for one made from a lease draft.
  final String source;
  final String? organisationName;
  final DateTime? expiresAt;
  final String reminderFrequency;

  /// Null until a PDF is uploaded.
  final String? fileName;

  /// The size of each page in PDF points.
  final List<Size> pages;
  final String? scanStatus;
  final List<AgreementRecipient> recipients;
  final List<AgreementField> fields;
  final bool waitingForYou;
  final bool canEdit;
  final bool canSend;
  final bool canCancel;
  final String? sentAt;
  final String? completedAt;
  final String? cancelReason;

  bool get hasDocument => fileName != null;
  String get statusLabel => agreementStatusLabels[status] ?? status;

  /// What still stops a draft from being sent, in plain words.
  List<String> get missing => [
    if (!hasDocument) 'Upload the PDF to sign.',
    if (!recipients.any((r) => r.role == 'SIGNER'))
      'Add at least one person who signs.',
    for (final r in recipients)
      if (r.role == 'SIGNER' &&
          r.id != null &&
          !fields.any(
            (f) => f.recipientId == r.id && f.type == FieldType.signature,
          ))
        'Place a signature field for ${r.name}.',
  ];
}

typedef AgreementEvent = ({String action, String actor, String at});

const _eventLabels = {
  'CREATED': 'Created',
  'DOCUMENT_UPLOADED': 'Document uploaded',
  'FIELDS_SAVED': 'Fields placed',
  'SENT': 'Sent',
  'VIEWED': 'Opened',
  'CODE_SENT': 'Code sent',
  'SIGNED': 'Signed',
  'APPROVED': 'Approved',
  'DECLINED': 'Declined',
  'REMINDED': 'Reminder sent',
  'RECIPIENT_REPLACED': 'Recipient replaced',
  'CANCELLED': 'Cancelled',
  'COMPLETED': 'Completed',
  'EXPIRED': 'Expired',
};

String agreementEventLabel(String action) =>
    _eventLabels[action] ??
    (action.isEmpty
        ? action
        : '${action[0]}${action.substring(1).toLowerCase()}'.replaceAll(
            '_',
            ' ',
          ));

/// Sending documents for signature (`/v1/me/agreements`): the document, who
/// signs, where they sign, and what happened since.
class AgreementsRepository {
  AgreementsRepository(this._api);

  final ApiClient _api;

  String _one(String id) => '/v1/me/agreements/${Uri.encodeComponent(id)}';

  Agreement _agreement(ApiResponse r) =>
      Agreement.fromJson(r.body['agreement'] as Map<String, dynamic>);

  /// Null when the person may not send agreements (403).
  Future<({List<Agreement> items, int total})?> list(String view) async {
    try {
      final body = (await _api.get(
        '/v1/me/agreements?view=${Uri.encodeQueryComponent(view)}'
        '&page=1&page_size=50',
      )).body;
      return (
        items: [
          for (final a in (body['items'] as List?) ?? const [])
            if (a is Map<String, dynamic>) Agreement.fromJson(a),
        ],
        total: (body['total'] as num?)?.toInt() ?? 0,
      );
    } on ApiFailure catch (failure) {
      if (failure.status == 403) return null;
      rethrow;
    }
  }

  Future<Agreement> create({required String name, String? organisationId}) =>
      _guarded(
        () => _api.postJson('/v1/me/agreements', {
          'name': name.trim(),
          'organisation_id': ?organisationId,
        }),
      );

  Future<Agreement> get(String id) => _guarded(() => _api.get(_one(id)));

  /// Any of the name, message, expiry, reminders and recipients.
  Future<Agreement> update(
    String id, {
    String? name,
    String? message,
    DateTime? expiresAt,
    String? reminderFrequency,
    List<AgreementRecipient>? recipients,
  }) => _guarded(
    () => _api.patchJson(_one(id), {
      'name': ?name?.trim(),
      'message': ?message?.trim(),
      'expires_at': ?expiresAt?.toUtc().toIso8601String(),
      'reminder_frequency': ?reminderFrequency,
      if (recipients != null)
        'recipients': [for (final r in recipients) r.toJson()],
    }),
  );

  Future<void> delete(String id) async {
    try {
      await _api.delete(_one(id));
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  /// The PDF to sign. Replacing it removes the fields placed on the old one.
  Future<Agreement> uploadDocument(String id, ChosenFile file) {
    if (!file.name.toLowerCase().endsWith('.pdf')) {
      throw const ApiFailure(
        status: 400,
        code: 'UNSUPPORTED_FILE_TYPE',
        message: 'Choose a PDF file.',
      );
    }
    if (file.bytes.length > maxAgreementPdfBytes) {
      throw const ApiFailure(
        status: 400,
        code: 'FILE_TOO_LARGE',
        message: 'That PDF is larger than 20 MB. Choose a smaller one.',
      );
    }
    return _guarded(
      () => _api.putFile(
        '${_one(id)}/document',
        field: 'file',
        bytes: file.bytes,
        fileName: file.name,
        contentType: 'application/pdf',
      ),
    );
  }

  /// Every field, replacing what was there.
  Future<Agreement> putFields(String id, List<AgreementField> fields) =>
      _guarded(
        () => _api.putJson('${_one(id)}/fields', {
          'fields': [for (final f in fields) f.toJson()],
        }),
      );

  Future<Uint8List> pdf(String id) => _api.getBytes('${_one(id)}/pdf');

  Future<Agreement> send(String id) =>
      _guarded(() => _api.postJson('${_one(id)}/send', const {}));

  Future<Agreement> cancel(String id, {String reason = ''}) => _guarded(
    () => _api.postJson('${_one(id)}/cancel', {
      if (reason.trim().isNotEmpty) 'reason': reason.trim(),
    }),
  );

  Future<Agreement> remind(String id, String recipientId) => _guarded(
    () => _api.postJson(
      '${_one(id)}/recipients/${Uri.encodeComponent(recipientId)}/remind',
      const {},
    ),
  );

  /// Sends the request to another address; the old link stops working.
  Future<Agreement> replace(
    String id,
    String recipientId, {
    required String email,
    String name = '',
  }) => _guarded(
    () => _api.postJson(
      '${_one(id)}/recipients/${Uri.encodeComponent(recipientId)}/replace',
      {'email': email.trim(), if (name.trim().isNotEmpty) 'name': name.trim()},
    ),
  );

  Future<List<AgreementEvent>> events(String id) async => [
    for (final e
        in ((await _api.get('${_one(id)}/events')).body['items'] as List?) ??
            const [])
      if (e is Map)
        (
          action: e['action'] as String? ?? '',
          actor: e['actor_name'] as String? ?? '',
          at: e['at'] as String? ?? '',
        ),
  ];

  Future<Agreement> _guarded(Future<ApiResponse> Function() call) async {
    try {
      return _agreement(await call());
    } on ApiFailure catch (failure) {
      throw _explained(failure);
    }
  }

  static ApiFailure _explained(ApiFailure f) => switch (f.code) {
    'AGREEMENT_NOT_FOUND' => f.withMessage(
      'This agreement is not one of yours. It may have been deleted.',
    ),
    'AGREEMENT_STATE_CONFLICT' => f.withMessage(
      'This agreement has changed since you opened it, so that cannot be '
      'done now. Refresh to see where it stands.',
    ),
    'AGREEMENT_DOCUMENT_REQUIRED' => f.withMessage(
      'Upload the PDF to sign first.',
    ),
    'AGREEMENT_FIELDS_INCOMPLETE' => f.withMessage(
      f.fields.isEmpty
          ? 'Some fields are missing. Every person who signs needs a '
                'signature field.'
          : f.fields.values.join(' '),
    ),
    'UNSUPPORTED_FILE_TYPE' => f.withMessage(
      'That file is not a PDF we can use. Choose a PDF that is not '
      'password-protected.',
    ),
    'FILE_TOO_LARGE' => f.withMessage(
      'That PDF is larger than 20 MB or has more than 50 pages.',
    ),
    'FILE_INFECTED' => f.withMessage(
      'That file did not pass our virus check, so it was not kept.',
    ),
    'SCANNER_UNAVAILABLE' => f.withMessage(
      'We cannot check files just now, so nothing was kept. Please try '
      'again in a few minutes.',
    ),
    'RECIPIENT_NOT_FOUND' => f.withMessage(
      'That person is no longer on this agreement. Refresh and try again.',
    ),
    _ =>
      f.status == 403
          ? f.withMessage(
              'Sending documents for signature is for agents, agencies and '
              'approved owners.',
            )
          : f,
  };
}
