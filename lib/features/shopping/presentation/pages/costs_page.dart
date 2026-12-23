import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';
import 'package:kiolog/core/domain/day.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/features/progress/presentation/bloc/progress_overview_cubit.dart' show ChartBar;
import 'package:kiolog/features/progress/presentation/widgets/progress_charts.dart' show BarChartCard;
import 'package:kiolog/shared/widgets/entrance.dart';
import 'package:kiolog/shared/widgets/themed_page.dart';
import 'package:kiolog/shared/widgets/vitality_card.dart';

import '../../domain/shopping_logic.dart';
import '../../domain/shopping_stats.dart';
import '../shopping_cubit.dart';
import '../widgets/shopping_widgets.dart';
import '../widgets/export_sheet.dart';

enum _Range { weeks, months }

// Colores de las secciones en la dona: se distinguen también por luminosidad.
const _sectionColors = [
  Color(0xFF3E9A48),
  Color(0xFFE0B252),
  Color(0xFF5FB4E6),
  Color(0xFFC9774A),
  Color(0xFFA99BEB),
  Color(0xFF8BBF3F),
  Color(0xFF2E8A8A),
  Color(0xFFD96A8A),
  Color(0xFF8A93A8),
];

/// Cuánto se gasta, cuánto se compra de más y cuánto se pierde.
class CostsPage extends StatefulWidget {
  const CostsPage({super.key});

  @override
  State<CostsPage> createState() => _CostsPageState();
}

class _CostsPageState extends State<CostsPage> {
  _Range _range = _Range.weeks;

