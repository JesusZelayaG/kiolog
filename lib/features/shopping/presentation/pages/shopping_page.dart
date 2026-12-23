import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/domain/day.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/core/theme/motion.dart';
import 'package:kiolog/shared/widgets/entrance.dart';
import 'package:kiolog/shared/widgets/themed_page.dart';
import 'package:kiolog/shared/widgets/vitality_card.dart';

import '../../domain/shopping_logic.dart';
import '../../domain/shopping_stats.dart';
import '../shopping_cubit.dart';
import '../widgets/shopping_widgets.dart';
import 'costs_page.dart';
import 'pantry_page.dart';
import 'product_page.dart';
import 'trip_page.dart';

enum _View { next, weekly, biweekly, monthly }

/// Un producto en la lista de un día de compra.
typedef ListItem = ({PantryProduct product, BuySuggestion suggestion});

/// La lista de compras: lo que toca comprar el próximo día de compra, o en
/// cada frecuencia por separado.
class ShoppingPage extends StatefulWidget {
  const ShoppingPage({super.key});

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  _View _view = _View.next;

  @override
  Widget build(BuildContext context) {
    return ThemedPage(
      child: BlocBuilder<ShoppingCubit, ShoppingState>(
        builder: (context, state) {
          final items = <Widget>[
            ShoppingHeader(
              kicker: 'Nutrición',
              title: 'Lista de compras',
              actions: [
                HeaderIconButton(
                  icon: IconsaxPlusBold.box,
                  tooltip: 'Despensa',
                  onTap: () => pushShopping(context, const PantryPage()),
                ),
                HeaderIconButton(
                  icon: IconsaxPlusBold.chart_2,
                  tooltip: 'Gastos',
                  onTap: () => pushShopping(context, const CostsPage()),
                ),
              ],
            ),
            if (state.status == ShoppingStatus.loading)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (state.status == ShoppingStatus.failure)
              const VitalityCard(child: Text('No se pudo cargar la lista de compras.'))
            else if (state.activeProducts.isEmpty)
              const _EmptyPantry()
            else ...[
              GradientSegmented<_View>(
                value: _view,
                small: true,
                options: const {
                  _View.next: 'Próxima',
                  _View.weekly: 'Semanal',
                  _View.biweekly: 'Quincenal',
                  _View.monthly: 'Mensual',
                },
                onChanged: (v) => setState(() => _view = v),
              ),
              SegmentSwitcher(index: _view.index, child: _ListFor(view: _view, state: state)),
              _UsualQtyTips(state: state),
            ],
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

class _EmptyPantry extends StatelessWidget {
  const _EmptyPantry();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return VitalityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(IconsaxPlusBold.shopping_cart, color: theme.colorScheme.primary, size: 32),
          const SizedBox(height: 12),
          Text('Empieza por tu despensa', style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            'Agrega lo que compras siempre, cada cuánto y cuánto. La lista se arma sola para cada día de compra '
            'y descuenta lo que te sobra.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => pushShopping(context, const PantryPage()),
            icon: const Icon(IconsaxPlusLinear.add),
            label: const Text('Agregar productos'),
          ),
        ],
      ),
    );
  }
}

/// La lista de un día de compra.
class _ListFor extends StatelessWidget {
  const _ListFor({required this.view, required this.state});

  final _View view;
  final ShoppingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final today = todayUtcDay();
    final schedule = state.schedule;
    final (day, frequencies) = switch (view) {
      _View.next => () {
          final used = {for (final p in state.activeProducts) ShoppingFrequency.fromId(p.frequency)};
          final d = schedule.nextShoppingDay(today, used: used);
          return (d, schedule.dueOn(d).intersection(used));
        }(),
      _View.weekly => (schedule.nextDate(ShoppingFrequency.weekly, today), {ShoppingFrequency.weekly}),
      _View.biweekly => (schedule.nextDate(ShoppingFrequency.biweekly, today), {ShoppingFrequency.biweekly}),
      _View.monthly => (schedule.nextDate(ShoppingFrequency.monthly, today), {ShoppingFrequency.monthly}),
    };
    final products = state.activeProducts.where((p) => frequencies.contains(ShoppingFrequency.fromId(p.frequency)));
    final all = [for (final p in products) (product: p, suggestion: state.suggestionFor(p, day))];
    final toBuy = all.where((i) => i.suggestion.qty > 0).toList();
    final covered = all.where((i) => i.suggestion.qty <= 0).toList();
    final withLeftover = [for (final i in all) if (state.stockOf(i.product).stock > 0) i.product];

    var estimate = 0.0;
    var priced = 0;
    for (final i in toBuy) {
      final unit = lastUnitPrice(i.product.id, state.purchases, today);
      if (unit == null) continue;
      estimate += unit * i.suggestion.qty;
      priced++;
    }

    final sections = <ShoppingSection, List<ListItem>>{};
    for (final i in toBuy) {
      sections.putIfAbsent(ShoppingSection.fromId(i.product.section), () => []).add(i);
    }
    final ordered = ShoppingSection.values.where(sections.containsKey);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VitalityCard(
          color: cs.primaryContainer,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'COMPRA ${shoppingDayLabel(day).toUpperCase()}',
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 11, color: cs.onPrimaryContainer),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => scheduleSheet(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(IconsaxPlusLinear.calendar_edit, size: 16, color: cs.onPrimaryContainer),
                          const SizedBox(width: 4),
                          Text('Días',
                              style: theme.textTheme.labelMedium
                                  ?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [for (final f in ShoppingFrequency.values) if (frequencies.contains(f)) f.label].join(' + '),
                style: theme.textTheme.titleLarge?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  '${toBuy.length} ${toBuy.length == 1 ? 'producto' : 'productos'}',
                  if (priced > 0) '≈ ${formatMoney(estimate)}${priced < toBuy.length ? ' sin contar ${toBuy.length - priced}' : ''}',
                ].join(' · '),
                style: theme.textTheme.bodyMedium?.copyWith(color: cs.onPrimaryContainer),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (withLeftover.isNotEmpty) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => stockCheckSheet(context, withLeftover),
                        style: OutlinedButton.styleFrom(foregroundColor: cs.onPrimaryContainer),
                        child: const Text('Revisar', maxLines: 1),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => pushShopping(context, TripPage(day: day, items: toBuy)),
                      icon: const Icon(IconsaxPlusLinear.shopping_cart, size: 18),
                      label: const Text('Ir de compras'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (toBuy.isEmpty && all.isNotEmpty) ...[
          const SizedBox(height: 14),
          VitalityCard(
            child: Text('Te alcanza con lo que tienes. Esta vez no hace falta comprar nada de aquí.',
                style: theme.textTheme.bodyMedium),
          ),
        ],
        if (all.isEmpty) ...[
          const SizedBox(height: 14),
          VitalityCard(
            child: Text('No tienes productos con esta frecuencia.', style: theme.textTheme.bodyMedium),
          ),
        ],
        for (final section in ordered) ...[
          const SizedBox(height: 8),
          SectionLabel(section.label),
          const SizedBox(height: 6),
          VitalityCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [for (final i in sections[section]!) _ItemRow(item: i)]),
          ),
        ],
        if (covered.isNotEmpty) ...[
          const SizedBox(height: 8),
          SectionLabel('No hace falta comprar (${covered.length})'),
          const SizedBox(height: 6),
          VitalityCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [for (final i in covered) _ItemRow(item: i)]),
          ),
        ],
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final ListItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final p = item.product;
    final s = item.suggestion;
    final step = unitStep(p.unit) / 2;
    final note = s.qty <= 0
        ? (s.lastsUntil != null ? 'Te alcanza hasta el ${shoppingDayLabel(s.lastsUntil!)}' : 'Te alcanza')
        : s.leftover >= step
            ? 'Te sobran ~${formatQty(roundTo(s.leftover, step))} ${p.unit} · lo habitual: ${formatQty(p.usualQty)}'
            : 'Lo habitual';
    return ListTile(
      onTap: () => pushShopping(context, ProductPage(productId: p.id)),
      leading: ProductThumb(product: p),
      title: Text(p.name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
      subtitle: Text(note, style: theme.textTheme.bodySmall),
      trailing: s.qty > 0
          ? Text(
              '${formatQty(s.qty)} ${p.unit}',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: cs.primary),
            )
          : Icon(IconsaxPlusBold.tick_circle, color: context.kc.success),
    );
  }
}

