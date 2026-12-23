import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/shared/widgets/meal_photo.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/shopping_logic.dart';
import '../shopping_cubit.dart';

/// Abre [page] encima, con la misma lista de compras.
Future<T?> pushShopping<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(value: context.read<ShoppingCubit>(), child: page),
      ),
    );

/// "sábado 26 dic".
String shoppingDayLabel(DateTime day) {
  final today = DateTime.now();
  final t = DateTime.utc(today.year, today.month, today.day);
  if (day == t) return 'hoy';
  if (day == t.add(const Duration(days: 1))) return 'mañana';
  return DateFormat("EEEE d 'de' MMM", 'es').format(day);
}

/// Lee "2,5" o "2.5" como número.
double? parseNumber(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

final numberFormatters = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

/// Abre una página web fuera de la app.
Future<void> openLink(String url) async {
  final uri = Uri.tryParse(url.startsWith('http') ? url : 'https://$url');
  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Volver, el título y las acciones de una página de compras.
class ShoppingHeader extends StatelessWidget {
  const ShoppingHeader({super.key, required this.kicker, required this.title, this.actions = const []});

  final String kicker;
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      children: [
        Material(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.of(context).maybePop(),
            child: Tooltip(
              message: 'Volver',
              child: SizedBox(width: 44, height: 44, child: Icon(IconsaxPlusLinear.arrow_left, color: cs.onSurface)),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(kicker.toUpperCase(), style: theme.textTheme.labelSmall?.copyWith(fontSize: 11, color: cs.primary)),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.displayMedium?.copyWith(fontSize: 24, height: 1.15),
              ),
            ],
          ),
        ),
        ...actions,
      ],
    );
  }
}

/// La foto del producto, o un cuadro con su inicial.
class ProductThumb extends StatelessWidget {
  const ProductThumb({super.key, required this.product, this.size = 44});

  final PantryProduct product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final photo = product.photoId;
    if (photo != null) return MealPhotoImage(photoId: photo, width: size, height: size, radius: size * 0.3);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Text(
        product.name.isEmpty ? '?' : product.name.characters.first.toUpperCase(),
        style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w800, color: cs.onSecondaryContainer),
      ),
    );
  }
}

/// Un título de sección dentro de una lista.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Text(text.toUpperCase(), style: theme.textTheme.labelSmall?.copyWith(fontSize: 11)),
    );
  }
}

/// Campo de número con su unidad al lado.
class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.prefix,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? suffix;
  final String? prefix;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: numberFormatters,
        decoration: InputDecoration(labelText: label, suffixText: suffix, prefixText: prefix),
      );
}

/// La hoja de abajo con título, contenido y un botón principal.
Future<T?> showShoppingSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext sheetContext) builder,
}) {
  final cubit = context.read<ShoppingCubit>();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => BlocProvider.value(
      value: cubit,
      // El contexto que reciben las hojas queda debajo del proveedor, para
      // que puedan leer el cubit y abrir otras hojas encima.
      child: Builder(
          builder: (sheetContext) => Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
                child: SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(title, style: Theme.of(sheetContext).textTheme.titleLarge),
                        const SizedBox(height: 16),
                        builder(sheetContext),
                      ],
                    ),
                  ),
                ),
              )),
    ),
  );
}

/// Elige un súper, o agrega uno nuevo. Devuelve su id.
Future<int?> pickStore(BuildContext context, {int? current}) => showShoppingSheet<int>(
      context,
      title: '¿En qué súper?',
      builder: (sheetContext) => BlocBuilder<ShoppingCubit, ShoppingState>(
        builder: (sheetContext, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final s in state.stores)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  s.id == current ? IconsaxPlusBold.tick_circle : IconsaxPlusLinear.shop,
                  color: s.id == current ? Theme.of(sheetContext).colorScheme.primary : null,
                ),
                title: Text(s.name),
                subtitle: s.url == null ? null : Text(s.url!, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  tooltip: 'Editar súper',
                  icon: const Icon(IconsaxPlusLinear.edit_2, size: 20),
                  onPressed: () => editStore(sheetContext, store: s),
                ),
                onTap: () => Navigator.pop(sheetContext, s.id),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final id = await editStore(sheetContext);
                if (id != null && sheetContext.mounted) Navigator.pop(sheetContext, id);
              },
              icon: const Icon(IconsaxPlusLinear.add),
              label: const Text('Agregar súper'),
            ),
          ],
        ),
      ),
    );

