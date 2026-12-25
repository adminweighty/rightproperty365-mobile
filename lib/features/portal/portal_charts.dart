import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';

/// What the portal dashboard is drawn with: raised, colourful cards and a
/// variety of charts (extruded columns, an area trend, donuts, gauges, a
/// funnel and ranked bars). Colour and depth make it lively, but colour is
/// never the only carrier: every figure is also text (a legend with the
/// number and share, the number beside a bar, a table under a trend).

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

// ---- Colour and depth ----------------------------------------------------------------

/// The chart hues: the brand indigo first, then hues far enough apart to
/// tell apart, each at least 3:1 against white.
abstract final class ChartHues {
  static const indigo = Color(0xFF4A2FE0);
  static const teal = Color(0xFF0E9F86);
  static const amber = Color(0xFFC77700);
  static const coral = Color(0xFFE0475A);
  static const sky = Color(0xFF1C7ED6);
  static const violet = Color(0xFF9C36B5);
  static const slate = Color(0xFF626B7E);

  static const series = [indigo, teal, amber, coral, sky, violet, slate];

  static Color at(int i) => series[i % series.length];

  /// A lighter tint for the lit side of a gradient.
  static Color light(Color hue) => Color.lerp(hue, Colors.white, 0.35)!;

  /// A darker shade for the side of an extruded shape.
  static Color dark(Color hue) => Color.lerp(hue, Colors.black, 0.3)!;

  static LinearGradient gradient(Color hue, {bool vertical = false}) =>
      LinearGradient(
        begin: vertical ? Alignment.topCenter : Alignment.centerLeft,
        end: vertical ? Alignment.bottomCenter : Alignment.centerRight,
        colors: [light(hue), hue],
      );
}

/// Two layered shadows: a wide soft one and a tight one, so a card seems to
/// float above the page.
List<BoxShadow> raised(BuildContext context, {Color? tint, double lift = 1}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final base = tint ?? Colors.black;
  return [
    BoxShadow(
      color: base.withValues(alpha: dark ? 0.45 : 0.10 * lift),
      blurRadius: 24 * lift,
      offset: Offset(0, 10 * lift),
    ),
    BoxShadow(
      color: base.withValues(alpha: dark ? 0.3 : 0.06),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
  ];
}

/// A raised card with an optional tint washing in from the top-left corner.
class DepthCard extends StatelessWidget {
  const DepthCard({
    super.key,
    required this.child,
    this.tint,
    this.onTap,
    this.padding = const EdgeInsets.all(Space.x4),
    this.radius = Radii.xl,
  });

  final Widget child;
  final Color? tint;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: raised(context),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tint == null
                ? c.surface
                : Color.alphaBlend(tint!.withValues(alpha: 0.10), c.surface),
            c.surface,
          ],
          stops: const [0, 0.6],
        ),
        border: Border.all(color: c.line.withValues(alpha: 0.6)),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// An icon on a raised, glossy chip of [hue].
class HueChip extends StatelessWidget {
  const HueChip(this.icon, this.hue, {super.key, this.size = 18});

  final IconData icon;
  final Color hue;
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [ChartHues.light(hue), hue],
      ),
      borderRadius: BorderRadius.circular(Radii.md),
      boxShadow: [
        BoxShadow(
          color: hue.withValues(alpha: 0.4),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Padding(
      padding: EdgeInsets.all(size * 0.45),
      child: Icon(icon, size: size, color: Colors.white),
    ),
  );
}

// ---- Figure cards ----------------------------------------------------------------------

/// One headline figure: what it is, the number, a line of context, and an
/// icon on a chip of its own hue. Opens its page when [onTap] is given.
class FigureCard extends StatelessWidget {
  const FigureCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.note,
    this.onTap,
    this.hue = ChartHues.indigo,
  });

  final IconData icon;
  final String label;

  /// The figure as text; null reads "Not enough yet".
  final String? value;
  final String? note;
  final VoidCallback? onTap;
  final Color hue;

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
      child: DepthCard(
        tint: hue,
        onTap: onTap,
        radius: Radii.lg,
        padding: const EdgeInsets.all(Space.x3),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HueChip(icon, hue, size: 16),
                  const Spacer(),
                  if (onTap != null)
                    Icon(Icons.north_east, size: 16, color: c.subtle),
                ],
              ),
              const SizedBox(height: Space.x3),
              Text(
                shown,
                style: value == null
                    ? text.titleSmall?.copyWith(color: c.muted)
                    : text.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
              ),
              Text(
                label,
                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    note!,
                    style: text.bodySmall?.copyWith(color: c.subtle),
                  ),
                ),
              const SizedBox(height: Space.x2),
              // An accent stripe in the card's hue.
              Container(
                height: 4,
                width: 36,
                decoration: BoxDecoration(
                  gradient: ChartHues.gradient(hue),
                  borderRadius: BorderRadius.circular(Radii.full),
                ),
              ),
            ],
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

