import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'placements_data.dart';

/// Paid placements: give a listing "Featured" or "Sponsored" for a period,
/// and end or cancel one.
class AdminPlacementsScreen extends StatefulWidget {
  const AdminPlacementsScreen({super.key});

  @override
  State<AdminPlacementsScreen> createState() => _AdminPlacementsScreenState();
}

class _AdminPlacementsScreenState extends State<AdminPlacementsScreen> {
  final _list = GlobalKey<PagedListState<Placement>>();
  final _reference = TextEditingController();
  final _subscription = TextEditingController();
  final _note = TextEditingController();

  String? _status;
  Outcome? _outcome;

  PlacementListing? _found;
  String _kind = 'FEATURED';
  String? _startDay;
  TimeOfDay? _startTime;
  String? _endDay;
  TimeOfDay? _endTime;
  Map<String, String> _errors = {};
  bool _busy = false;

  PlacementsAdmin get _repo => PlacementsAdmin(adminApi(context));

  @override
  void dispose() {
    _reference.dispose();
    _subscription.dispose();
    _note.dispose();
    super.dispose();
  }

  String _moment(String? day, TimeOfDay? time) {
    final d = parseDay(day);
    if (d == null) return '';
    final t = time ?? const TimeOfDay(hour: 0, minute: 0);
    return rfc3339Utc(DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _find() async {
    final ref = _reference.text.trim();
    setState(() {
      _errors = {};
      _outcome = null;
    });
    if (ref.isEmpty) {
      setState(
        () => _errors = {
          'reference': "Enter the listing's reference, such as RP-ZW-10001.",
        },
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final found = await _repo.findListing(ref);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _found = found;
        if (found == null) {
          _errors = {'reference': 'No public listing has this reference.'};
        }
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _outcome = failed(placementErrorText(f));
      });
    }
  }

  Future<void> _submit() async {
    final listing = _found;
    if (listing == null) return _find();
    setState(() {
      _busy = true;
      _errors = {};
      _outcome = null;
    });
    try {
      final p = await _repo.grant(
        listingId: listing.id,
        kind: _kind,
        startsAt: _moment(_startDay, _startTime),
        endsAt: _moment(_endDay, _endTime),
        subscriptionId: _subscription.text.trim(),
        note: _note.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _outcome = done(
          '${p.listing.reference.isEmpty ? listing.reference : p.listing.reference}'
          ' is ${p.label.toLowerCase()} from ${formatWhen(p.startsAt)} to '
          '${formatWhen(p.endsAt)}.',
        );
        _reference.clear();
        _note.clear();
        _found = null;
      });
      await _list.currentState?.reload();
    } on ApiFailure catch (f) {
      if (!mounted) return;
      const shown = {
        'reference',
        'subscription_id',
        'starts_at',
        'ends_at',
        'note',
      };
      final fields = {
        for (final e in f.fields.entries)
          if (shown.contains(e.key)) e.key: e.value,
      };
      setState(() {
        _busy = false;
        _errors = fields;
        if (fields.isEmpty) {
          _outcome = failed(
            placementErrorText(f),
            detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
          );
        }
      });
    }
  }

