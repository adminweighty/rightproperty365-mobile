import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../admin_links.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'listing_reports_data.dart';

const _intro =
    'What visitors reported. Dismiss a report, warn the advertiser, or take '
    'the listing down. Every decision is in the audit log.';

const _statusChoices = <ChipChoice<String?>>[
  (value: 'OPEN', label: 'Open'),
  (value: 'ACTIONED', label: 'Acted on'),
  (value: 'DISMISSED', label: 'Dismissed'),
  (value: null, label: 'All'),
];

/// What visitors reported about listings: dismiss a report, warn the
/// advertiser, or take the listing down.
class AdminListingReportsScreen extends StatefulWidget {
  const AdminListingReportsScreen({super.key});

  @override
  State<AdminListingReportsScreen> createState() =>
      _AdminListingReportsScreenState();
}

class _AdminListingReportsScreenState extends State<AdminListingReportsScreen> {
  final _list = GlobalKey<PagedListState<ListingReport>>();
  String? _status = 'OPEN';
  Outcome? _outcome;

  Future<void> _decide(ListingReport r, ReportDecision d) async {
    final (title, body, label, confirm) = switch (d) {
      ReportDecision.dismiss => (
        'Dismiss this report?',
        'Nothing happens to the listing.',
        'Why (kept with the report)',
        'Dismiss the report',
      ),
      ReportDecision.warn => (
        'Warn the advertiser?',
        'The advertiser is emailed your message. The listing stays online. '
            'Every open report on it is closed.',
        'Message to the advertiser',
        'Send the warning',
      ),
      ReportDecision.unpublish => (
        'Take the listing down?',
        'The listing leaves the public site at once. The advertiser is '
            'emailed your reason and can correct it and send it for review '
            'again. Every open report on it is closed.',
        'Reason, shown to the advertiser',
        'Take it down',
      ),
    };
    final ref = r.listing.reference;
    final repo = ListingReportsAdmin(adminApi(context));
    final ok = await showReasonDialog(
      context,
      title: title,
      body: body,
      confirmLabel: confirm,
      busyLabel: 'Saving…',
      danger: d == ReportDecision.unpublish,
      reasonLabel: label,
      reasonRequired: false,
      reasonMin: 0,
      reasonMax: 1000,
      longReason: 'Use 1000 characters or fewer.',
      onConfirm: (input) async {
        try {
          await repo.decide(r.id, d, input.reason);
          return null;
        } on ApiFailure catch (f) {
          final field = f.fields[d.field];
          if (field != null) return DialogProblem(field, field: 'reason');
          return DialogProblem(f.message);
        }
      },
    );
    if (!ok || !mounted) return;
    setState(
      () => _outcome = done(switch (d) {
        ReportDecision.dismiss => 'Report dismissed.',
        ReportDecision.warn => 'The advertiser of $ref was warned.',
        ReportDecision.unpublish =>
          '$ref is taken down. The advertiser was told why.',
      }),
    );
    await _list.currentState?.reload();
  }

  Widget _row(BuildContext context, ListingReport r) {
    final l = r.listing;
    return AdminRow(
      key: Key('report-${r.id}'),
      title: l.title.isEmpty ? 'Untitled listing' : l.title,
      onTap: l.id.isEmpty ? null : () => openAdminListingReview(context, l.id),
      badges: [
        ToneBadge(reportReasonText(r.reason), tone: reportReasonTone(r.reason)),
        if (l.openReports > 1)
          ToneBadge('${l.openReports} open reports', tone: Tone.danger),
      ],
      lines: [
        Text('(${l.reference}, ${l.marketCode}, ${l.statusWords})'),
        MetaText('${formatWhen(r.createdAt)} · by a ${r.reporter}'),
        if (r.note != null) Text('“${r.note}”'),
        if (!r.open) MetaText(r.decisionText),
      ],
      trailing: r.open
          ? Wrap(
              spacing: Space.x2,
              runSpacing: Space.x2,
              children: [
                OutlinedButton(
                  key: Key('dismiss-${r.id}'),
                  onPressed: () => _decide(r, ReportDecision.dismiss),
                  child: const Text('Dismiss'),
                ),
                OutlinedButton(
                  key: Key('warn-${r.id}'),
                  onPressed: () => _decide(r, ReportDecision.warn),
                  child: const Text('Warn the advertiser'),
                ),
                DangerButton(
                  key: Key('unpublish-${r.id}'),
                  label: 'Take the listing down',
                  onPressed: () => _decide(r, ReportDecision.unpublish),
                ),
              ],
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.listingReview)) {
      return const AdminPageFrame(
        title: 'Reported listings',
        children: [
          RoleNoAccess(
            what: 'the reported listings',
            roles: AdminRoles.listingReview,
          ),
        ],
      );
    }
    final repo = ListingReportsAdmin(adminApi(context));
    final outcome = _outcome;
    return AdminPageFrame(
      title: 'Reported listings',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro('Reported listings', _intro),
        if (outcome != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x4),
            child: Notice(
              outcome.message,
              key: const Key('report-outcome'),
              tone: outcome.tone,
            ),
          ),
        ChipBar<String?>(
          label: 'Report status',
          choices: _statusChoices,
          selected: _status,
          keyPrefix: 'report-status',
          onSelected: (v) => setState(() {
            _status = v;
            _outcome = null;
          }),
        ),
        PagedList<ListingReport>(
          key: _list,
          filters: _status ?? 'ALL',
          load: (page) => repo.list(status: _status, page: page),
          itemBuilder: _row,
          loadingLabel: 'Loading reports',
          empty: const EmptyBlock('No reports here', key: Key('reports-empty')),
        ),
      ],
    );
  }
}
