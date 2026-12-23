import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/domain/day.dart';
import 'package:kiolog/shared/widgets/meal_photo.dart';
import 'package:kiolog/shared/widgets/themed_page.dart';
import 'package:kiolog/shared/widgets/vitality_card.dart';

import '../../domain/shopping_logic.dart';
import '../../domain/shopping_stats.dart';
import '../shopping_cubit.dart';
import '../widgets/shopping_widgets.dart';
import 'shopping_page.dart' show ListItem;

/// En el súper: marcar lo que se compra, con cantidad, precio y foto.
class TripPage extends StatefulWidget {
  const TripPage({super.key, required this.day, required this.items});

  final DateTime day;
  final List<ListItem> items;

  @override
  State<TripPage> createState() => _TripPageState();
}

class _TripPageState extends State<TripPage> {
  int? _storeId;
  late final List<ListItem> _items = [...widget.items];
  final _lines = <int, TripLine>{};
  bool _saving = false;

  double get _total => _lines.values.fold(0, (sum, l) => sum + (l.price ?? 0));

  Future<void> _edit(ListItem item) async {
    final line = await _lineSheet(context, item, _lines[item.product.id], _storeId);
    if (line == null) return;
    HapticFeedback.selectionClick();
    setState(() => _lines[item.product.id] = line);
  }

