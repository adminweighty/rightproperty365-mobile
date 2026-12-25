import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/tokens.dart';
import '../../core/api/api_client.dart';
import '../../core/market_time.dart';
import '../../core/widgets/badge.dart';
import '../../core/widgets/brand.dart';
import '../appointments/appointment_screens.dart' show pickAppointmentTime;

/// The viewing time of a request (API 0.77.0): its appointment, or whether
/// the person working the request may propose a time for one that came
/// without.
class RequestViewing {
  const RequestViewing({
    this.canPropose = false,
    this.reason,
    this.timezone = 'Africa/Harare',
    this.statusLabel,
    this.status,
    this.startUtc,
  });

  factory RequestViewing.fromJson(Map<String, dynamic> json) {
    final a = json['appointment'];
    return RequestViewing(
      canPropose: json['can_propose'] == true,
      reason: json['reason'] as String?,
      timezone: json['timezone'] as String? ?? 'Africa/Harare',
      status: a is Map ? a['status'] as String? : null,
      statusLabel: a is Map
          ? (a['status_label'] ?? a['status']) as String?
          : null,
      startUtc: a is Map
          ? DateTime.tryParse(
              '${a['proposed_start_utc'] ?? a['start_utc'] ?? ''}',
            )
          : null,
    );
  }

  final bool canPropose;

  /// REQUEST_HAS_APPOINTMENT, CUSTOMER_HAS_NO_ACCOUNT or REQUEST_CLOSED.
  final String? reason;

  /// The market's zone: times are entered and shown in it.
  final String timezone;
  final String? status;
  final String? statusLabel;
  final DateTime? startUtc;

  bool get hasAppointment => status != null;
}

String _path(String requestId) =>
    '/v1/agent/property-requests/${Uri.encodeComponent(requestId)}/viewing';

/// "Viewing time" on a request: the appointment's state, or a way to
/// propose a time. The customer then accepts, proposes another or declines.
class ViewingProposalSection extends StatefulWidget {
  const ViewingProposalSection({
    super.key,
    required this.requestId,
    this.onProposed,
  });

  final String requestId;

  /// Called after a time was proposed: the request has moved to Contacted.
  final VoidCallback? onProposed;

  @override
  State<ViewingProposalSection> createState() => _ViewingProposalSectionState();
}

class _ViewingProposalSectionState extends State<ViewingProposalSection> {
  RequestViewing? _viewing;
  bool _started = false;
  bool _busy = false;
  String? _problem;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _read(AppScope.of(context).api);
  }

  Future<void> _read(ApiClient api) async {
    try {
      final viewing = RequestViewing.fromJson(
        (await api.get(_path(widget.requestId))).body,
      );
      if (mounted) setState(() => _viewing = viewing);
    } on ApiFailure {
      // An older server, or no right to it: the request stands without.
    }
  }

  Future<void> _propose(RequestViewing viewing) async {
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final startUtc = await pickAppointmentTime(
      context,
      zone: viewing.timezone,
      currentUtc: DateTime.now().toUtc().add(const Duration(days: 1)),
    );
    if (startUtc == null || !mounted) return;
    if (!startUtc.isAfter(DateTime.now().toUtc())) {
      setState(() => _problem = 'Choose a time that is still to come.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final next = RequestViewing.fromJson(
        (await api.postJson(_path(widget.requestId), {
          'start_utc': startUtc.toUtc().toIso8601String(),
        })).body,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _viewing = next;
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Time proposed. The customer is told by email.'),
        ),
      );
      widget.onProposed?.call();
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = switch (failure.code) {
          'REQUEST_HAS_APPOINTMENT' =>
            'This request already has an appointment. Open Appointments.',
          'CUSTOMER_HAS_NO_ACCOUNT' => _reasons['CUSTOMER_HAS_NO_ACCOUNT'],
          'REQUEST_CLOSED' => _reasons['REQUEST_CLOSED'],
          _ when failure.isNetwork =>
            'We could not reach the service. Check your connection and try '
                'again.',
          _ => failure.fields['start_utc'] ?? failure.message,
        };
      });
    }
  }

  static const _reasons = {
    'CUSTOMER_HAS_NO_ACCOUNT':
        'This customer has no account, so a time cannot be proposed here. '
        'Agree a time with them by reply, phone or email.',
    'REQUEST_CLOSED': 'This request is closed.',
  };

  @override
  Widget build(BuildContext context) {
    final viewing = _viewing;
    if (viewing == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Column(
      key: const Key('lead-viewing'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.x5),
        const SectionHeading('Viewing time'),
        const SizedBox(height: Space.x2),
        if (viewing.hasAppointment) ...[
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (viewing.startUtc != null)
                Text(
                  '${MarketTime.format(viewing.startUtc!, viewing.timezone)} '
                  '(${MarketTime.zoneName(viewing.timezone)} time)',
                  style: text.bodyLarge,
                ),
              AppBadge(viewing.statusLabel ?? ''),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const Key('lead-viewing-open'),
              onPressed: () => context.push(Routes.receivedAppointments),
              child: const Text('Open appointments'),
            ),
          ),
        ] else if (viewing.canPropose) ...[
          Text(
            'The customer did not ask for a time. Propose one: they accept '
            'it, propose another or decline.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.x2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('lead-viewing-propose'),
              onPressed: _busy ? null : () => _propose(viewing),
              icon: const Icon(Icons.event_outlined),
              label: Text(_busy ? 'Sending…' : 'Propose a time'),
            ),
          ),
        ] else
          Text(
            _reasons[viewing.reason] ?? 'A time cannot be proposed here.',
            key: const Key('lead-viewing-reason'),
            style: text.bodyMedium,
          ),
        if (_problem != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _problem!,
              key: const Key('lead-viewing-problem'),
              style: text.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}
