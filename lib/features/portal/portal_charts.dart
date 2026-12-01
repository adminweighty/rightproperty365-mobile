import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';

/// What the portal dashboard is drawn with: figure cards, panels and the two
/// kinds of chart (one measure per day as columns; a comparison as ranked
/// bars). Every chart shows one measure in the brand colour, so none needs
/// a legend or a second scale, and every figure is also text: the number
/// beside its bar, a table under the columns.

final _count = NumberFormat.decimalPattern('en');
String formatCount(num value) => _count.format(value);

/// "25%" or "2.5%"; null stays null.
String? formatShare(double? rate) {
  if (rate == null) return null;
  final percent = rate * 100;
  return percent == percent.roundToDouble() || percent >= 10
      ? '${percent.round()}%'
      : '${percent.toStringAsFixed(1)}%';
}

/// A duration as people say it: "Under 1 min", "45 min", "3 h 5 min",
/// "2 days", "2.5 days".
String? formatDuration(double? minutes) {
  if (minutes == null || minutes.isNaN || minutes < 0) return null;
  final whole = minutes.round();
  if (whole < 1) return 'Under 1 min';
  if (whole < 60) return '$whole min';
  if (whole < 1440) {
    final rest = whole % 60;
    return rest == 0 ? '${whole ~/ 60} h' : '${whole ~/ 60} h $rest min';
  }
  final days = whole / 1440;
  final text = days == days.roundToDouble()
      ? '${days.round()}'
      : days.toStringAsFixed(1);
  return text == '1' ? '1 day' : '$text days';
}