  @override
  Widget build(BuildContext context) {
    return ThemedPage(
      child: BlocBuilder<ShoppingCubit, ShoppingState>(
        builder: (context, state) {
          final theme = Theme.of(context);
          final now = todayUtcDay();
          final lines = state.purchases;
          final items = <Widget>[
            ShoppingHeader(
              kicker: 'Lista de compras',
              title: 'Gastos',
              actions: [
                if (lines.isNotEmpty || state.sightings.isNotEmpty)
                  HeaderIconButton(
                    icon: IconsaxPlusBold.export_1,
                    tooltip: 'Exportar',
                    onTap: () => exportShoppingSheet(context),
                  ),
              ],
            ),
            if (lines.every((l) => l.price == null))
              VitalityCard(
                child: Text(
                  'Cuando anotes los precios al comprar, aquí verás cuánto gastas, en qué se va y cuánto cuesta '
                  'cada plan alimenticio.',
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else ...[
              GradientSegmented<_Range>(
                value: _range,
                small: true,
                options: const {_Range.weeks: 'Por semana', _Range.months: 'Por mes'},
                onChanged: (r) => setState(() => _range = r),
              ),
              _range == _Range.weeks
                  ? BarChartCard(
                      key: const ValueKey('weeks'),
                      title: 'Gasto por semana',
                      caption: 'Últimas 8 semanas',
                      bars: [
                        for (final w in weeklySpend(lines, now: now))
                          ChartBar(DateFormat('d/M').format(w.weekStart), [w.total]),
                      ],
                      format: formatMoney,
                      describe: (b) => 'Semana del ${b.label}: ${formatMoney(b.total)}',
                    )
                  : BarChartCard(
                      key: const ValueKey('months'),
                      title: 'Gasto por mes',
                      caption: 'Últimos 6 meses',
                      bars: [
                        for (final m in monthlySpend(lines, now: now))
                          ChartBar(DateFormat('MMM', 'es').format(m.month), [m.total]),
                      ],
                      format: formatMoney,
                      describe: (b) => '${b.label}: ${formatMoney(b.total)}',
                    ),
              _BySection(state: state),
              _PerPlan(state: state),
            ],
            _Accuracy(state: state),
            _Waste(state: state),
          ];
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (context, i) => Entrance(index: i, child: items[i]),
          );
        },
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.caption, required this.child});

  final String title;
  final String caption;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return VitalityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text(caption, style: theme.textTheme.bodySmall),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// En qué secciones se fue el dinero en los últimos 30 días.
class _BySection extends StatefulWidget {
  const _BySection({required this.state});

  final ShoppingState state;

  @override
  State<_BySection> createState() => _BySectionState();
}

class _BySectionState extends State<_BySection> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = widget.state;
    final since = todayUtcDay().subtract(const Duration(days: 30));
    final totals = <ShoppingSection, double>{};
    for (final l in state.purchases) {
      if (l.price == null || l.day.isBefore(since)) continue;
      final p = state.product(l.productId);
      if (p == null) continue;
      final s = ShoppingSection.fromId(p.section);
      totals[s] = (totals[s] ?? 0) + l.price!;
    }
    if (totals.isEmpty) return const SizedBox.shrink();
    final entries = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final sum = entries.fold(0.0, (s, e) => s + e.value);
    Color colorOf(ShoppingSection s) => _sectionColors[s.index % _sectionColors.length];
    return _Card(
      title: 'En qué se va tu dinero',
      caption: 'Últimos 30 días · ${formatMoney(sum)}',
      child: Row(
        children: [
          SizedBox(
            width: 130,
            height: 130,
            child: Semantics(
              label: [for (final e in entries) '${e.key.label}: ${formatMoney(e.value)}'].join('. '),
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 34,
                  sectionsSpace: 2,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) => setState(
                      () => _touched = event.isInterestedForInteractions
                          ? response?.touchedSection?.touchedSectionIndex
                          : null,
                    ),
                  ),
                  sections: [
                    for (var i = 0; i < entries.length; i++)
                      PieChartSectionData(
                        value: entries[i].value,
                        color: colorOf(entries[i].key),
                        radius: _touched == i ? 34 : 28,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < entries.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: colorOf(entries[i].key),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entries[i].key.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: _touched == i ? FontWeight.w800 : null,
                            ),
                          ),
                        ),
                        Text(
                          '${(entries[i].value / sum * 100).toStringAsFixed(0)} %',
                          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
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

/// Lo gastado por semana con cada plan alimenticio.
class _PerPlan extends StatelessWidget {
  const _PerPlan({required this.state});

  final ShoppingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final plans = spendPerPlan(state.plans, state.purchases, now: todayUtcDay());
    if (plans.isEmpty) return const SizedBox.shrink();
    final peak = plans.map((p) => p.perWeek).reduce((a, b) => a > b ? a : b);
    return _Card(
      title: 'Costo de cada plan',
      caption: 'Promedio por semana mientras duró cada plan alimenticio',
      child: Column(
        children: [
          for (final p in plans.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                      ),
                      Text(
                        '${formatMoney(p.perWeek)}/sem',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: peak <= 0 ? 0 : p.perWeek / peak,
                      minHeight: 10,
                      backgroundColor: cs.surfaceContainerHigh,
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

/// Qué tanto se compra lo justo, y lo que costó comprar de más.
class _Accuracy extends StatelessWidget {
  const _Accuracy({required this.state});

  final ShoppingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = purchaseAccuracy(state.purchases);
    final total = acc.exact + acc.over + acc.under;
    if (total == 0) return const SizedBox.shrink();
    final month = DateTime.utc(todayUtcDay().year, todayUtcDay().month);
    final extraMonth = overbuyCost(state.purchases.where((l) => !l.day.isBefore(month)));
    const overColor = Color(0xFFF0A14A);
    final parts = [
      ('Lo justo', acc.exact, context.kc.success),
      ('De más', acc.over, overColor),
      ('De menos', acc.under, const Color(0xFF5FB4E6)),
    ];
    return _Card(
      title: 'Qué tanto compras lo justo',
      caption: 'Comparado con lo que sugería la lista (±15 %)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: [for (final p in parts) '${p.$1}: ${p.$2}'].join('. '),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: double.infinity,
                height: 16,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final p in parts)
                      if (p.$2 > 0) Expanded(flex: p.$2, child: ColoredBox(color: p.$3)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              for (final p in parts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: p.$3, borderRadius: BorderRadius.circular(3)),
                    ),
                    const SizedBox(width: 6),
                    Text('${p.$1}: ${(p.$2 / total * 100).toStringAsFixed(0)} %', style: theme.textTheme.bodySmall),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            extraMonth > 0
                ? 'Este mes pagaste ${formatMoney(extraMonth)} por comprar más de lo sugerido.'
                : 'Este mes no compraste de más.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

/// Lo que se perdió, por mes y por sección.
class _Waste extends StatelessWidget {
  const _Waste({required this.state});

  final ShoppingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final waste = state.waste;
    if (waste.isEmpty) return const SizedBox.shrink();
    final now = todayUtcDay();
    final bySection = <ShoppingSection, double>{};
    for (final w in waste) {
      final p = state.product(w.productId);
      if (p == null) continue;
      final cost = w.qty * (lastUnitPrice(w.productId, state.purchases, w.at) ?? 0);
      final s = ShoppingSection.fromId(p.section);
      bySection[s] = (bySection[s] ?? 0) + cost;
    }
    final sorted = bySection.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = sorted.fold(0.0, (s, e) => s + e.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BarChartCard(
          title: 'Lo que se perdió',
          caption: 'Costo de lo que se venció o se botó, por mes',
          bars: [
            for (final m in monthlyWaste(waste, state.purchases, now: now))
              ChartBar(DateFormat('MMM', 'es').format(m.month), [m.cost]),
          ],
          format: formatMoney,
          describe: (b) => '${b.label}: ${formatMoney(b.total)}',
        ),
        if (sorted.isNotEmpty && total > 0) ...[
          const SizedBox(height: 14),
          VitalityCard(
            child: Text(
              'El ${(sorted.first.value / total * 100).toStringAsFixed(0)} % de lo que se pierde es de '
              '${sorted.first.key.label.toLowerCase()}.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ],
    );
  }
}
