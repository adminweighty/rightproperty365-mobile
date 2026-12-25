import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/badge.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/searchable_select.dart';
import '../../admin/kit/admin_format.dart' as format;
import 'listing_extras.dart';

/// "5 Jan 2027" of a day.
String formatDay(DateTime? day) =>
    day == null ? '' : format.formatDay(dayWire(day));

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.fields.values.firstOrNull ?? failure.message;

class _Note extends StatelessWidget {
  const _Note(this.note);

  final ({String message, bool ok})? note;

  @override
  Widget build(BuildContext context) => note == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Semantics(
            liveRegion: true,
            child: Text(
              note!.message,
              key: const Key('extras-note'),
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: note!.ok ? null : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        );
}

/// The calendar of a short stay: the nights it cannot be booked, and its
/// stay rules. Nothing here books or reserves anything for a guest.
class StayCalendarScreen extends StatefulWidget {
  const StayCalendarScreen({super.key, required this.id});

  final String id;

  @override
  State<StayCalendarScreen> createState() => _StayCalendarScreenState();
}

class _StayCalendarScreenState extends State<StayCalendarScreen> {
  Future<void>? _load;
  late StayCalendar _calendar;
  final _minNights = TextEditingController();
  final _maxGuests = TextEditingController();
  final _blockNote = TextEditingController();
  DateTime? _first;
  DateTime? _last;
  String _reason = 'BLOCKED';
  bool _busy = false;
  ({String message, bool ok})? _note;

  ListingExtrasRepository get _repo => AppScope.of(context).listingExtras;

  Future<void> _read() async => _fill(await _repo.calendar(widget.id));

  void _fill(StayCalendar calendar) {
    _calendar = calendar;
    _minNights.text = '${calendar.minNights}';
    _maxGuests.text = calendar.maxGuests == null ? '' : '${calendar.maxGuests}';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    _minNights.dispose();
    _maxGuests.dispose();
    _blockNote.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: done, ok: true);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  Future<void> _saveRules() async {
    final nights = int.tryParse(_minNights.text.trim());
    final guests = int.tryParse(_maxGuests.text.trim());
    if (nights == null || nights < 1 || nights > 365) {
      return setState(
        () => _note = (
          message: 'Type the shortest stay as a number of nights, 1 to 365.',
          ok: false,
        ),
      );
    }
    if (guests == null || guests < 1 || guests > 100) {
      return setState(
        () => _note = (
          message: 'Type how many guests it sleeps, 1 to 100.',
          ok: false,
        ),
      );
    }
    await _run(() async {
      await _repo.stayRules(widget.id, minNights: nights, maxGuests: guests);
      _calendar = await _repo.calendar(widget.id);
    }, 'Stay rules saved.');
  }

  Future<void> _pick({required bool first}) async {
    final start = first ? _calendar.from : (_first ?? _calendar.from);
    final picked = await showDatePicker(
      context: context,
      initialDate: (first ? _first : _last) ?? start,
      firstDate: start,
      lastDate: _calendar.to,
      helpText: first ? 'First night' : 'Last night',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (first) {
        _first = picked;
        if (_last != null && _last!.isBefore(picked)) _last = picked;
      } else {
        _last = picked;
      }
    });
  }

  Future<void> _block() async {
    final first = _first;
    final last = _last ?? _first;
    if (first == null || last == null) {
      return setState(
        () => _note = (message: 'Choose the first night.', ok: false),
      );
    }
    await _run(() async {
      _calendar = await _repo.change(
        widget.id,
        from: first,
        to: last,
        status: _reason,
        note: _blockNote.text,
      );
      _first = null;
      _last = null;
      _blockNote.clear();
    }, 'Those nights can no longer be booked.');
  }

  Future<void> _free(BlockedNights range) => _run(() async {
    _calendar = await _repo.change(
      widget.id,
      from: range.first,
      to: range.last,
      status: 'AVAILABLE',
    );
  }, 'Those nights are available again.');

