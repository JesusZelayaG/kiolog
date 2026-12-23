import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kiolog/core/domain/app_module.dart';
import 'package:kiolog/core/modules/cubit/modules_cubit.dart';
import 'package:kiolog/core/theme/motion.dart';
import 'package:kiolog/shared/widgets/vitality_card.dart';

import '../bloc/progress_overview_cubit.dart';
import 'plan_progress_card.dart';

// Checked with the dataviz palette validator: passes CVD and contrast on cream.
// Verde y naranja: se distinguen también por luminosidad. En oscuro, más claros.
const _seriesLight = [Color(0xFF00785A), Color(0xFFD97B1E)];
const _seriesDark = [Color(0xFF5FB98A), Color(0xFFF0A14A)];

List<Color> _seriesColors(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? _seriesDark : _seriesLight;
const _chartHeight = 150.0;
const _labelHeight = 20.0;
const _maxBarWidth = 26.0;
const _barRadius = Radius.circular(8);
const _dimmedAlpha = 0.45;
const _sleepGoalHours = 8.0;
const _nutritionGoalPercent = 100.0;

String _number(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);

/// Gráficas de todos los módulos activos en la pestaña Progreso.
class ProgressCharts extends StatelessWidget {
  const ProgressCharts({super.key});

  @override
  Widget build(BuildContext context) {
    final modules = context.watch<ModulesCubit>().state;
    return BlocBuilder<ProgressOverviewCubit, ProgressOverviewState>(
      builder: (context, state) {
        if (state.status == OverviewStatus.loading) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (state.status == OverviewStatus.failure) {
          return const VitalityCard(
            child: Text('No se pudieron cargar las gráficas.'),
          );
        }
        return Column(
          children: [
            if (modules.isEnabled(AppModule.nutrition))
              for (final progress in state.plans)
                _ChartSection(child: PlanProgressCard(progress: progress)),
            if (modules.isEnabled(AppModule.exercise))
              _ChartSection(
                child: BarChartCard(
                  title: 'Ejercicio por semana',
                  caption: 'Días entrenados, últimas 8 semanas',
                  bars: state.exercise,
                  seriesNames: const ['Rutina', 'Cardio'],
                  unit: ' días',
                  describe: (bar) =>
                      'Semana del ${bar.label}: ${_number(bar.values[0])} de rutina, '
                      '${_number(bar.values[1])} de cardio',
                ),
              ),
            if (modules.isEnabled(AppModule.nutrition))
              _ChartSection(
                child: BarChartCard(
                  title: 'Comidas cumplidas',
                  caption: 'Porcentaje por semana del plan actual',
                  bars: state.nutrition,
                  goal: _nutritionGoalPercent,
                  goalLabel: 'Meta 100 %',
                  unit: ' %',
                  describe: (bar) =>
                      'Semana del ${bar.label}: ${bar.total.toStringAsFixed(0)} %',
                ),
              ),
            if (modules.isEnabled(AppModule.water))
              _ChartSection(
                child: BarChartCard(
                  title: 'Agua',
                  caption: 'Litros por día, últimos 7 días',
                  bars: state.water,
                  goal: state.waterGoalLiters,
                  goalLabel: state.waterGoalLiters == null
                      ? null
                      : 'Meta ${_number(state.waterGoalLiters!)} L',
                  unit: ' L',
                  describe: (bar) => '${bar.label}: ${_number(bar.total)} L',
                ),
              ),
            _ChartSection(
              child: BarChartCard(
                title: 'Sueño',
                caption: 'Horas por día, últimos 7 días',
                bars: state.sleep,
                goal: _sleepGoalHours,
                goalLabel: 'Meta 8 h',
                unit: ' h',
                describe: (bar) => '${bar.label}: ${_number(bar.total)} h',
              ),
            ),
            if (state.waist.length >= 2)
              _ChartSection(
                child: BarChartCard(
                  title: 'Cintura',
                  caption: 'Centímetros por consulta',
                  bars: state.waist,
                  unit: ' cm',
                  describe: (bar) => '${bar.label}: ${_number(bar.total)} cm',
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ChartSection extends StatelessWidget {
  const _ChartSection({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.only(bottom: 14), child: child);
  }
}

/// Barras con un solo eje; tocar una barra muestra su valor.
class BarChartCard extends StatefulWidget {
  const BarChartCard({
    super.key,
    required this.title,
    required this.caption,
    required this.bars,
    required this.describe,
    this.seriesNames = const [],
    this.goal,
    this.goalLabel,
    this.unit = '',
    this.format,
  });

  final String title;
  final String caption;
  final List<ChartBar> bars;
  final String Function(ChartBar bar) describe;
  final List<String> seriesNames;
  final double? goal;
  final String? goalLabel;

  /// Lo que sigue al número en la etiqueta de la barra elegida (' L', ' h').
  final String unit;

  /// Cómo se escribe el valor de la barra elegida; por defecto, el número y [unit].
  final String Function(double value)? format;

  @override
  State<BarChartCard> createState() => _BarChartCardState();
}

class _BarChartCardState extends State<BarChartCard> {
  int? _selected;

  void _select(int index) => setState(() => _selected = _selected == index ? null : index);

  BarChartData _data(BuildContext context, double t) {
    final cs = Theme.of(context).colorScheme;
    final series = _seriesColors(context);
    final bars = widget.bars;
    final selected = _selected;
    final goal = widget.goal;
    final peak = bars.map((bar) => bar.total).fold(goal ?? 1.0, math.max);
    final labelStyle = TextStyle(fontSize: 10, color: cs.onSurfaceVariant, fontWeight: FontWeight.w500);
    return BarChartData(
      minY: 0,
      // Un poco de aire arriba para la etiqueta de la meta y la del valor.
      maxY: (peak <= 0 ? 1 : peak) * 1.12,
      alignment: BarChartAlignment.spaceAround,
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(
        show: true,
        border: Border(bottom: BorderSide(color: cs.surfaceContainerHigh)),
      ),
      titlesData: FlTitlesData(
        leftTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        topTitles: const AxisTitles(),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: _labelHeight,
            getTitlesWidget: (value, meta) {
              final i = value.toInt();
              if (i < 0 || i >= bars.length) return const SizedBox.shrink();
              return SideTitleWidget(
                meta: meta,
                space: 6,
                child: Text(
                  bars[i].label,
                  style: labelStyle.copyWith(
                    color: selected == i ? cs.onSurface : null,
                    fontWeight: selected == i ? FontWeight.w700 : null,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      extraLinesData: ExtraLinesData(
        horizontalLines: [
          if (goal != null && goal > 0)
            HorizontalLine(
              y: goal,
              color: cs.onSurfaceVariant.withValues(alpha: 0.5),
              strokeWidth: 1,
              dashArray: const [4, 4],
              label: HorizontalLineLabel(
                show: widget.goalLabel != null,
                alignment: Alignment.topRight,
                padding: const EdgeInsets.only(bottom: 2),
                style: labelStyle,
                labelResolver: (_) => widget.goalLabel ?? '',
              ),
            ),
        ],
      ),
      barTouchData: BarTouchData(
        handleBuiltInTouches: false,
        // Toda la columna de la barra responde al toque, no solo la barra.
        touchExtraThreshold: const EdgeInsets.symmetric(horizontal: 12, vertical: 200),
        touchCallback: (event, response) {
          final index = response?.spot?.touchedBarGroupIndex;
          if (event is FlTapUpEvent && index != null) _select(index);
        },
        touchTooltipData: BarTouchTooltipData(
          getTooltipColor: (_) => cs.inverseSurface,
          tooltipBorderRadius: BorderRadius.circular(8),
          tooltipPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          tooltipMargin: 4,
          fitInsideHorizontally: true,
          getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
            widget.format?.call(bars[groupIndex].total) ?? '${_number(bars[groupIndex].total)}${widget.unit}',
            TextStyle(color: cs.onInverseSurface, fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ),
      ),
      barGroups: [
        for (var i = 0; i < bars.length; i++) _group(i, series, t),
      ],
    );
  }

  BarChartGroupData _group(int i, List<Color> series, double t) {
    final selected = _selected;
    final dimmed = selected != null && selected != i;
    final values = bars(i);
    final topIndex = values.lastIndexWhere((v) => v > 0);
    Gradient fill(Color color) => LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            color.withValues(alpha: dimmed ? 0.15 : 0.7),
            dimmed ? color.withValues(alpha: _dimmedAlpha) : color,
          ],
        );
    final stacks = <BarChartRodStackItem>[];
    var bottom = 0.0;
    for (var s = 0; s < values.length; s++) {
      final height = values[s] * t;
      if (height <= 0) continue;
      final color = series[s % series.length];
      stacks.add(BarChartRodStackItem(bottom, bottom + height, color, gradient: fill(color)));
      bottom += height;
    }
    final single = stacks.length <= 1;
    return BarChartGroupData(
      x: i,
      showingTooltipIndicators: selected == i && bottom > 0 ? const [0] : const [],
      barRods: [
        BarChartRodData(
          toY: bottom,
          width: _maxBarWidth,
          gradient: single && stacks.isNotEmpty ? stacks.first.gradient : null,
          color: single && stacks.isNotEmpty ? null : Colors.transparent,
          rodStackItems: single ? const [] : stacks,
          borderRadius: topIndex < 0 ? BorderRadius.zero : const BorderRadius.vertical(top: _barRadius),
        ),
      ],
    );
  }

  List<double> bars(int i) => widget.bars[i].values;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bars = widget.bars;
    final hasData = bars.any((bar) => bar.total > 0);
    final selected = _selected;
    final status = selected != null && selected < bars.length
        ? widget.describe(bars[selected])
        : hasData
            ? 'Toca una barra para ver su valor'
            : 'Aún sin registros';
    return VitalityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text(widget.caption, style: theme.textTheme.bodySmall),
          if (widget.seriesNames.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < widget.seriesNames.length; i++) ...[
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: _seriesColors(context)[i],
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(widget.seriesNames[i], style: theme.textTheme.bodySmall),
                  const SizedBox(width: 16),
                ],
              ],
            ),
          ],
          const SizedBox(height: 12),
          Semantics(
            label: [
              widget.title,
              for (final bar in bars) widget.describe(bar),
            ].join('. '),
            child: SizedBox(
              height: _chartHeight + _labelHeight,
              child: TweenAnimationBuilder<double>(
                // Las barras crecen al aparecer.
                tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => BarChart(_data(context, t), duration: Duration.zero),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            status,
            style: selected != null
                ? theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)
                : theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
