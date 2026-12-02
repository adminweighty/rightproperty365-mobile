import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';

// Read-only oversight of leases and agreements (Super Administrators and
// Support). Documents are opened only by the people who sent or received
// them, so there is no detail page.

/// A lease as the oversight list shows it.
class OversightLease {
  const OversightLease({
    required this.id,
    required this.reference,
    required this.status,
    required this.address,
    this.templateName = '',
    this.templateVersion = 1,
    this.marketCode = '',
    this.createdBy = '',
    this.organisation,
    this.rentAmount = '0',
    this.rentCurrency = '',
    this.landlords = const [],
    this.tenants = const [],
    this.updatedAt = '',
  });

  factory OversightLease.fromJson(Map<String, dynamic> j) {
    final template = (j['template'] as Map<String, dynamic>?) ?? const {};
    List<String> names(String key) => [
      for (final p in (j[key] as List?) ?? const [])
        if (p is Map<String, dynamic>) p['name'] as String? ?? '',
    ];
    return OversightLease(
      id: '${j['id'] ?? ''}',
      reference: j['reference'] as String? ?? '',
      status: j['status'] as String? ?? '',
      address: j['property_address'] as String? ?? '',
      templateName: template['name'] as String? ?? '',
      templateVersion: (template['version'] as num?)?.toInt() ?? 1,
      marketCode: template['market_code'] as String? ?? '',
      createdBy:
          (j['created_by'] as Map<String, dynamic>?)?['name'] as String? ?? '',
      organisation:
          (j['organisation'] as Map<String, dynamic>?)?['name'] as String?,
      rentAmount: '${j['rent_amount'] ?? '0'}',
      rentCurrency: j['rent_currency'] as String? ?? '',
      landlords: names('landlords'),
      tenants: names('tenants'),
      updatedAt: j['updated_at'] as String? ?? '',
    );
  }

  final String id, reference, status, address, templateName, marketCode;
  final int templateVersion;
  final String createdBy, rentAmount, rentCurrency, updatedAt;
  final String? organisation;
  final List<String> landlords, tenants;

  /// "ZAR 12,000": whole units, the period left out.
  String get rent {
    final whole = rentAmount.split('.').first;
    return moneyText(whole, rentCurrency, decimals: 0);
  }
}

(String, Tone) leaseStatus(String status) => switch (status) {
  'DRAFT' => ('Draft', Tone.neutral),
  'SENT_FOR_SIGNING' => ('Out for signing', Tone.primary),
  'SIGNED' => ('Signed', Tone.success),
  'DECLINED' => ('Declined', Tone.danger),
  'CANCELLED' => ('Cancelled', Tone.neutral),
  'EXPIRED' => ('Expired', Tone.warning),
  _ => (sentenceFromCode(status), Tone.neutral),
};

/// One person an agreement goes to.
typedef OversightRecipient = ({
  int order,
  String role,
  String name,
  String status,
});

/// An agreement as the oversight list shows it.
class OversightAgreement {
  const OversightAgreement({
    required this.id,
    required this.reference,
    required this.name,
    required this.status,
    this.fromLease = false,
    this.sender = '',
    this.organisation,
    this.recipients = const [],
    this.updatedAt = '',
  });

  factory OversightAgreement.fromJson(Map<String, dynamic> j) =>
      OversightAgreement(
        id: '${j['id'] ?? ''}',
        reference: j['reference'] as String? ?? '',
        name: j['name'] as String? ?? '',
        status: j['status'] as String? ?? '',
        fromLease: j['source'] == 'LEASE',
        sender:
            (j['sender'] as Map<String, dynamic>?)?['name'] as String? ?? '',
        organisation:
            (j['organisation'] as Map<String, dynamic>?)?['name'] as String?,
        recipients: [
          for (final r in (j['recipients'] as List?) ?? const [])
            if (r is Map<String, dynamic>)
              (
                order: (r['order'] as num?)?.toInt() ?? 0,
                role: r['role'] as String? ?? '',
                name: r['name'] as String? ?? '',
                status: r['status'] as String? ?? '',
              ),
        ]..sort((a, b) => a.order.compareTo(b.order)),
        updatedAt: j['updated_at'] as String? ?? '',
      );