/// Crea o corrige un súper. Devuelve su id.
Future<int?> editStore(BuildContext context, {ShoppingStore? store}) {
  final name = TextEditingController(text: store?.name);
  final url = TextEditingController(text: store?.url);
  return showShoppingSheet<int>(
    context,
    title: store == null ? 'Nuevo súper' : 'Editar súper',
    builder: (sheetContext) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: name,
          autofocus: store == null,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombre'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: url,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Página web (opcional)', hintText: 'www.ejemplo.com'),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () async {
            if (name.text.trim().isEmpty) return;
            final id =
                await sheetContext.read<ShoppingCubit>().saveStore(id: store?.id, name: name.text, url: url.text);
            if (sheetContext.mounted) Navigator.pop(sheetContext, id);
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
}

/// Anota un precio visto en la página del súper o en la tienda.
Future<void> addSightingSheet(BuildContext context, PantryProduct product) {
  int? storeId;
  final price = TextEditingController();
  final qty = TextEditingController(text: '1');
  final url = TextEditingController();
  return showShoppingSheet<void>(
    context,
    title: 'Precio de ${product.name}',
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        final store = sheetContext.read<ShoppingCubit>().state.store(storeId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Anota un precio que viste en la página del súper o en la tienda, sin comprar.',
              style: Theme.of(sheetContext).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await pickStore(sheetContext, current: storeId);
                if (picked != null) setSheet(() => storeId = picked);
              },
              icon: const Icon(IconsaxPlusLinear.shop),
              label: Text(store?.name ?? 'Elegir súper'),
            ),
            if (store?.url != null)
              TextButton.icon(
                onPressed: () => openLink(store!.url!),
                icon: const Icon(IconsaxPlusLinear.global, size: 18),
                label: const Text('Abrir la página del súper'),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: NumberField(controller: price, label: 'Precio', prefix: '\$ ')),
                const SizedBox(width: 12),
                Expanded(child: NumberField(controller: qty, label: 'Por', suffix: product.unit)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Enlace del producto (opcional)'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final p = parseNumber(price.text);
                final q = parseNumber(qty.text) ?? 1;
                if (storeId == null || p == null || p <= 0 || q <= 0) return;
                await sheetContext
                    .read<ShoppingCubit>()
                    .addSighting(productId: product.id, storeId: storeId!, price: p, qty: q, url: url.text);
                if (sheetContext.mounted) Navigator.pop(sheetContext);
              },
              child: const Text('Guardar precio'),
            ),
          ],
        );
      },
    ),
  );
}

/// Anota lo que se venció o se botó.
Future<void> addWasteSheet(BuildContext context, PantryProduct product) {
  final qty = TextEditingController();
  return showShoppingSheet<void>(
    context,
    title: 'Se perdió ${product.name}',
    builder: (sheetContext) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('¿Cuánto se venció o se botó?', style: Theme.of(sheetContext).textTheme.bodyMedium),
        const SizedBox(height: 12),
        NumberField(controller: qty, label: 'Cantidad', suffix: product.unit, autofocus: true),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () async {
            final q = parseNumber(qty.text);
            if (q == null || q <= 0) return;
            await sheetContext.read<ShoppingCubit>().recordWaste(product.id, q);
            if (sheetContext.mounted) Navigator.pop(sheetContext);
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
}

/// Revisión rápida antes de comprar: cuánto queda de lo que debería sobrar.
Future<void> stockCheckSheet(BuildContext context, List<PantryProduct> products) {
  final state = context.read<ShoppingCubit>().state;
  final expected = {for (final p in products) p.id: state.stockOf(p).stock};
  final answers = <int, double>{};
  return showShoppingSheet<void>(
    context,
    title: '¿Cuánto te queda?',
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        final theme = Theme.of(sheetContext);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Corrige lo que la app cree que te sobra. Así aprende cuánto consumes de verdad.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            for (final p in products) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  ProductThumb(product: p, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(p.name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  Text(
                    'Esperado: ${formatQty(roundTo(expected[p.id]!, unitStep(p.unit) / 2))} ${p.unit}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (label, factor) in const [
                    ('Nada', 0.0),
                    ('Poco', 0.5),
                    ('Lo esperado', 1.0),
                    ('Mucho', 1.5)
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: answers[p.id] == roundTo(expected[p.id]! * factor, unitStep(p.unit) / 2),
                      onSelected: (_) => setSheet(
                        () => answers[p.id] = roundTo(expected[p.id]! * factor, unitStep(p.unit) / 2),
                      ),
                    ),
                  ActionChip(
                    avatar: const Icon(IconsaxPlusLinear.edit_2, size: 16),
                    label: Text(
                      answers[p.id] != null ? '${formatQty(answers[p.id]!)} ${p.unit}' : 'Exacto',
                    ),
                    onPressed: () async {
                      final exact = await _askNumber(sheetContext, p);
                      if (exact != null) setSheet(() => answers[p.id] = exact);
                    },
                  ),
                ],
              ),
            ],
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () async {
                if (answers.isNotEmpty) await sheetContext.read<ShoppingCubit>().recordCounts(answers);
                if (sheetContext.mounted) Navigator.pop(sheetContext);
              },
              child: Text(answers.isEmpty
                  ? 'Cerrar'
                  : 'Guardar ${answers.length} ${answers.length == 1 ? 'revisión' : 'revisiones'}'),
            ),
          ],
        );
      },
    ),
  );
}