/// One headline figure: what it is, the number, a line of context, an icon.
/// Opens its page when [onTap] is given.
class FigureCard extends StatelessWidget {
  const FigureCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.note,
    this.onTap,
  });

  final IconData icon;
  final String label;

  /// The figure as text; null reads "Not enough yet".
  final String? value;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final shown = value ?? 'Not enough yet';
    return Semantics(
      container: true,
      button: onTap != null,
      label: [label, shown, ?note].join('. '),
      excludeSemantics: true,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(Space.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: text.bodyMedium?.copyWith(color: c.muted),
                        ),
                      ),
                      const SizedBox(width: Space.x1),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.primarySoft,
                          borderRadius: BorderRadius.circular(Radii.sm),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(icon, size: 18, color: c.primaryInk),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.x2),
                  Text(
                    shown,
                    style: value == null
                        ? text.titleSmall?.copyWith(color: c.muted)
                        : text.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                  ),
                  if (note != null)
                    Text(
                      note!,
                      style: text.bodySmall?.copyWith(color: c.subtle),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Figure cards two across on a phone, three or four on a wider screen.
class FigureGrid extends StatelessWidget {
  const FigureGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 900
          ? 4
          : box.maxWidth >= 600
          ? 3
          : 2;
      final width = (box.maxWidth - Space.x3 * (columns - 1)) / columns;
      return Wrap(
        spacing: Space.x3,
        runSpacing: Space.x3,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// A card with a heading, a line of introduction, a link to the full page
/// and its chart.
class ChartPanel extends StatelessWidget {
  const ChartPanel({
    super.key,
    required this.title,
    this.intro,
    this.linkLabel,
    this.onLink,
    required this.child,
  });

  final String title;
  final String? intro;
  final String? linkLabel;
  final VoidCallback? onLink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        side: BorderSide(color: c.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            if (intro != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.x1),
                child: Text(
                  intro!,
                  style: text.bodyMedium?.copyWith(color: c.muted),
                ),
              ),
            child,
            if (onLink != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onLink,
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(linkLabel ?? 'Full report'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One bar of a comparison.
typedef BarItem = ({String key, String label, int value, String? note});

/// Ranked horizontal bars against the largest value: the label and the
/// number are text; the bar only shows the size.
class RankedBars extends StatelessWidget {
  const RankedBars({super.key, required this.items});

  final List<BarItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final most = items.fold<int>(1, (m, i) => math.max(m, i.value));
    return Padding(
      padding: const EdgeInsets.only(top: Space.x4),
      child: Column(
        children: [
          for (final item in items)
            Semantics(
              key: Key('bar-${item.key}'),
              container: true,
              label: [
                item.label,
                formatCount(item.value),
                ?item.note,
              ].join(', '),
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: Space.x3,
                      children: [
                        Text(
                          item.label,
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text.rich(
                          TextSpan(
                            text: formatCount(item.value),
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            children: [
                              if (item.note != null)
                                TextSpan(
                                  text: '  ${item.note}',
                                  style: text.bodySmall?.copyWith(
                                    color: c.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.x1),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.full),
                      child: SizedBox(
                        height: 12,
                        child: ColoredBox(
                          color: c.sunken,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: item.value <= 0
                                  ? 0
                                  : math.max(0.02, item.value / most),
                              heightFactor: 1,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: c.primary,
                                  borderRadius: BorderRadius.circular(
                                    Radii.full,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One day's figure.
typedef DayValue = ({DateTime date, int value});

/// Every day from [from] to [to] (calendar days), with the figures of
/// [days] and nought for the days missing from the report.
List<DayValue> fillDays(List<DayValue> days, DateTime from, DateTime to) {
  String keyOf(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
  final byDay = {for (final d in days) keyOf(d.date): d.value};
  final out = <DayValue>[];
  var day = DateTime.utc(from.year, from.month, from.day);
  final last = DateTime.utc(to.year, to.month, to.day);
  while (!day.isAfter(last) && out.length < 400) {
    out.add((date: day, value: byDay[keyOf(day)] ?? 0));
    day = day.add(const Duration(days: 1));
  }
  return out;
}

/// The smallest round number at or above [most] (1, 2 or 5 times a power
/// of ten), so the scale reads in whole steps.
int niceMax(int most) {
  if (most <= 1) return 1;
  var step = 1;
  while (true) {
    for (final m in const [1, 2, 5]) {
      if (m * step >= most) return m * step;
    }
    step *= 10;
  }
}

/// One measure per day as columns: the total large above the plot, the day
/// touched read out, and every figure in a table under it.
class DailyColumns extends StatefulWidget {
  const DailyColumns({
    super.key,
    required this.title,
    required this.days,
    required this.one,
    required this.many,
    this.linkLabel,
    this.onLink,
  });

  final String title;
  final List<DayValue> days;

  /// The measure's noun: "listing view", "listing views".
  final String one;
  final String many;
  final String? linkLabel;
  final VoidCallback? onLink;

  @override
  State<DailyColumns> createState() => _DailyColumnsState();
}

class _DailyColumnsState extends State<DailyColumns> {
  int? _touched;

  static final _short = DateFormat('d MMM');
  static final _long = DateFormat('EEE d MMMM');

  String _word(int n) => n == 1 ? widget.one : widget.many;

  String get _summary {
    final days = widget.days;
    final total = days.fold<int>(0, (s, d) => s + d.value);
    if (total == 0) return 'No ${widget.many} in these ${days.length} days.';
    final busiest = days.reduce((a, b) => b.value > a.value ? b : a);
    return '${formatCount(total)} ${_word(total)} in ${days.length} days, '
        'from ${_short.format(days.first.date)} to '
        '${_short.format(days.last.date)}. The busiest day was '
        '${_long.format(busiest.date)} with ${formatCount(busiest.value)}.';
  }

  void _touch(Offset at, double width) {
    final n = widget.days.length;
    if (n == 0 || width <= 0) return;
    final index = (at.dx / width * n).floor().clamp(0, n - 1);
    if (index != _touched) setState(() => _touched = index);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final days = widget.days;
    final total = days.fold<int>(0, (s, d) => s + d.value);
    final touched = _touched == null ? null : days[_touched!];
    final top = niceMax(days.fold<int>(0, (m, d) => math.max(m, d.value)));
    final scaler = MediaQuery.textScalerOf(context);
    final labelStyle = text.bodySmall!.copyWith(color: c.muted);
    final axis = scaler.scale(labelStyle.fontSize!) * 3 + Space.x2;
    final dayLabels = days.length <= 3
        ? [for (var i = 0; i < days.length; i++) i]
        : [0, (days.length - 1) ~/ 2, days.length - 1];

    return ChartPanel(
      title: widget.title,
      linkLabel: widget.linkLabel,
      onLink: widget.onLink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.x2),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.x2,
            children: [
              Text(
                formatCount(total),
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${_word(total)} in ${days.length} '
                '${days.length == 1 ? 'day' : 'days'}',
                style: text.bodyMedium?.copyWith(color: c.muted),
              ),
            ],
          ),
          const SizedBox(height: Space.x2),
          // The day under the finger, read out (and announced).
          Semantics(
            liveRegion: true,
            child: Text(
              touched == null
                  ? 'Touch a column to read its day.'
                  : '${_long.format(touched.date)}: '
                        '${formatCount(touched.value)} ${_word(touched.value)}',
              key: const Key('chart-readout'),
              style: text.bodyMedium?.copyWith(
                color: touched == null ? c.subtle : c.primaryInk,
                fontWeight: touched == null ? null : FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: Space.x2),
          Semantics(
            container: true,
            label: _summary,
            excludeSemantics: true,
            child: SizedBox(
              height: 180,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The scale: nought, half and the top.
                  SizedBox(
                    width: axis,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final tick in [top, top / 2, 0])
                            Text(
                              formatCount(tick),
                              style: labelStyle,
                              maxLines: 1,
                              textScaler: TextScaler.linear(
                                math.min(scaler.scale(1), 1.5),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.x1),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => GestureDetector(
                        key: const Key('chart-columns'),
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => _touch(d.localPosition, box.maxWidth),
                        onHorizontalDragUpdate: (d) =>
                            _touch(d.localPosition, box.maxWidth),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: CustomPaint(
                                painter: _ColumnsPainter(
                                  values: [for (final d in days) d.value],
                                  top: top,
                                  touched: _touched,
                                  bar: c.primary,
                                  line: c.line,
                                  baseline: c.lineStrong,
                                ),
                              ),
                            ),
                            SizedBox(
                              height: 24,
                              child: Stack(
                                children: [
                                  for (final i in dayLabels)
                                    Align(
                                      alignment: Alignment(
                                        days.length == 1
                                            ? 0
                                            : -1 + 2 * i / (days.length - 1),
                                        1,
                                      ),
                                      child: Text(
                                        _short.format(days[i].date),
                                        style: labelStyle,
                                        maxLines: 1,
                                        textScaler: TextScaler.linear(
                                          math.min(scaler.scale(1), 1.3),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: Key('table-${widget.title}'),
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Show the figures as a table',
                style: text.bodyMedium?.copyWith(
                  color: c.primaryInk,
                  fontWeight: FontWeight.w500,
                ),
              ),
              children: [
                for (final d in days)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.x1),
                    child: Row(
                      children: [
                        Expanded(child: Text(_long.format(d.date))),
                        Text(formatCount(d.value)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ColumnsPainter extends CustomPainter {
  _ColumnsPainter({
    required this.values,
    required this.top,
    required this.touched,
    required this.bar,
    required this.line,
    required this.baseline,
  });

  final List<int> values;
  final int top;
  final int? touched;
  final Color bar;
  final Color line;
  final Color baseline;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (final f in const [0.0, 0.5]) {
      final y = size.height * f;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final n = values.length;
    if (n > 0) {
      final slot = size.width / n;
      final gap = n > 20 ? 2.0 : 6.0;
      final width = math.max(1.0, slot - gap);
      for (var i = 0; i < n; i++) {
        final h = top == 0 ? 0.0 : size.height * values[i] / top;
        if (h <= 0) continue;
        final rect = Rect.fromLTWH(
          i * slot + (slot - width) / 2,
          size.height - h,
          width,
          h,
        );
        final r = Radius.circular(math.min(4, width / 2));
        canvas.drawRRect(
          RRect.fromRectAndCorners(rect, topLeft: r, topRight: r),
          Paint()
            ..color = touched == null || touched == i
                ? bar
                : bar.withValues(alpha: 0.45),
        );
      }
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = baseline
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_ColumnsPainter old) =>
      old.values != values || old.top != top || old.touched != touched;
}

/// Words for a tab with nothing to show yet.
class TabEmpty extends StatelessWidget {
  const TabEmpty({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.x6),
        child: Column(
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: Space.x1),
            Text(
              body,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: c.muted),
            ),
          ],
        ),
      ),
    );
  }
}