  Future<void> _addOther() async {
    final state = context.read<ShoppingCubit>().state;
    final inList = _items.map((i) => i.product.id).toSet();
    final others = state.activeProducts.where((p) => !inList.contains(p.id)).toList();
    final picked = await showShoppingSheet<PantryProduct>(
      context,
      title: 'Agregar a esta compra',
      builder: (sheetContext) => others.isEmpty
          ? const Text('Ya están todos tus productos en la lista.')
          : Column(
              children: [
                for (final p in others)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ProductThumb(product: p, size: 38),
                    title: Text(p.name),
                    subtitle: Text(ShoppingFrequency.fromId(p.frequency).label),
                    onTap: () => Navigator.pop(sheetContext, p),
                  ),
              ],
            ),
    );
    if (picked == null || !mounted) return;
    final item = (product: picked, suggestion: state.suggestionFor(picked, widget.day));
    setState(() => _items.add(item));
    await _edit(item);
  }

  Future<void> _finish() async {
    if (_lines.isEmpty || _saving) return;
    setState(() => _saving = true);
    final total = _total;
    await context.read<ShoppingCubit>().finishTrip(storeId: _storeId, lines: _lines.values.toList());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(total > 0 ? 'Compra guardada · ${formatMoney(total)}' : 'Compra guardada'),
    ));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final state = context.watch<ShoppingCubit>().state;
    final store = state.store(_storeId);
    return ThemedPage(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
              children: [
                ShoppingHeader(kicker: 'Compra ${shoppingDayLabel(widget.day)}', title: 'De compras'),
                const SizedBox(height: 14),
                PillButton(
                  icon: IconsaxPlusLinear.shop,
                  label: store?.name ?? '¿En qué súper estás?',
                  color: store == null ? cs.primary : null,
                  onTap: () async {
                    final id = await pickStore(context, current: _storeId);
                    if (id != null) setState(() => _storeId = id);
                  },
                ),
                const SizedBox(height: 14),
                if (_items.isEmpty)
                  VitalityCard(
                    child: Text('No hay nada pendiente en la lista. Puedes agregar otro producto.',
                        style: theme.textTheme.bodyMedium),
                  )
                else
                  VitalityCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (final item in _items)
                          _TripRow(
                            item: item,
                            line: _lines[item.product.id],
                            onTap: () => _edit(item),
                            onUncheck: () => setState(() => _lines.remove(item.product.id)),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _addOther,
                  icon: const Icon(IconsaxPlusLinear.add),
                  label: const Text('Agregar otro producto'),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                border: Border(top: BorderSide(color: cs.surfaceContainerHigh)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${_lines.length} de ${_items.length} en el carrito', style: theme.textTheme.bodySmall),
                        Text(formatMoney(_total),
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: _lines.isEmpty || _saving ? null : _finish,
                    child: const Text('Terminar compra'),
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

class _TripRow extends StatelessWidget {
  const _TripRow({required this.item, required this.line, required this.onTap, required this.onUncheck});

  final ListItem item;
  final TripLine? line;
  final VoidCallback onTap;
  final VoidCallback onUncheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final p = item.product;
    final l = line;
    final suggested = item.suggestion.qty;
    return ListTile(
      onTap: onTap,
      leading: IconButton(
        tooltip: l == null ? 'Marcar ${p.name}' : 'Quitar ${p.name} del carrito',
        onPressed: l == null ? onTap : onUncheck,
        icon: Icon(
          l == null ? IconsaxPlusLinear.record : IconsaxPlusBold.tick_circle,
          color: l == null ? cs.outline : cs.primary,
          size: 28,
        ),
      ),
      title: Text(
        p.name,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          decoration: l == null ? null : TextDecoration.lineThrough,
          color: l == null ? null : cs.onSurfaceVariant,
        ),
      ),
      subtitle: Text(
        l == null
            ? (suggested > 0 ? 'Comprar ${formatQty(suggested)} ${p.unit}' : 'Te alcanza, pero puedes comprar')
            : '${formatQty(l.qty)} ${p.unit}${l.price != null ? ' · ${formatMoney(l.price!)}' : ''}'
                '${l.photo != null ? ' · con foto' : ''}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: ProductThumb(product: p, size: 40),
    );
  }
}

/// Cantidad, precio y foto de lo que se mete al carrito.
Future<TripLine?> _lineSheet(BuildContext context, ListItem item, TripLine? current, int? storeId) {
  final p = item.product;
  final state = context.read<ShoppingCubit>().state;
  final suggested = item.suggestion.qty;
  final qty = TextEditingController(text: formatQty(current?.qty ?? (suggested > 0 ? suggested : p.usualQty)));
  final price = TextEditingController(text: current?.price == null ? '' : current!.price!.toStringAsFixed(2));
  Uint8List? photo = current?.photo;
  final lastUnit = lastUnitPrice(p.id, state.purchases, todayUtcDay());
  final here = storeId == null ? null : storePrices(p.id, state.purchases, state.seen).where((s) => s.storeId == storeId).firstOrNull;

  return showShoppingSheet<TripLine>(
    context,
    title: p.name,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        final theme = Theme.of(sheetContext);
        final q = parseNumber(qty.text);
        final pr = parseNumber(price.text);
        final unit = q != null && q > 0 && pr != null ? pr / q : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (suggested > 0)
              Text('La lista sugiere ${formatQty(suggested)} ${p.unit}.', style: theme.textTheme.bodyMedium),
            if (lastUnit != null || here != null) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (lastUnit != null) 'La última vez pagaste ${formatMoney(lastUnit)} por ${p.unit}',
                  if (here != null) 'aquí: ${formatMoney(here.unitPrice)} por ${p.unit}',
                ].join(' · '),
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: numberFormatters,
                    onChanged: (_) => setSheet(() {}),
                    decoration: InputDecoration(labelText: 'Cantidad', suffixText: p.unit),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: price,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: numberFormatters,
                    onChanged: (_) => setSheet(() {}),
                    decoration: const InputDecoration(labelText: 'Total pagado', prefixText: '\$ '),
                  ),
                ),
              ],
            ),
            if (unit != null) ...[
              const SizedBox(height: 6),
              Text('${formatMoney(unit)} por ${p.unit}', style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final choice = await pickMealPhoto(sheetContext, title: 'Foto de la etiqueta', canRemove: photo != null);
                setSheet(() {
                  if (choice is PhotoPicked) photo = choice.bytes;
                  if (choice is PhotoRemoved) photo = null;
                });
              },
              icon: Icon(photo == null ? IconsaxPlusLinear.camera : IconsaxPlusBold.camera),
              label: Text(photo == null ? 'Foto de la etiqueta (opcional)' : 'Foto lista · cambiar'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                final q = parseNumber(qty.text);
                if (q == null || q <= 0) return;
                Navigator.pop(sheetContext, (
                  productId: p.id,
                  qty: q,
                  price: parseNumber(price.text),
                  suggestedQty: suggested > 0 ? suggested : null,
                  photo: photo,
                ));
              },
              child: const Text('Al carrito'),
            ),
          ],
        );
      },
    ),
  );
}