Future<double?> _askNumber(BuildContext context, PantryProduct p) {
  final controller = TextEditingController();
  return showDialog<double>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('¿Cuánto queda de ${p.name}?'),
      content: NumberField(controller: controller, label: 'Cantidad', suffix: p.unit, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, parseNumber(controller.text)),
          child: const Text('Listo'),
        ),
      ],
    ),
  );
}

/// Los días de compra de cada frecuencia.
Future<void> scheduleSheet(BuildContext context) {
  var s = context.read<ShoppingCubit>().state.schedule;
  const weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
  return showShoppingSheet<void>(
    context,
    title: 'Tus días de compra',
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        final theme = Theme.of(sheetContext);
        Widget dayRow(String label, int value, ValueChanged<int> onChanged) => Row(
              children: [
                Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
                IconButton.filledTonal(
                  tooltip: 'Un día antes',
                  onPressed: value > 1 ? () => onChanged(value - 1) : null,
                  icon: const Icon(IconsaxPlusLinear.minus),
                ),
                SizedBox(
                  width: 44,
                  child: Text('$value', textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                ),
                IconButton.filledTonal(
                  tooltip: 'Un día después',
                  onPressed: value < 31 ? () => onChanged(value + 1) : null,
                  icon: const Icon(IconsaxPlusLinear.add),
                ),
              ],
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('SEMANAL', style: theme.textTheme.labelSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < 7; i++)
                  ChoiceChip(
                    label: Text(weekdays[i]),
                    selected: s.weeklyWeekday == i + 1,
                    onSelected: (_) => setSheet(() => s = ShoppingSchedule(
                          weeklyWeekday: i + 1,
                          biweeklyFirstDay: s.biweeklyFirstDay,
                          biweeklySecondDay: s.biweeklySecondDay,
                          monthlyDay: s.monthlyDay,
                        )),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text('QUINCENAL', style: theme.textTheme.labelSmall),
            dayRow(
                'Primer día',
                s.biweeklyFirstDay,
                (v) => setSheet(() => s = ShoppingSchedule(
                      weeklyWeekday: s.weeklyWeekday,
                      biweeklyFirstDay: v,
                      biweeklySecondDay: s.biweeklySecondDay,
                      monthlyDay: s.monthlyDay,
                    ))),
            dayRow(
                'Segundo día',
                s.biweeklySecondDay,
                (v) => setSheet(() => s = ShoppingSchedule(
                      weeklyWeekday: s.weeklyWeekday,
                      biweeklyFirstDay: s.biweeklyFirstDay,
                      biweeklySecondDay: v,
                      monthlyDay: s.monthlyDay,
                    ))),
            const SizedBox(height: 18),
            Text('MENSUAL', style: theme.textTheme.labelSmall),
            dayRow(
                'Día del mes',
                s.monthlyDay,
                (v) => setSheet(() => s = ShoppingSchedule(
                      weeklyWeekday: s.weeklyWeekday,
                      biweeklyFirstDay: s.biweeklyFirstDay,
                      biweeklySecondDay: s.biweeklySecondDay,
                      monthlyDay: v,
                    ))),
            const SizedBox(height: 6),
            Text('Si el mes es más corto, se usa su último día.', style: theme.textTheme.bodySmall),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                await sheetContext.read<ShoppingCubit>().saveSchedule(s);
                if (sheetContext.mounted) Navigator.pop(sheetContext);
              },
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    ),
  );
}
