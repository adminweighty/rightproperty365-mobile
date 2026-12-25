import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/brand.dart';

/// The public calendar of a short stay
/// (`GET /v1/listings/{slug}/availability`, today and the next 90 nights):
/// only whether each night is free, never why not.
class StayAvailability {
  const StayAvailability({
    this.minNights = 1,
    this.maxGuests,
    this.days = const [],
  });

  factory StayAvailability.fromJson(Map<String, dynamic> json) =>
      StayAvailability(
        minNights: (json['min_nights'] as num?)?.toInt() ?? 1,
        maxGuests: (json['max_guests'] as num?)?.toInt(),
        days: [
          for (final d in (json['days'] as List?) ?? const [])
            if (d is Map && DateTime.tryParse('${d['date']}') != null)
              (
                date: DateTime.parse('${d['date']}'),
                available: d['available'] == true,
              ),
        ],
      );

  final int minNights;
  final int? maxGuests;

  /// Calendar nights in the listing's own time zone, in order.
  final List<({DateTime date, bool available})> days;

  DateTime? get nextAvailable {
    for (final d in days) {
      if (d.available) return d.date;
    }
    return null;
  }

  int get freeNights => days.where((d) => d.available).length;
}

final _month = DateFormat('MMMM y');
final _day = DateFormat('EEEE d MMMM');

/// "Availability" on a short stay's page: the next three months as small
/// calendars, with the same facts in words. Shows nothing while loading or
/// when the calendar cannot be read. Nothing here reserves a night.
class StayAvailabilitySection extends StatefulWidget {
  const StayAvailabilitySection({super.key, required this.slug});

  final String slug;

  @override
  State<StayAvailabilitySection> createState() =>
      _StayAvailabilitySectionState();
}

class _StayAvailabilitySectionState extends State<StayAvailabilitySection> {
  StayAvailability? _calendar;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _read(AppScope.of(context).api);
  }

  Future<void> _read(ApiClient api) async {
    try {
      final calendar = StayAvailability.fromJson(
        (await api.get(
          '/v1/listings/${Uri.encodeComponent(widget.slug)}/availability',
        )).body,
      );
      if (mounted) setState(() => _calendar = calendar);
    } on ApiFailure {
      // The page stands without it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final calendar = _calendar;
    if (calendar == null || calendar.days.isEmpty) {
      return const SizedBox.shrink();
    }
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    final next = calendar.nextAvailable;
    final months = <DateTime, List<({DateTime date, bool available})>>{};
    for (final d in calendar.days) {
      months.putIfAbsent(DateTime(d.date.year, d.date.month), () => []).add(d);
    }
    return Column(
      key: const Key('stay-availability'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('Availability'),
        const SizedBox(height: Space.x3),
        Text(
          next == null
              ? 'No free nights in the next ${calendar.days.length} days.'
              : 'Next free night: ${_day.format(next)}. '
                    '${calendar.freeNights} of the next '
                    '${calendar.days.length} nights are free.',
          key: const Key('stay-availability-summary'),
          style: text.bodyLarge,
        ),
        Text(
          [
            'Minimum stay: ${calendar.minNights} '
                '${calendar.minNights == 1 ? 'night' : 'nights'}',
            if (calendar.maxGuests != null)
              'up to ${calendar.maxGuests} '
                  '${calendar.maxGuests == 1 ? 'guest' : 'guests'}',
          ].join(' · '),
          style: text.bodyMedium?.copyWith(color: c.muted),
        ),
        const SizedBox(height: Space.x3),
        for (final month in months.entries) ...[
          Text(_month.format(month.key), style: text.titleSmall),
          const SizedBox(height: Space.x1),
          // The grid is a picture of the list a screen reader hears below.
          ExcludeSemantics(child: _MonthGrid(month.key, month.value)),
          Semantics(
            label:
                '${_month.format(month.key)}: '
                '${_spoken(month.value)}',
            child: const SizedBox(height: Space.x3),
          ),
        ],
        Wrap(
          spacing: Space.x4,
          runSpacing: Space.x1,
          children: [
            _Legend(color: c.successSoft, label: 'Free'),
            _Legend(color: c.sunken, label: 'Not available', struck: true),
          ],
        ),
        const SizedBox(height: Space.x2),
        Text(
          'This calendar does not reserve anything. Send an enquiry to ask '
          'for your dates.',
          style: text.bodySmall?.copyWith(color: c.muted),
        ),
        const SizedBox(height: Space.x6),
      ],
    );
  }
}

/// "free 3 to 9 and 14 to 20", or "no free nights".
String _spoken(List<({DateTime date, bool available})> days) {
  final runs = <String>[];
  int? start;
  int? last;
  void close() {
    if (start != null) runs.add(start == last ? '$start' : '$start to $last');
    start = null;
  }

  for (final d in days) {
    if (d.available) {
      start ??= d.date.day;
      last = d.date.day;
    } else {
      close();
    }
  }
  close();
  return runs.isEmpty ? 'no free nights' : 'free ${runs.join(', ')}';
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.label,
    this.struck = false,
  });

  final Color color;
  final String label;
  final bool struck;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
        child: struck
            ? Center(
                child: Container(
                  height: 1.5,
                  width: 10,
                  color: context.colors.muted,
                ),
              )
            : null,
      ),
      const SizedBox(width: Space.x1),
      Flexible(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
  );
}

/// One month, Monday first. Free nights are tinted; the others are greyed
/// and struck through, so colour is never the only sign.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid(this.month, this.days);

  final DateTime month;
  final List<({DateTime date, bool available})> days;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final known = {for (final d in days) d.date.day: d.available};
    final lead = DateTime(month.year, month.month).weekday - 1;
    final length = DateTime(month.year, month.month + 1, 0).day;
    final cells = <Widget>[
      for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
        Center(
          child: Text(w, style: text.labelSmall?.copyWith(color: c.muted)),
        ),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var day = 1; day <= length; day++)
        Container(
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            color: switch (known[day]) {
              true => c.successSoft,
              false => c.sunken,
              null => null,
            },
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$day',
              style: text.bodySmall?.copyWith(
                color: known[day] == true ? c.ink : c.muted,
                fontWeight: known[day] == true ? FontWeight.w600 : null,
                decoration: known[day] == false
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.clamp(0, 420).toDouble();
        final cell = width / 7;
        return SizedBox(
          width: width,
          child: Wrap(
            children: [
              for (final w in cells)
                SizedBox(width: cell, height: cell.clamp(24, 44), child: w),
            ],
          ),
        );
      },
    );
  }
}
