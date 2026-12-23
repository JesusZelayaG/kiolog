import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:kiolog/core/theme/motion.dart';

/// Un valor en el tiempo, para [TrendLineChart].
typedef TrendPoint = ({DateTime date, double value});

/// Línea curva con área degradada debajo, por ejemplo el peso. Un punto por
/// registro, a la misma distancia, para que se lean como pasos. Tocar o
/// arrastrar sobre la línea muestra el valor y la fecha de cada punto.
class TrendLineChart extends StatelessWidget {
  const TrendLineChart({
    super.key,
    required this.points,
    required this.gradient,
    this.unit = '',
    this.decimals = 1,
    this.height = 150,
    this.format,
  });

  final List<TrendPoint> points;
  final LinearGradient gradient;
  final String unit;
  final int decimals;
  final double height;

  /// Cómo se escribe un valor (por ejemplo, con signo de dólar); por defecto,
  /// el número con [decimals] y [unit].
  final String Function(double value)? format;

  String _value(double v) => format?.call(v) ?? '${v.toStringAsFixed(decimals)}${unit.isEmpty ? '' : ' $unit'}';

  static String _day(DateTime d) => DateFormat('d MMM', 'es').format(d.toUtc());

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) return SizedBox(height: height);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ink = cs.onSurfaceVariant;
    final labelStyle = TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w600);

    final values = points.map((p) => p.value).toList();
    var low = values.reduce(math.min);
    var high = values.reduce(math.max);
    if (high - low < 1) {
      low -= 0.5;
      high += 0.5;
    }
    final range = high - low;
    final last = points.length - 1;
    final accent = gradient.colors.last;

    return Semantics(
      label: [for (final p in points) '${_day(p.date)}: ${_value(p.value)}'].join('. '),
      child: SizedBox(
        height: height,
        child: TweenAnimationBuilder<double>(
          // La línea sube desde abajo al aparecer.
          tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => LineChart(
            duration: Duration.zero,
            LineChartData(
              minX: 0,
              maxX: last.toDouble(),
              minY: low,
              maxY: high,
              clipData: const FlClipData.none(),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: range / 2,
                getDrawingHorizontalLine: (_) => FlLine(color: cs.surfaceContainerHigh, strokeWidth: 1),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    interval: range,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(format?.call(value) ?? value.toStringAsFixed(decimals), style: labelStyle),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 22,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final i = value.round();
                      if (value != i || (i != 0 && i != last)) return const SizedBox.shrink();
                      return SideTitleWidget(
                        meta: meta,
                        fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                        child: Text(_day(points[i].date), style: labelStyle),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => cs.inverseSurface,
                  tooltipBorderRadius: BorderRadius.circular(10),
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        _value(points[s.spotIndex].value),
                        TextStyle(color: cs.onInverseSurface, fontWeight: FontWeight.w800, fontSize: 13),
                        children: [
                          TextSpan(
                            text: '\n${_day(points[s.spotIndex].date)}',
                            style: TextStyle(
                              color: cs.onInverseSurface.withValues(alpha: 0.75),
                              fontWeight: FontWeight.w500,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                getTouchedSpotIndicator: (bar, indexes) => [
                  for (final _ in indexes)
                    TouchedSpotIndicatorData(
                      FlLine(color: accent.withValues(alpha: 0.5), strokeWidth: 1.5, dashArray: [4, 4]),
                      FlDotData(
                        getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                          radius: 6,
                          color: accent,
                          strokeWidth: 3,
                          strokeColor: cs.surfaceContainerLowest,
                        ),
                      ),
                    ),
                ],
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (var i = 0; i <= last; i++) FlSpot(i.toDouble(), low + (points[i].value - low) * t),
                  ],
                  isCurved: true,
                  curveSmoothness: 0.35,
                  preventCurveOverShooting: true,
                  gradient: gradient,
                  barWidth: 3,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                      radius: index == last ? 4.5 : 2.8,
                      color: accent,
                      strokeWidth: index == last ? 2.5 : 1.5,
                      strokeColor: cs.surfaceContainerLowest,
                    ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [accent.withValues(alpha: 0.28), accent.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