  String _span(DateTime a, DateTime b) =>
      a == b ? formatDay(a) : '${formatDay(a)} to ${formatDay(b)}';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar and stay rules')),
      body: AsyncView<void>(
        future: _load!,
        onRetry: () => setState(() {
          _load = _read();
        }),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            _Note(_note),
            const SectionHeading('Stay rules'),
            const SizedBox(height: Space.x3),
            TextField(
              key: const Key('stay-min-nights'),
              controller: _minNights,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Shortest stay (nights)',
              ),
            ),
            const SizedBox(height: Space.x3),
            TextField(
              key: const Key('stay-max-guests'),
              controller: _maxGuests,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Guests it sleeps'),
            ),
            const SizedBox(height: Space.x3),
            FilledButton.tonal(
              key: const Key('stay-rules-save'),
              onPressed: _busy ? null : _saveRules,
              child: const Text('Save stay rules'),
            ),
            const SizedBox(height: Space.x5),
            const SectionHeading('Nights that cannot be booked'),
            const SizedBox(height: Space.x2),
            Text(
              'Guests see only whether a night is available. The reason and '
              'your note stay private.',
              style: text.bodySmall?.copyWith(color: c.muted),
            ),
            const SizedBox(height: Space.x3),
            if (_calendar.ranges.isEmpty)
              Text(
                'Every night is available.',
                key: const Key('stay-all-available'),
                style: text.bodyMedium,
              ),
            for (final (i, r) in _calendar.ranges.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x2),
                child: BrandCard(
                  key: Key('stay-range-$i'),
                  child: Padding(
                    padding: const EdgeInsets.all(Space.x3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: Space.x2,
                          runSpacing: Space.x1,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _span(r.first, r.last),
                              style: text.titleSmall,
                            ),
                            AppBadge(
                              r.reasonLabel,
                              tone: r.reason == 'BOOKED'
                                  ? BadgeTone.success
                                  : BadgeTone.neutral,
                            ),
                          ],
                        ),
                        if (r.note != null && r.note!.isNotEmpty)
                          Text(r.note!, style: text.bodyMedium),
                        TextButton(
                          key: Key('stay-free-$i'),
                          onPressed: _busy ? null : () => _free(r),
                          child: const Text('Make available again'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: Space.x4),
            const SectionHeading('Close some nights'),
            const SizedBox(height: Space.x3),
            OutlinedButton.icon(
              key: const Key('stay-first'),
              onPressed: _busy ? null : () => _pick(first: true),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                _first == null
                    ? 'Choose the first night'
                    : 'First night: ${formatDay(_first)}',
              ),
            ),
            const SizedBox(height: Space.x2),
            OutlinedButton.icon(
              key: const Key('stay-last'),
              onPressed: _busy || _first == null
                  ? null
                  : () => _pick(first: false),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                _first == null
                    ? 'Last night'
                    : 'Last night: ${formatDay(_last ?? _first)}',
              ),
            ),
            const SizedBox(height: Space.x3),
            SearchableSelectField<String>(
              key: const Key('stay-reason'),
              label: 'Why',
              options: const [
                SelectOption('BLOCKED', 'Not available (my choice)'),
                SelectOption('BOOKED', 'Booked by a guest'),
              ],
              value: _reason,
              onChanged: (v) => setState(() => _reason = v ?? 'BLOCKED'),
            ),
            const SizedBox(height: Space.x3),
            TextField(
              key: const Key('stay-note'),
              controller: _blockNote,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Private note (optional)',
              ),
            ),
            FilledButton(
              key: const Key('stay-block'),
              onPressed: _busy ? null : _block,
              child: Text(_busy ? 'Working…' : 'Close these nights'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hire by the hour of a showroom, hall or similar: the rate, the hours
/// and the rules. A booking is an enquiry: no payment is taken here.
class HourlyHireScreen extends StatefulWidget {
  const HourlyHireScreen({super.key, required this.id});

  final String id;

  @override
  State<HourlyHireScreen> createState() => _HourlyHireScreenState();
}

class _HourlyHireScreenState extends State<HourlyHireScreen> {
  Future<void>? _load;
  late HourlySettings _s;
  final _text = {
    for (final key in const [
      'rate_per_hour',
      'min_minutes',
      'max_minutes',
      'cleaning_buffer_minutes',
      'capacity',
      'deposit',
      'cancellation_policy',
      'free_cancellation_hours',
      'lead_time_hours',
      'horizon_days',
    ])
      key: TextEditingController(),
  };

  /// The opening ranges, each with its own two fields.
  final _hours =
      <
        ({
          int weekday,
          TextEditingController opens,
          TextEditingController closes,
        })
      >[];
  bool _busy = false;
  int _picks = 0;
  Map<String, String> _errors = const {};
  ({String message, bool ok})? _note;

  ListingExtrasRepository get _repo => AppScope.of(context).listingExtras;

  Future<void> _read() async => _fill(await _repo.hourly(widget.id));

  void _fill(HourlySettings s) {
    _s = s;
    final values = {
      'rate_per_hour': s.ratePerHour,
      'min_minutes': '${s.minMinutes}',
      'max_minutes': '${s.maxMinutes}',
      'cleaning_buffer_minutes': '${s.bufferMinutes}',
      'capacity': '${s.capacity}',
      'deposit': s.deposit,
      'cancellation_policy': s.cancellationPolicy,
      'free_cancellation_hours': '${s.freeCancellationHours}',
      'lead_time_hours': '${s.leadTimeHours}',
      'horizon_days': '${s.horizonDays}',
    };
    for (final e in values.entries) {
      _text[e.key]!.text = e.value;
    }
    for (final h in _hours) {
      h.opens.dispose();
      h.closes.dispose();
    }
    _hours
      ..clear()
      ..addAll([
        for (final h in s.openingHours)
          (
            weekday: h.weekday,
            opens: TextEditingController(text: h.opens),
            closes: TextEditingController(text: h.closes),
          ),
      ]);
    _picks++;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    for (final h in _hours) {
      h.opens.dispose();
      h.closes.dispose();
    }
    super.dispose();
  }

  HourlySettings _current() {
    int whole(String key) => int.tryParse(_text[key]!.text.trim()) ?? -1;
    return _s.copyWith(
      ratePerHour: _text['rate_per_hour']!.text,
      minMinutes: whole('min_minutes'),
      maxMinutes: whole('max_minutes'),
      bufferMinutes: whole('cleaning_buffer_minutes'),
      capacity: whole('capacity'),
      deposit: _text['deposit']!.text,
      cancellationPolicy: _text['cancellation_policy']!.text,
      freeCancellationHours: whole('free_cancellation_hours'),
      leadTimeHours: whole('lead_time_hours'),
      horizonDays: whole('horizon_days'),
      openingHours: [
        for (final h in _hours)
          (
            weekday: h.weekday,
            opens: h.opens.text.trim(),
            closes: h.closes.text.trim(),
          ),
      ]..sort((a, b) => a.weekday.compareTo(b.weekday)),
    );
  }

  Future<void> _save() async {
    final settings = _current();
    final problems = settings.problems();
    for (final (key, label) in const [
      (
        'cleaning_buffer_minutes',
        'Type the minutes between bookings, 0 to 240.',
      ),
      ('free_cancellation_hours', 'Type a number of hours, 0 or more.'),
      ('lead_time_hours', 'Type a number of hours, 0 or more.'),
      ('horizon_days', 'Type a number of days, 1 or more.'),
    ]) {
      final value = int.tryParse(_text[key]!.text.trim());
      if (value == null ||
          value < (key == 'horizon_days' ? 1 : 0) ||
          (key == 'cleaning_buffer_minutes' && value > 240)) {
        problems[key] = label;
      }
    }
    if (problems.isNotEmpty) {
      return setState(() {
        _errors = problems;
        _note = (message: 'Check the fields marked below.', ok: false);
      });
    }
    setState(() {
      _busy = true;
      _errors = const {};
      _note = null;
    });
    try {
      final saved = await _repo.saveHourly(widget.id, settings);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _fill(saved);
        _note = (
          message: saved.enabled
              ? 'Saved. People can now ask to hire it by the hour.'
              : 'Saved. Hire by the hour is switched off.',
          ok: true,
        );
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errors = failure.fields;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  Future<void> _addHours() async {
    final day = await showSelectSheet<int>(
      context,
      title: 'Which day',
      options: [
        for (final (i, name) in weekdayNames.indexed) SelectOption(i + 1, name),
      ],
    );
    if (day == null || !mounted) return;
    setState(
      () => _hours.add((
        weekday: day,
        opens: TextEditingController(text: '08:00'),
        closes: TextEditingController(text: '17:00'),
      )),
    );
  }

  Future<void> _addClosedDay() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 730)),
      helpText: 'A day it is closed',
    );
    if (picked == null || !mounted) return;
    final date = dayWire(picked);
    setState(
      () => _s = _s.copyWith(
        exceptions: [
          for (final e in _s.exceptions)
            if (e['date'] != date) e,
          {'date': date, 'closed': true},
        ]..sort((a, b) => '${a['date']}'.compareTo('${b['date']}')),
      ),
    );
  }

  Widget _field(
    String key,
    String label, {
    bool digits = false,
    bool money = false,
    int lines = 1,
    String? helper,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: TextField(
      key: Key('hourly-$key'),
      controller: _text[key],
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 4,
      keyboardType: digits
          ? TextInputType.number
          : money
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      inputFormatters: digits ? [FilteringTextInputFormatter.digitsOnly] : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 3,
        errorText: _errors[key],
        errorMaxLines: 4,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Hire by the hour')),
      body: AsyncView<void>(
        future: _load!,
        onRetry: () => setState(() {
          _load = _read();
        }),
        builder: (context, _) {
          if (!_s.eligible) {
            return const MessageView(
              key: Key('hourly-not-eligible'),
              icon: Icons.schedule_outlined,
              title: 'Not for this type of property',
              body:
                  'Hire by the hour is for showrooms, halls, event spaces, '
                  'conference rooms, studios and offices.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              _Note(_note),
              Text(
                'People ask for a time and you confirm it. No payment is '
                'taken on RightProperty365: you arrange it with them.',
                style: text.bodyMedium?.copyWith(color: c.muted),
              ),
              SwitchListTile(
                key: const Key('hourly-enabled'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Offer hire by the hour'),
                value: _s.enabled,
                onChanged: (v) => setState(() => _s = _s.copyWith(enabled: v)),
              ),
              const SectionHeading('Rate'),
              const SizedBox(height: Space.x3),
              _field('rate_per_hour', 'Rate per hour', money: true),
              if (_s.currencies.length > 1) ...[
                SearchableSelectField<String>(
                  key: ValueKey('hourly-currency-$_picks'),
                  label: 'Currency',
                  options: [
                    for (final code in _s.currencies) SelectOption(code, code),
                  ],
                  value: _s.currency,
                  onChanged: (v) =>
                      setState(() => _s = _s.copyWith(currency: v)),
                ),
                const SizedBox(height: Space.x3),
              ] else
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: Text('In ${_s.currency}.', style: text.bodyMedium),
                ),
              _field(
                'deposit',
                'Security deposit (optional)',
                money: true,
                helper: 'Paid to you if you confirm the booking.',
              ),
              const SectionHeading('Booking length'),
              const SizedBox(height: Space.x3),
              SearchableSelectField<int>(
                key: ValueKey('hourly-increment-$_picks'),
                label: 'Bookings start every',
                options: const [
                  SelectOption(15, '15 minutes'),
                  SelectOption(30, '30 minutes'),
                  SelectOption(60, '60 minutes'),
                ],
                value: _s.incrementMinutes,
                onChanged: (v) =>
                    setState(() => _s = _s.copyWith(incrementMinutes: v)),
              ),
              const SizedBox(height: Space.x3),
              _field('min_minutes', 'Shortest booking (minutes)', digits: true),
              _field('max_minutes', 'Longest booking (minutes)', digits: true),
              _field(
                'cleaning_buffer_minutes',
                'Time kept free after each booking (minutes)',
                digits: true,
              ),
              _field(
                'capacity',
                'Bookings at the same time',
                digits: true,
                helper: '1 unless the place has several identical rooms.',
              ),
              const SectionHeading('Opening hours'),
              const SizedBox(height: Space.x2),
              if (_hours.isEmpty) Text('No hours yet.', style: text.bodyMedium),
              for (final (i, h) in _hours.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x2),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          weekdayNames[h.weekday - 1],
                          style: text.bodyMedium,
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('hourly-opens-$i'),
                          controller: h.opens,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(labelText: 'Opens'),
                        ),
                      ),
                      const SizedBox(width: Space.x2),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('hourly-closes-$i'),
                          controller: h.closes,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(
                            labelText: 'Closes',
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('hourly-hours-remove-$i'),
                        tooltip: 'Remove ${weekdayNames[h.weekday - 1]} hours',
                        onPressed: () => setState(() {
                          final gone = _hours.removeAt(i);
                          gone.opens.dispose();
                          gone.closes.dispose();
                        }),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              if (_errors['opening_hours'] case final problem?)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x1),
                  child: Text(
                    problem,
                    key: const Key('hourly-hours-error'),
                    style: text.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('hourly-hours-add'),
                  onPressed: _addHours,
                  icon: const Icon(Icons.add),
                  label: const Text('Add hours for a day'),
                ),
              ),
              const SizedBox(height: Space.x3),
              const SectionHeading('Days with other hours'),
              const SizedBox(height: Space.x2),
              if (_s.exceptions.isEmpty) Text('None.', style: text.bodyMedium),
              for (final e in _s.exceptions)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          formatDay(DateTime.tryParse('${e['date']}')),
                          e['closed'] == true
                              ? 'closed'
                              : '${e['opens']} to ${e['closes']}',
                          if (e['note'] != null) '${e['note']}',
                        ].join(' · '),
                        style: text.bodyMedium,
                      ),
                    ),
                    IconButton(
                      key: Key('hourly-exception-remove-${e['date']}'),
                      tooltip: 'Remove this day',
                      onPressed: () => setState(
                        () => _s = _s.copyWith(
                          exceptions: [
                            for (final x in _s.exceptions)
                              if (x['date'] != e['date']) x,
                          ],
                        ),
                      ),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('hourly-closed-add'),
                  onPressed: _addClosedDay,
                  icon: const Icon(Icons.event_busy_outlined),
                  label: const Text('Add a day it is closed'),
                ),
              ),
              const SizedBox(height: Space.x3),
              const SectionHeading('Rules'),
              const SizedBox(height: Space.x3),
              _field('cancellation_policy', 'Cancellation policy', lines: 3),
              _field(
                'free_cancellation_hours',
                'Free cancellation until (hours before)',
                digits: true,
              ),
              _field(
                'lead_time_hours',
                'Notice you need (hours)',
                digits: true,
              ),
              _field(
                'horizon_days',
                'How far ahead people can book (days)',
                digits: true,
              ),
              const SectionHeading('Taxes and fees'),
              const SizedBox(height: Space.x2),
              Text(
                _s.fees.isEmpty
                    ? 'None set.'
                    : [for (final f in _s.fees) '${f['label']}'].join(', '),
                key: const Key('hourly-fees'),
                style: text.bodyMedium,
              ),
              Text(
                'Taxes and fees are set on the website. What is set there '
                'is kept when you save here.',
                style: text.bodySmall?.copyWith(color: c.muted),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('hourly-fees-website'),
                  onPressed: () => AppScope.of(context).openLink(
                    Uri.parse(
                      '${AppConfig.webBaseUrl}/agent/listings/'
                      '${Uri.encodeComponent(widget.id)}',
                    ),
                  ),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Set taxes and fees on the website'),
                ),
              ),
              const SizedBox(height: Space.x3),
              FilledButton(
                key: const Key('hourly-save'),
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Saving…' : 'Save'),
              ),
              const SizedBox(height: Space.x6),
            ],
          );
        },
      ),
    );
  }
}