  Future<void> _end(Placement p) async {
    final scheduled = p.status == 'SCHEDULED';
    final ended = await showReasonDialog(
      context,
      title: scheduled ? 'Cancel this placement?' : 'End this placement now?',
      body:
          '${p.listing.title} stops showing “${p.label}” at once. Nothing is '
          'refunded here.',
      reasonLabel: 'Reason',
      reasonRequired: false,
      reasonMin: 0,
      reasonMax: 500,
      longReason: 'Use 500 characters or fewer.',
      confirmLabel: scheduled ? 'Cancel the placement' : 'End the placement',
      busyLabel: 'Saving…',
      onConfirm: (input) async {
        try {
          await _repo.end(p.id, input.reason);
          return null;
        } on ApiFailure catch (f) {
          final reason = f.fields['reason'];
          if (reason != null) return DialogProblem(reason, field: 'reason');
          return DialogProblem(placementErrorText(f));
        }
      },
    );
    if (!ended || !mounted) return;
    setState(
      () => _outcome = done(
        'The placement of ${p.listing.reference} has ended. The listing no '
        'longer shows it.',
      ),
    );
    await _list.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.placement)) {
      return const AdminPageFrame(
        title: 'Featured and sponsored',
        children: [
          RoleNoAccess(
            what: 'the paid placements',
            roles: AdminRoles.placement,
          ),
        ],
      );
    }
    return AdminPageFrame(
      title: 'Featured and sponsored',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Featured and sponsored',
          'Paid placements: the listing shows “Featured” or “Sponsored”, '
              'comes first in search, and says the advertiser paid for it. '
              'Granting charges nothing; bill it with an invoice. Every change '
              'is in the audit log.',
        ),
        _grantForm(),
        if (_outcome != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Notice(
              _outcome!.message,
              tone: _outcome!.tone,
              detail: _outcome!.detail,
            ),
          ),
        ChipBar<String?>(
          label: 'Placement status',
          keyPrefix: 'placement-status',
          selected: _status,
          onSelected: (v) => setState(() => _status = v),
          choices: [
            (value: null, label: 'All'),
            for (final s in placementStatuses) (value: s.value, label: s.label),
          ],
        ),
        PagedList<Placement>(
          key: _list,
          filters: _status ?? 'all',
          load: (page) => _repo.list(page: page, status: _status),
          itemBuilder: (context, p) => _row(p),
          loadingLabel: 'Loading placements',
          empty: const EmptyBlock('No placements here'),
          pagesLabel: 'Placement pages',
        ),
      ],
    );
  }

  Widget _row(Placement p) {
    final (status, tone) = placementStatus(p.status);
    return AdminRow(
      key: Key('placement-${p.id}'),
      title: p.listing.title,
      badges: [
        ToneBadge(p.label, tone: Tone.accent),
        ToneBadge(status, tone: tone),
      ],
      lines: [
        MetaText(
          '${p.listing.reference} · ${p.listing.marketCode} · '
          '${formatWhen(p.startsAt)} to ${formatWhen(p.stopsAt)} · '
          'granted by ${p.grantedBy}',
        ),
        if (p.note != null && p.note!.isNotEmpty) Text('Note: ${p.note}'),
        if (p.endReason != null && p.endReason!.isNotEmpty)
          Text('Ended: ${p.endReason}'),
      ],
      trailing: p.status == 'SCHEDULED' || p.status == 'ACTIVE'
          ? OutlinedButton(
              key: Key('placement-end-${p.id}'),
              onPressed: () => _end(p),
              child: Text(p.status == 'SCHEDULED' ? 'Cancel' : 'End now'),
            )
          : null,
    );
  }

  Widget _grantForm() {
    final found = _found;
    return AdminSection(
      title: 'Give a listing a placement',
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const Key('placement-reference'),
                controller: _reference,
                enabled: !_busy,
                onChanged: (_) {
                  if (_found != null) setState(() => _found = null);
                },
                decoration: InputDecoration(
                  labelText: 'Listing reference',
                  errorText: _errors['reference'],
                  errorMaxLines: 3,
                ),
              ),
            ),
            const SizedBox(width: Space.x2),
            SizedBox(
              height: 56,
              child: OutlinedButton(
                key: const Key('placement-find'),
                onPressed: _busy ? null : _find,
                child: const Text('Find'),
              ),
            ),
          ],
        ),
        if (found != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.x2),
            child: Text(
              '${found.reference}: ${found.title}',
              key: const Key('placement-found'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('placement-kind'),
          label: 'Placement',
          value: _kind,
          enabled: !_busy,
          options: [
            for (final k in placementKinds) SelectOption(k.value, k.label),
          ],
          onChanged: (v) => setState(() => _kind = v ?? 'FEATURED'),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('placement-subscription'),
          controller: _subscription,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: 'Subscription ID (optional)',
            helperText: "Counts against that plan's featured listings.",
            helperMaxLines: 3,
            errorText: _errors['subscription_id'],
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        _MomentField(
          keyPrefix: 'placement-starts',
          timeLabel: 'Start time',
          label: 'Starts (optional)',
          helper: 'Now when left empty. Your local time.',
          day: _startDay,
          time: _startTime,
          error: _errors['starts_at'],
          enabled: !_busy,
          onDay: (v) => setState(() => _startDay = v),
          onTime: (v) => setState(() => _startTime = v),
        ),
        const SizedBox(height: Space.x3),
        _MomentField(
          keyPrefix: 'placement-ends',
          timeLabel: 'End time',
          label: 'Ends',
          helper: 'At most 366 days after the start.',
          day: _endDay,
          time: _endTime,
          error: _errors['ends_at'],
          enabled: !_busy,
          onDay: (v) => setState(() => _endDay = v),
          onTime: (v) => setState(() => _endTime = v),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('placement-note'),
          controller: _note,
          enabled: !_busy,
          maxLength: 500,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: 'Internal note (optional)',
            helperText:
                'Such as the invoice it was paid with. Not shown publicly.',
            helperMaxLines: 3,
            errorText: _errors['note'],
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('placement-submit'),
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy
                  ? 'Saving…'
                  : (found == null ? 'Find the listing' : 'Give the placement'),
            ),
          ),
        ),
      ],
    );
  }
}

/// A day and a time of day, in local time.
class _MomentField extends StatelessWidget {
  const _MomentField({
    required this.keyPrefix,
    required this.label,
    required this.timeLabel,
    required this.helper,
    required this.day,
    required this.time,
    required this.onDay,
    required this.onTime,
    this.error,
    this.enabled = true,
  });

  final String keyPrefix;
  final String label;
  final String timeLabel;
  final String helper;
  final String? day;
  final TimeOfDay? time;
  final ValueChanged<String?> onDay;
  final ValueChanged<TimeOfDay?> onTime;
  final String? error;
  final bool enabled;

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: time ?? const TimeOfDay(hour: 0, minute: 0),
    );
    if (picked != null) onTime(picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = time ?? const TimeOfDay(hour: 0, minute: 0);
    final hhmm =
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayField(
          key: Key('$keyPrefix-day'),
          label: label,
          value: day,
          helper: helper,
          error: error,
          clearable: true,
          enabled: enabled,
          onChanged: onDay,
        ),
        if (day != null && day!.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: Space.x2),
              child: OutlinedButton.icon(
                key: Key('$keyPrefix-time'),
                onPressed: enabled ? () => _pickTime(context) : null,
                icon: const Icon(Icons.schedule),
                label: Text('$timeLabel: $hhmm'),
              ),
            ),
          ),
      ],
    );
  }
}