// ---- Panels ----------------------------------------------------------------------------

/// A raised card with a heading (and its icon), a line of introduction, a
/// link to the full page and its chart.
class ChartPanel extends StatelessWidget {
  const ChartPanel({
    super.key,
    required this.title,
    this.intro,
    this.linkLabel,
    this.onLink,
    this.icon,
    this.hue = ChartHues.indigo,
    required this.child,
  });

  final String title;
  final String? intro;
  final String? linkLabel;
  final VoidCallback? onLink;
  final IconData? icon;
  final Color hue;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return DepthCard(
      tint: hue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                HueChip(icon!, hue, size: 16),
                const SizedBox(width: Space.x3),
              ],
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (intro != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.x2),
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
    );
  }
}

// ---- Ranked bars -------------------------------------------------------------------------

/// One item of a comparison.
typedef BarItem = ({String key, String label, int value, String? note});

/// Ranked horizontal bars against the largest value, each in its own hue
/// (or all in [hue]) with a glossy gradient: the label and the number are
/// text; the bar only shows the size.
class RankedBars extends StatelessWidget {
  const RankedBars({super.key, required this.items, this.hue});

  final List<BarItem> items;

  /// One hue for every bar; null gives each bar its own.
  final Color? hue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final most = items.fold<int>(1, (m, i) => math.max(m, i.value));
    return Padding(
      padding: const EdgeInsets.only(top: Space.x4),
      child: Column(
        children: [
          for (final (i, item) in items.indexed)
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
                              fontWeight: FontWeight.w800,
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
                    _GlossBar(
                      fraction: item.value <= 0
                          ? 0
                          : math.max(0.03, item.value / most),
                      hue: hue ?? ChartHues.at(i),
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

class _GlossBar extends StatelessWidget {
  const _GlossBar({required this.fraction, required this.hue});

  final double fraction;
  final Color hue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 14,
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(Radii.full),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: fraction,
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: ChartHues.gradient(hue),
            borderRadius: BorderRadius.circular(Radii.full),
            boxShadow: [
              BoxShadow(
                color: hue.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          // A highlight along the top edge, for a rounded, glossy look.
          child: Align(
            alignment: Alignment.topCenter,
            child: FractionallySizedBox(
              heightFactor: 0.4,
              widthFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(Radii.full),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---- Donut ------------------------------------------------------------------------------

/// Parts of a whole as a raised donut with the total in the middle, and a
/// legend that gives every part's number and share as text.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.items,
    required this.centreLabel,
    this.hues,
  });

  final List<BarItem> items;

  /// Under the total in the middle: "views", "requests".
  final String centreLabel;

  /// A hue per item; the chart hues in turn when null.
  final List<Color>? hues;

  Color _hue(int i) =>
      hues != null && i < hues!.length ? hues![i] : ChartHues.at(i);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final total = items.fold<int>(0, (s, i) => s + i.value);
    return Padding(
      padding: const EdgeInsets.only(top: Space.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Center(
              child: SizedBox(
                width: 190,
                height: 196,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _DonutPainter(
                          values: [for (final i in items) i.value],
                          hues: [
                            for (var i = 0; i < items.length; i++) _hue(i),
                          ],
                          track: c.sunken,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            child: Text(
                              formatCount(total),
                              style: text.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            centreLabel,
                            style: text.bodySmall?.copyWith(color: c.muted),
                            textScaler: TextScaler.linear(
                              math.min(
                                MediaQuery.textScalerOf(context).scale(1),
                                1.3,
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
          const SizedBox(height: Space.x3),
          for (final (i, item) in items.indexed)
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
                padding: const EdgeInsets.symmetric(vertical: Space.x1),
                child: Row(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        gradient: ChartHues.gradient(_hue(i), vertical: true),
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: [
                          BoxShadow(
                            color: _hue(i).withValues(alpha: 0.4),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.x3),
                    Expanded(child: Text(item.label, style: text.bodyMedium)),
                    const SizedBox(width: Space.x2),
                    Text(
                      formatCount(item.value),
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (item.note != null)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.x2),
                        child: Text(
                          item.note!,
                          style: text.bodySmall?.copyWith(color: c.muted),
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

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.values,
    required this.hues,
    required this.track,
  });

  final List<int> values;
  final List<Color> hues;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const thickness = 26.0;
    const extrude = 6.0;
    final side = math.min(size.width, size.height - extrude);
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, side / 2),
      radius: side / 2 - thickness / 2,
    );
    final total = values.fold<int>(0, (s, v) => s + v);
    Paint ring(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..color = color;

    // A soft shadow on the "floor" under the ring.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, side - 2),
        width: side * 0.8,
        height: 14,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    if (total == 0) {
      canvas.drawArc(rect, 0, math.pi * 2, false, ring(track));
      return;
    }
    const gap = 0.035;
    final parts = [
      for (var i = 0; i < values.length; i++)
        if (values[i] > 0) i,
    ];
    final spacing = parts.length > 1 ? gap : 0.0;
    // The extruded edge first, a few pixels down, in the darker shade.
    for (final pass in const [1, 0]) {
      var start = -math.pi / 2;
      for (final i in parts) {
        final sweep = math.pi * 2 * values[i] / total;
        final arc = rect.shift(Offset(0, extrude * pass));
        final paint = ring(pass == 1 ? ChartHues.dark(hues[i]) : hues[i]);
        if (pass == 0) {
          paint.shader = SweepGradient(
            startAngle: start,
            endAngle: start + sweep,
            colors: [ChartHues.light(hues[i]), hues[i]],
            transform: const GradientRotation(0),
          ).createShader(rect);
        }
        canvas.drawArc(
          arc,
          start + spacing / 2,
          math.max(0.001, sweep - spacing),
          false,
          paint,
        );
        start += sweep;
      }
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.values != values || old.hues != hues || old.track != track;
}

// ---- Gauge ------------------------------------------------------------------------------

/// A share as a raised ring gauge, the figure written in the middle.
class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.fraction,
    required this.label,
    required this.hue,
    this.value,
  });

  /// From 0 to 1; null when there is nothing to measure.
  final double? fraction;
  final String label;
  final Color hue;

  /// The text in the middle; the share when null.
  final String? value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final shown = value ?? formatShare(fraction) ?? 'Not yet';
    return Semantics(
      container: true,
      label: '$label: $shown',
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GaugePainter(
                      fraction: (fraction ?? 0).clamp(0, 1).toDouble(),
                      hue: hue,
                      track: c.sunken,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: FittedBox(
                    child: Text(
                      shown,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: fraction == null ? c.muted : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.x2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.hue,
    required this.track,
  });

  final double fraction;
  final Color hue;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const thickness = 12.0;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - thickness,
    );
    Paint arc(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = thickness
      ..color = color;
    canvas.drawArc(rect, start, sweep, false, arc(track));
    if (fraction <= 0) return;
    // A coloured glow under the arc, then the arc itself with a gradient.
    canvas.drawArc(
      rect.shift(const Offset(0, 3)),
      start,
      sweep * fraction,
      false,
      arc(hue.withValues(alpha: 0.35))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawArc(
      rect,
      start,
      sweep * fraction,
      false,
      arc(hue)
        ..shader = SweepGradient(
          startAngle: start,
          endAngle: start + sweep,
          colors: [ChartHues.light(hue), hue, ChartHues.dark(hue)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.fraction != fraction || old.hue != hue || old.track != track;
}

/// Gauges side by side, wrapping on a narrow screen.
class GaugeRow extends StatelessWidget {
  const GaugeRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.x4),
    child: Wrap(
      alignment: WrapAlignment.spaceEvenly,
      spacing: Space.x4,
      runSpacing: Space.x4,
      children: [for (final g in children) SizedBox(width: 128, child: g)],
    ),
  );
}

// ---- Funnel -----------------------------------------------------------------------------

/// Steps of a funnel as stacked, extruded layers narrowing with each step,
/// each step's name, number and share written above its layer.
class FunnelChart extends StatelessWidget {
  const FunnelChart({super.key, required this.steps});

  final List<BarItem> steps;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final first = steps.isEmpty ? 1 : math.max(1, steps.first.value);
    final hues = const [
      ChartHues.indigo,
      ChartHues.violet,
      ChartHues.sky,
      ChartHues.teal,
      ChartHues.amber,
      ChartHues.coral,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: Space.x4),
      child: Column(
        children: [
          for (final (i, step) in steps.indexed)
            Semantics(
              key: Key('bar-${step.key}'),
              container: true,
              label: [
                step.label,
                formatCount(step.value),
                ?step.note,
              ].join(', '),
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.x2),
                child: Column(
                  children: [
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: Space.x2,
                      children: [
                        Text(
                          step.label,
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          formatCount(step.value),
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (step.note != null)
                          Text(
                            step.note!,
                            style: text.bodySmall?.copyWith(color: c.muted),
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.x1),
                    SizedBox(
                      height: 34,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _FunnelLayerPainter(
                          top: _width(
                            i == 0 ? first : steps[i - 1].value,
                            first,
                          ),
                          bottom: _width(step.value, first),
                          hue: hues[i % hues.length],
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

  /// A layer never narrows to nothing, so a step at nought still shows.
  static double _width(int value, int first) =>
      0.18 + 0.82 * (value / first).clamp(0, 1);
}

class _FunnelLayerPainter extends CustomPainter {
  _FunnelLayerPainter({
    required this.top,
    required this.bottom,
    required this.hue,
  });

  final double top;
  final double bottom;
  final Color hue;

  @override
  void paint(Canvas canvas, Size size) {
    const lip = 6.0;
    final h = size.height - lip;
    final cx = size.width / 2;
    Path layer(double dy) => Path()
      ..moveTo(cx - size.width * top / 2, dy)
      ..lineTo(cx + size.width * top / 2, dy)
      ..lineTo(cx + size.width * bottom / 2, dy + h)
      ..lineTo(cx - size.width * bottom / 2, dy + h)
      ..close();
    // The extruded lip under the layer, then the lit face.
    canvas.drawPath(layer(lip), Paint()..color = ChartHues.dark(hue));
    canvas.drawPath(
      layer(0),
      Paint()
        ..shader = LinearGradient(
          colors: [ChartHues.light(hue), hue, ChartHues.light(hue)],
          stops: const [0, 0.5, 1],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_FunnelLayerPainter old) =>
      old.top != top || old.bottom != bottom || old.hue != hue;
}

// ---- One measure per day ------------------------------------------------------------------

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

/// How a per-day measure is drawn.
enum DayStyle {
  /// Extruded 3D columns.
  columns,

  /// A smooth line over a gradient area.
  area,
}

/// One measure per day, as extruded columns or an area trend: the total
/// large above the plot, the day touched read out, and every figure in a
/// table under it.
class DailyColumns extends StatefulWidget {
  const DailyColumns({
    super.key,
    required this.title,
    required this.days,
    required this.one,
    required this.many,
    this.linkLabel,
    this.onLink,
    this.style = DayStyle.columns,
    this.hue = ChartHues.indigo,
    this.icon,
  });

  final String title;
  final List<DayValue> days;

  /// The measure's noun: "listing view", "listing views".
  final String one;
  final String many;
  final String? linkLabel;
  final VoidCallback? onLink;
  final DayStyle style;
  final Color hue;
  final IconData? icon;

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
    final hue = widget.hue;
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
      icon: widget.icon,
      hue: hue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.x3),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.x2,
            children: [
              ShaderMask(
                shaderCallback: (r) => LinearGradient(
                  colors: Theme.of(context).brightness == Brightness.dark
                      ? [
                          ChartHues.light(ChartHues.light(hue)),
                          ChartHues.light(hue),
                        ]
                      : [ChartHues.dark(hue), hue],
                ).createShader(r),
                child: Text(
                  formatCount(total),
                  style: text.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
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
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x3,
                vertical: Space.x2,
              ),
              decoration: BoxDecoration(
                color: touched == null ? c.sunken : hue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Text(
                touched == null
                    ? 'Touch the chart to read a day.'
                    : '${_long.format(touched.date)}: '
                          '${formatCount(touched.value)} ${_word(touched.value)}',
                key: const Key('chart-readout'),
                style: text.bodyMedium?.copyWith(
                  color: touched == null ? c.subtle : c.ink,
                  fontWeight: touched == null ? null : FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.x3),
          Semantics(
            container: true,
            label: _summary,
            excludeSemantics: true,
            child: SizedBox(
              height: 190,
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
                                painter: widget.style == DayStyle.columns
                                    ? _Columns3DPainter(
                                        values: [for (final d in days) d.value],
                                        top: top,
                                        touched: _touched,
                                        hue: hue,
                                        line: c.line,
                                      )
                                    : _AreaPainter(
                                        values: [for (final d in days) d.value],
                                        top: top,
                                        touched: _touched,
                                        hue: hue,
                                        line: c.line,
                                        surface: c.surface,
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

void _grid(Canvas canvas, Size size, Color line) {
  final grid = Paint()
    ..color = line
    ..strokeWidth = 1;
  for (final f in const [0.0, 0.5]) {
    final y = size.height * f;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, size.width), y),
        grid,
      );
    }
  }
  canvas.drawLine(
    Offset(0, size.height),
    Offset(size.width, size.height),
    grid..strokeWidth = 1.5,
  );
}

/// Columns with a lit front, a lighter top and a darker side, as if
/// standing out of the page.
class _Columns3DPainter extends CustomPainter {
  _Columns3DPainter({
    required this.values,
    required this.top,
    required this.touched,
    required this.hue,
    required this.line,
  });

  final List<int> values;
  final int top;
  final int? touched;
  final Color hue;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    _grid(canvas, size, line);
    final n = values.length;
    if (n == 0) return;
    final slot = size.width / n;
    final depth = math.min(6.0, slot * 0.3);
    final width = math.max(2.0, slot - depth - (n > 20 ? 2 : 6));
    for (var i = 0; i < n; i++) {
      final h = top == 0 ? 0.0 : (size.height - depth) * values[i] / top;
      if (h <= 0) continue;
      final faded = touched != null && touched != i;
      Color tone(Color c) => faded ? c.withValues(alpha: 0.35) : c;
      final x = i * slot + (slot - width - depth) / 2;
      final y = size.height - h;
      final front = Rect.fromLTWH(x, y, width, h);
      // The side face, receding up and to the right.
      canvas.drawPath(
        Path()
          ..moveTo(x + width, y)
          ..lineTo(x + width + depth, y - depth)
          ..lineTo(x + width + depth, size.height - depth)
          ..lineTo(x + width, size.height)
          ..close(),
        Paint()..color = tone(ChartHues.dark(hue)),
      );
      // The top face.
      canvas.drawPath(
        Path()
          ..moveTo(x, y)
          ..lineTo(x + depth, y - depth)
          ..lineTo(x + width + depth, y - depth)
          ..lineTo(x + width, y)
          ..close(),
        Paint()..color = tone(ChartHues.light(ChartHues.light(hue))),
      );
      // The lit front.
      canvas.drawRect(
        front,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tone(ChartHues.light(hue)), tone(hue)],
          ).createShader(front),
      );
      if (touched == i) {
        canvas.drawRect(
          front.inflate(1.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = ChartHues.dark(hue),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Columns3DPainter old) =>
      old.values != values ||
      old.top != top ||
      old.touched != touched ||
      old.hue != hue;
}

/// A smooth line over an area fading to nothing, the touched day marked.
class _AreaPainter extends CustomPainter {
  _AreaPainter({
    required this.values,
    required this.top,
    required this.touched,
    required this.hue,
    required this.line,
    required this.surface,
  });

  final List<int> values;
  final int top;
  final int? touched;
  final Color hue;
  final Color line;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    _grid(canvas, size, line);
    final n = values.length;
    if (n == 0) return;
    final slot = size.width / n;
    Offset at(int i) => Offset(
      i * slot + slot / 2,
      size.height - (top == 0 ? 0 : size.height * 0.95 * values[i] / top),
    );
    final curve = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < n; i++) {
      final a = at(i - 1);
      final b = at(i);
      final mid = (a.dx + b.dx) / 2;
      curve.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final area = Path.from(curve)
      ..lineTo(at(n - 1).dx, size.height)
      ..lineTo(at(0).dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [hue.withValues(alpha: 0.40), hue.withValues(alpha: 0.02)],
        ).createShader(Offset.zero & size),
    );
    // A glow under the line, then the line.
    canvas.drawPath(
      curve.shift(const Offset(0, 4)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = hue.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(colors: [ChartHues.light(hue), hue])
            .createShader(Offset.zero & size),
    );
    if (touched case final i?) {
      final p = at(i);
      canvas.drawLine(
        Offset(p.dx, 0),
        Offset(p.dx, size.height),
        Paint()
          ..color = hue.withValues(alpha: 0.4)
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(p, 8, Paint()..color = hue.withValues(alpha: 0.25));
      canvas.drawCircle(p, 5.5, Paint()..color = surface);
      canvas.drawCircle(p, 3.5, Paint()..color = hue);
    }
  }

  @override
  bool shouldRepaint(_AreaPainter old) =>
      old.values != values ||
      old.top != top ||
      old.touched != touched ||
      old.hue != hue;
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
    return DepthCard(
      padding: const EdgeInsets.all(Space.x6),
      child: Column(
        children: [
          HueChip(Icons.insights_outlined, ChartHues.indigo, size: 22),
          const SizedBox(height: Space.x3),
          Text(
            title,
            textAlign: TextAlign.center,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: Space.x1),
          Text(
            body,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: c.muted),
          ),
        ],
      ),
    );
  }
}