  final String id, reference, name, status, sender, updatedAt;
  final bool fromLease;
  final String? organisation;
  final List<OversightRecipient> recipients;
}

(String, Tone) agreementStatus(String status) => switch (status) {
  'DRAFT' => ('Draft', Tone.neutral),
  'OUT_FOR_SIGNATURE' => ('Out for signature', Tone.primary),
  'COMPLETED' => ('Completed', Tone.success),
  'DECLINED' => ('Declined', Tone.danger),
  'CANCELLED' => ('Cancelled', Tone.neutral),
  'EXPIRED' => ('Expired', Tone.warning),
  _ => (sentenceFromCode(status), Tone.neutral),
};

(String, Tone) recipientStatus(String status) => switch (status) {
  'WAITING' => ('Waiting for their turn', Tone.neutral),
  'ACTIVE' => ('Needs to act', Tone.primary),
  'SIGNED' => ('Signed', Tone.success),
  'APPROVED' => ('Approved', Tone.success),
  'DECLINED' => ('Declined', Tone.danger),
  'CC' => ('Gets a copy', Tone.info),
  _ => (sentenceFromCode(status), Tone.neutral),
};

const recipientRoles = {
  'SIGNER': 'Signer',
  'APPROVER': 'Approver',
  'CC': 'Copy',
};

/// Reads the oversight lists. Throws [ApiFailure].
class SigningOversight {
  SigningOversight(this._api);
  final ApiClient _api;

  Future<Paged<OversightLease>> leases(String? status, int page) async =>
      Paged.fromJson(
        (await _api.get(
          withQuery('/v1/admin/leases', {
            'status': status,
            'page': page,
            'page_size': 20,
          }),
        )).body,
        OversightLease.fromJson,
      );

  Future<Paged<OversightAgreement>> agreements(
    String? status,
    int page,
  ) async => Paged.fromJson(
    (await _api.get(
      withQuery('/v1/admin/agreements', {
        'status': status,
        'page': page,
        'page_size': 20,
      }),
    )).body,
    OversightAgreement.fromJson,
  );
}

const _leaseChoices = <ChipChoice<String?>>[
  (value: null, label: 'All'),
  (value: 'DRAFT', label: 'Draft'),
  (value: 'SENT_FOR_SIGNING', label: 'Out for signing'),
  (value: 'SIGNED', label: 'Signed'),
  (value: 'DECLINED', label: 'Declined'),
  (value: 'CANCELLED', label: 'Cancelled'),
  (value: 'EXPIRED', label: 'Expired'),
];

const _agreementChoices = <ChipChoice<String?>>[
  (value: null, label: 'All'),
  (value: 'DRAFT', label: 'Draft'),
  (value: 'OUT_FOR_SIGNATURE', label: 'Out for signature'),
  (value: 'COMPLETED', label: 'Completed'),
  (value: 'DECLINED', label: 'Declined'),
  (value: 'CANCELLED', label: 'Cancelled'),
  (value: 'EXPIRED', label: 'Expired'),
];

const _oversightNote =
    'Read-only. Names and addresses are shown for support; documents are '
    'opened only by the people who sent or received them.';

/// Every lease drafted on the site, read-only.
class AdminLeasesScreen extends StatefulWidget {
  const AdminLeasesScreen({super.key});

  @override
  State<AdminLeasesScreen> createState() => _AdminLeasesScreenState();
}