/// Productos cuyo consumo real se aleja de la cantidad habitual.
class _UsualQtyTips extends StatelessWidget {
  const _UsualQtyTips({required this.state});

  final ShoppingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tips = <(PantryProduct, double)>[];
    for (final p in state.activeProducts) {
      final ideal = suggestUsualQty(
        usualQty: p.usualQty,
        unit: p.unit,
        frequency: ShoppingFrequency.fromId(p.frequency),
        learnedRatePerDay: state.stockOf(p).learnedRatePerDay,
      );
      if (ideal != null) tips.add((p, ideal));
    }
    if (tips.isEmpty) return const SizedBox.shrink();
    return VitalityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ajustes sugeridos', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text('Según lo que de verdad consumes entre compras.', style: theme.textTheme.bodySmall),
          for (final (p, ideal) in tips.take(4))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ProductThumb(product: p, size: 38),
              title: Text(p.name),
              subtitle: Text(
                '${ideal < p.usualQty ? 'Te sobra' : 'Te falta'}: compras ${formatQty(p.usualQty)} ${p.unit}, '
                'conviene ${formatQty(ideal)} ${p.unit}',
              ),
              trailing: TextButton(
                onPressed: () => context.read<ShoppingCubit>().setUsualQty(p, ideal),
                child: const Text('Ajustar'),
              ),
            ),
        ],
      ),
    );
  }
}
