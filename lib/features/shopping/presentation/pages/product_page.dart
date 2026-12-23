import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/core/theme/motion.dart';
import 'package:kiolog/shared/widgets/entrance.dart';
import 'package:kiolog/shared/widgets/kiolog_charts.dart';
import 'package:kiolog/shared/widgets/themed_page.dart';
import 'package:kiolog/shared/widgets/vitality_card.dart';

import '../../domain/shopping_logic.dart';
import '../../domain/shopping_stats.dart';
import '../shopping_cubit.dart';
import '../widgets/shopping_widgets.dart';
import 'pantry_page.dart';

String _short(DateTime d) => DateFormat('d MMM', 'es').format(d.toUtc());

/// Un producto: lo que queda, sus precios en cada súper y su historial.
class ProductPage extends StatelessWidget {
  const ProductPage({super.key, required this.productId});

  final int productId;

  @override
  Widget build(BuildContext context) {
    return ThemedPage(
      child: BlocBuilder<ShoppingCubit, ShoppingState>(
        builder: (context, state) {
          final p = state.product(productId);
          if (p == null) {
            return const Center(child: Text('Este producto ya no existe.'));
          }
          final purchases = state.purchases.where((l) => l.productId == p.id).toList();
          final pricePoints = [
            for (final l in purchases)
              if (unitPrice(l.price, l.qty) case final unit?) (date: l.day, value: unit),
          ];
          final stock = state.stockOf(p);
          final items = <Widget>[
            ShoppingHeader(
              kicker: ShoppingSection.fromId(p.section).label,
              title: p.name,
              actions: [
                HeaderIconButton(
                  icon: IconsaxPlusBold.edit_2,
                  tooltip: 'Editar',
                  onTap: () => editProductSheet(context, product: p),
                ),
              ],
            ),
            _Summary(product: p, stock: stock),
            _StorePrices(product: p, state: state),
            if (pricePoints.length >= 2)
              _ChartCard(
                title: 'Precio por ${p.unit}',
                caption: 'Lo que pagaste en cada compra',
                child: TrendLineChart(points: pricePoints, gradient: context.kc.brandGradient, format: formatMoney),
              ),
            if (purchases.isNotEmpty) ...[
              _ChartCard(
                title: 'Comprado contra lo habitual',
                caption: 'Cada barra es una compra; la línea, tu cantidad habitual',
                child: _BoughtChart(product: p, purchases: purchases),
              ),
              if (stock.series.length >= 2)
                _ChartCard(
                  title: 'Lo que tenías en casa',
                  caption: 'Estimado: sube con cada compra y baja con lo que consumes',
                  child: _StockChart(product: p, stock: stock),
                ),
            ],
            _History(product: p, state: state),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.read<ShoppingCubit>().setArchived(p, !p.archived),
                    icon: Icon(p.archived ? IconsaxPlusLinear.refresh : IconsaxPlusLinear.archive),
                    label: Text(p.archived ? 'Volver a comprarlo' : 'Ya no lo compro'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                    onPressed: () => _confirmDelete(context, p),
                    icon: const Icon(IconsaxPlusLinear.trash),
                    label: const Text('Borrar'),
                  ),
                ),
              ],
            ),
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

  Future<void> _confirmDelete(BuildContext context, PantryProduct p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Borrar ${p.name}'),
        content: const Text(
          'Se borrará con todas sus compras, precios y revisiones. Si solo dejaste de comprarlo, usa «Ya no lo compro» '
          'para guardar su historial.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Navigator.of(context).pop();
    await context.read<ShoppingCubit>().deleteProduct(p.id);
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.product, required this.stock});

  final PantryProduct product;
  final StockSummary stock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = product;
    final frequency = ShoppingFrequency.fromId(p.frequency);
    final step = unitStep(p.unit) / 2;
    final left = roundTo(stock.stock, step);
    final lastsUntil = stock.ratePerDay > 0 && stock.stock > 0
        ? DateTime.now().add(Duration(days: (stock.stock / stock.ratePerDay).floor()))
        : null;
    final ideal = suggestUsualQty(
      usualQty: p.usualQty,
      unit: p.unit,
      frequency: frequency,
      learnedRatePerDay: stock.learnedRatePerDay,
    );
    final perCycle = stock.ratePerDay * frequency.cycleDays;
    return VitalityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProductThumb(product: p, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      left > 0 ? 'Te quedan ~${formatQty(left)} ${p.unit}' : 'No te queda',
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (lastsUntil != null)
                      Text(
                        'Alcanza hasta el ${DateFormat("d 'de' MMM", 'es').format(lastsUntil)}',
                        style: theme.textTheme.bodyMedium,
                      ),
                    Text(
                      stock.learnedRatePerDay != null
                          ? 'Consumes ~${formatQty(roundTo(perCycle, step))} ${p.unit} por ciclo ${frequency.label.toLowerCase()}'
                          : '${frequency.label} · ${formatQty(p.usualQty)} ${p.unit} cada vez',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (ideal != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${ideal < p.usualQty ? 'Te suele sobrar' : 'Te suele faltar'}. '
                      'Conviene comprar ${formatQty(ideal)} ${p.unit} en vez de ${formatQty(p.usualQty)}.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSecondaryContainer),
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.read<ShoppingCubit>().setUsualQty(p, ideal),
                    child: const Text('Ajustar'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillButton(
                icon: IconsaxPlusLinear.tag,
                label: 'Anotar precio',
                onTap: () => addSightingSheet(context, p),
              ),
              PillButton(
                icon: IconsaxPlusLinear.box_search,
                label: '¿Cuánto queda?',
                onTap: () => stockCheckSheet(context, [p]),
              ),
              PillButton(
                icon: IconsaxPlusLinear.trash,
                label: 'Se perdió',
                onTap: () => addWasteSheet(context, p),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// El precio más reciente en cada súper, del más barato al más caro.
class _StorePrices extends StatelessWidget {
  const _StorePrices({required this.product, required this.state});

  final PantryProduct product;
  final ShoppingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final prices = storePrices(product.id, state.purchases, state.seen);
    return VitalityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Precios por súper', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text('El más reciente de cada uno, pagado o visto en su página.', style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          if (prices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Anota precios al comprar o con «Anotar precio» cuando los veas en la página de un súper.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          for (var i = 0; i < prices.length; i++)
            Builder(builder: (context) {
              final sp = prices[i];
              final store = state.store(sp.storeId);
              final link = sp.url ?? store?.url;
              final diff = i == 0 ? null : (sp.unitPrice / prices.first.unitPrice - 1) * 100;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  i == 0 && prices.length > 1 ? IconsaxPlusBold.medal_star : IconsaxPlusLinear.shop,
                  color: i == 0 && prices.length > 1 ? context.kc.success : cs.onSurfaceVariant,
                ),
                title: Text(store?.name ?? 'Súper', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${sp.paid ? 'Pagado' : 'Visto'} el ${_short(sp.day)}'
                  '${i == 0 && prices.length > 1 ? ' · el más barato' : ''}'
                  '${diff != null ? ' · +${diff.toStringAsFixed(0)} %' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${formatMoney(sp.unitPrice)}/${product.unit}',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (link != null)
                      IconButton(
                        tooltip: 'Abrir la página',
                        icon: const Icon(IconsaxPlusLinear.export_3, size: 20),
                        onPressed: () => openLink(link),
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.caption, required this.child});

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

/// Una barra por compra; naranja si fue un 15 % más que lo habitual.
class _BoughtChart extends StatelessWidget {
  const _BoughtChart({required this.product, required this.purchases});

  final PantryProduct product;
  final List<PurchaseLine> purchases;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final recent = purchases.length > 8 ? purchases.sublist(purchases.length - 8) : purchases;
    final usual = product.usualQty;
    final peak = recent.map((l) => l.qty).fold(usual, math.max);
    const over = Color(0xFFF0A14A);
    final labelStyle = TextStyle(fontSize: 10, color: cs.onSurfaceVariant);
    return Semantics(
      label: [for (final l in recent) '${_short(l.day)}: ${formatQty(l.qty)} ${product.unit}'].join('. '),
      child: SizedBox(
        height: 160,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => BarChart(
            duration: Duration.zero,
            BarChartData(
              minY: 0,
              maxY: peak * 1.2,
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: true, border: Border(bottom: BorderSide(color: cs.surfaceContainerHigh))),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 20,
                    getTitlesWidget: (v, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(_short(recent[v.toInt()].day), style: labelStyle),
                    ),
                  ),
                ),
              ),
              extraLinesData: ExtraLinesData(horizontalLines: [
                HorizontalLine(
                  y: usual,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                  label: HorizontalLineLabel(
                    show: true,
                    alignment: Alignment.topRight,
                    style: labelStyle,
                    labelResolver: (_) => 'Habitual ${formatQty(usual)}',
                  ),
                ),
              ]),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => cs.inverseSurface,
                  tooltipBorderRadius: BorderRadius.circular(8),
                  fitInsideHorizontally: true,
                  getTooltipItem: (group, i, rod, _) => BarTooltipItem(
                    '${formatQty(recent[i].qty)} ${product.unit}',
                    TextStyle(color: cs.onInverseSurface, fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < recent.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                      toY: recent[i].qty * t,
                      width: 22,
                      color: recent[i].qty > usual * 1.15 ? over : null,
                      gradient: recent[i].qty > usual * 1.15 ? null : context.kc.brandGradient,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                    ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// El inventario estimado en el tiempo: dientes de sierra, en días reales.
class _StockChart extends StatelessWidget {
  const _StockChart({required this.product, required this.stock});

  final PantryProduct product;
  final StockSummary stock;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final series = stock.series;
    final start = series.first.at;
    double x(DateTime at) => at.difference(start).inMinutes / (60 * 24);
    final peak = series.map((s) => s.stock).fold(product.usualQty, math.max);
    final accent = context.kc.brandGradient.colors.last;
    final labelStyle = TextStyle(fontSize: 10, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600);
    final lastX = x(series.last.at);
    return SizedBox(
      height: 150,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(1, lastX),
          minY: 0,
          maxY: peak * 1.15,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: cs.surfaceContainerHigh, strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 32,
                getTitlesWidget: (v, meta) => SideTitleWidget(meta: meta, child: Text(formatQty(v), style: labelStyle)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: math.max(1, lastX),
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  child: Text(v == 0 ? _short(start) : 'hoy', style: labelStyle),
                ),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => cs.inverseSurface,
              tooltipBorderRadius: BorderRadius.circular(8),
              fitInsideHorizontally: true,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${formatQty(roundTo(s.y, unitStep(product.unit) / 2))} ${product.unit}',
                    TextStyle(color: cs.onInverseSurface, fontWeight: FontWeight.w800, fontSize: 12),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final s in series) FlSpot(x(s.at), s.stock)],
              color: accent,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [accent.withValues(alpha: 0.25), accent.withValues(alpha: 0)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo último que pasó con el producto.
class _History extends StatelessWidget {
  const _History({required this.product, required this.state});

  final PantryProduct product;
  final ShoppingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = product;
    final rows = <({DateTime at, IconData icon, String text, VoidCallback? onDelete})>[
      for (final l in state.purchases)
        if (l.productId == p.id)
          (
            at: l.day,
            icon: IconsaxPlusLinear.shopping_cart,
            text: 'Compraste ${formatQty(l.qty)} ${p.unit}'
                '${l.price != null ? ' · ${formatMoney(l.price!)}' : ''}'
                '${state.store(l.storeId) != null ? ' · ${state.store(l.storeId)!.name}' : ''}',
            onDelete: null,
          ),
      for (final s in state.sightings)
        if (s.productId == p.id)
          (
            at: s.day.toUtc(),
            icon: IconsaxPlusLinear.tag,
            text: 'Viste ${formatMoney(s.price)} por ${formatQty(s.qty)} ${p.unit}'
                '${state.store(s.storeId) != null ? ' en ${state.store(s.storeId)!.name}' : ''}',
            onDelete: () => context.read<ShoppingCubit>().deleteSighting(s.id),
          ),
      for (final e in state.stockEvents)
        if (e.productId == p.id)
          (
            at: e.at.toUtc(),
            icon: e.kind == 'waste' ? IconsaxPlusLinear.trash : IconsaxPlusLinear.box_search,
            text: e.kind == 'waste'
                ? 'Se perdieron ${formatQty(e.qty)} ${p.unit}'
                : 'Revisaste: quedaban ${formatQty(e.qty)} ${p.unit}',
            onDelete: null,
          ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    if (rows.isEmpty) return const SizedBox.shrink();
    return VitalityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Historial', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          for (final r in rows.take(12))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(r.icon, size: 20),
              title: Text(r.text),
              subtitle: Text(_short(r.at)),
              trailing: r.onDelete == null
                  ? null
                  : IconButton(
                      tooltip: 'Borrar precio',
                      icon: const Icon(IconsaxPlusLinear.close_circle, size: 20),
                      onPressed: r.onDelete,
                    ),
            ),
        ],
      ),
    );
  }
}