class _AdminLeasesScreenState extends State<AdminLeasesScreen> {
  String? _status;
  final _list = GlobalKey<PagedListState<OversightLease>>();

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.signingOversight)) {
      return const AdminPageFrame(
        title: 'Leases',
        children: [
          RoleNoAccess(what: 'the leases', roles: AdminRoles.signingOversight),
        ],
      );
    }
    return AdminPageFrame(
      title: 'Leases',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Leases',
          'Every lease drafted on the site. $_oversightNote',
        ),
        ChipBar<String?>(
          label: 'Lease status',
          keyPrefix: 'lease-status',
          choices: _leaseChoices,
          selected: _status,
          onSelected: (s) => setState(() => _status = s),
        ),
        PagedList<OversightLease>(
          key: _list,
          filters: _status ?? 'all',
          load: (page) =>
              SigningOversight(adminApi(context)).leases(_status, page),
          loadingLabel: 'Loading the leases',
          pagesLabel: 'Lease pages',
          empty: const EmptyBlock('No leases here'),
          itemBuilder: (context, l) {
            final (label, tone) = leaseStatus(l.status);
            final by = [l.createdBy, ?l.organisation].join(', ');
            return AdminRow(
              key: Key('lease-${l.id}'),
              title: l.address,
              badges: [
                ToneBadge(label, tone: tone),
                if (l.marketCode.isNotEmpty)
                  ToneBadge(l.marketCode, tone: Tone.accent),
              ],
              lines: [
                Text(
                  '${l.reference} · ${l.templateName} v${l.templateVersion} '
                  '· by $by · ${l.rent}',
                ),
                MetaText(
                  'Landlords: ${l.landlords.join(', ')} · '
                  'Tenants: ${l.tenants.join(', ')} · '
                  'updated ${formatWhen(l.updatedAt)}',
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Every document sent for signature, read-only.
class AdminAgreementsScreen extends StatefulWidget {
  const AdminAgreementsScreen({super.key});

  @override
  State<AdminAgreementsScreen> createState() => _AdminAgreementsScreenState();
}

class _AdminAgreementsScreenState extends State<AdminAgreementsScreen> {
  String? _status;
  final _list = GlobalKey<PagedListState<OversightAgreement>>();

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.signingOversight)) {
      return const AdminPageFrame(
        title: 'Agreements',
        children: [
          RoleNoAccess(
            what: 'the agreements',
            roles: AdminRoles.signingOversight,
          ),
        ],
      );
    }
    return AdminPageFrame(
      title: 'Agreements',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Agreements',
          'Every document sent for signature. $_oversightNote',
        ),
        ChipBar<String?>(
          label: 'Agreement status',
          keyPrefix: 'agreement-status',
          choices: _agreementChoices,
          selected: _status,
          onSelected: (s) => setState(() => _status = s),
        ),
        PagedList<OversightAgreement>(
          key: _list,
          filters: _status ?? 'all',
          load: (page) =>
              SigningOversight(adminApi(context)).agreements(_status, page),
          loadingLabel: 'Loading the agreements',
          pagesLabel: 'Agreement pages',
          empty: const EmptyBlock('No agreements here'),
          itemBuilder: (context, a) {
            final (label, tone) = agreementStatus(a.status);
            final by = [a.sender, ?a.organisation].join(', ');
            return AdminRow(
              key: Key('agreement-${a.id}'),
              title: a.name,
              badges: [
                ToneBadge(label, tone: tone),
                if (a.fromLease) const ToneBadge('Lease', tone: Tone.info),
              ],
              lines: [
                Text(
                  '${a.reference} · sent by $by · '
                  'updated ${formatWhen(a.updatedAt)}',
                ),
                Wrap(
                  spacing: Space.x1,
                  runSpacing: Space.x1,
                  children: [for (final r in a.recipients) _RecipientChip(r)],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _RecipientChip extends StatelessWidget {
  const _RecipientChip(this.r);
  final OversightRecipient r;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = recipientStatus(r.status);
    return ToneBadge(
      '${r.name} · ${recipientRoles[r.role] ?? sentenceFromCode(r.role)} · $label',
      tone: tone,
    );
  }
}
