import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/shared/widgets/entrance.dart';
import 'package:kiolog/shared/widgets/meal_photo.dart';
import 'package:kiolog/shared/widgets/themed_page.dart';
import 'package:kiolog/shared/widgets/vitality_card.dart';

import '../../domain/shopping_logic.dart';
import '../shopping_cubit.dart';
import '../widgets/shopping_widgets.dart';
import 'product_page.dart';

/// Todos los productos que sueles comprar, por sección.
class PantryPage extends StatelessWidget {
  const PantryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ThemedPage(
      child: BlocBuilder<ShoppingCubit, ShoppingState>(
        builder: (context, state) {
          final theme = Theme.of(context);
          final active = state.activeProducts;
          final archived = state.products.where((p) => p.archived).toList();
          final bySection = <ShoppingSection, List<PantryProduct>>{};
          for (final p in active) {
            bySection.putIfAbsent(ShoppingSection.fromId(p.section), () => []).add(p);
          }
          final items = <Widget>[
            const ShoppingHeader(kicker: 'Lista de compras', title: 'Despensa'),
            FilledButton.icon(
              onPressed: () => editProductSheet(context),
              icon: const Icon(IconsaxPlusLinear.add),
              label: const Text('Agregar producto'),
            ),
            if (active.isEmpty)
              VitalityCard(
                child: Text(
                  'Aún no hay productos. Agrega lo que compras siempre: frutas, carnes, arroz, limpieza…',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            for (final section in ShoppingSection.values)
              if (bySection[section] case final products?)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionLabel(section.label),
                    const SizedBox(height: 6),
                    VitalityCard(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(children: [for (final p in products) _ProductRow(product: p)]),
                    ),
                  ],
                ),
            if (archived.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionLabel('Ya no los compras'),
                  const SizedBox(height: 6),
                  VitalityCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [for (final p in archived) _ProductRow(product: p)]),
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
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product});

  final PantryProduct product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = product;
    return ListTile(
      onTap: () => pushShopping(context, ProductPage(productId: p.id)),
      leading: ProductThumb(product: p),
      title: Text(p.name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
      subtitle: Text(
        '${ShoppingFrequency.fromId(p.frequency).label} · ${formatQty(p.usualQty)} ${p.unit}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: IconButton(
        tooltip: 'Editar ${p.name}',
        icon: const Icon(IconsaxPlusLinear.edit_2, size: 20),
        onPressed: () => editProductSheet(context, product: p),
      ),
    );
  }
}

/// Crea o corrige un producto de la despensa.
Future<void> editProductSheet(BuildContext context, {PantryProduct? product}) {
  final name = TextEditingController(text: product?.name);
  final qty = TextEditingController(text: product == null ? '' : formatQty(product.usualQty));
  final customUnit = TextEditingController();
  var section = product == null ? ShoppingSection.frutas : ShoppingSection.fromId(product.section);
  var frequency = product == null ? section.suggestedFrequency : ShoppingFrequency.fromId(product.frequency);
  var frequencyTouched = product != null;
  var unit = product?.unit ?? 'lb';
  if (!shoppingUnits.contains(unit)) customUnit.text = unit;
  Uint8List? photo;
  var removePhoto = false;

  return showShoppingSheet<void>(
    context,
    title: product == null ? 'Nuevo producto' : 'Editar producto',
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        final theme = Theme.of(sheetContext);
        final cs = theme.colorScheme;
        final hasPhoto = photo != null || (!removePhoto && product?.photoId != null);
        final effectiveUnit = customUnit.text.trim().isNotEmpty ? customUnit.text.trim() : unit;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () async {
                    final choice = await pickMealPhoto(sheetContext, title: 'Foto del producto', canRemove: hasPhoto);
                    setSheet(() {
                      if (choice is PhotoPicked) {
                        photo = choice.bytes;
                        removePhoto = false;
                      } else if (choice is PhotoRemoved) {
                        photo = null;
                        removePhoto = true;
                      }
                    });
                  },
                  child: Semantics(
                    button: true,
                    label: hasPhoto ? 'Cambiar foto' : 'Agregar foto',
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: photo != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Image.memory(photo!, fit: BoxFit.cover),
                            )
                          : hasPhoto
                              ? MealPhotoImage(photoId: product!.photoId!, width: 72, height: 72, radius: 18)
                              : DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(IconsaxPlusLinear.camera, color: cs.onSurfaceVariant),
                                ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: TextField(
                    controller: name,
                    autofocus: product == null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Pechuga de pollo'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text('SECCIÓN', style: theme.textTheme.labelSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in ShoppingSection.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: section == s,
                    onSelected: (_) => setSheet(() {
                      section = s;
                      // La frecuencia sigue a la sección hasta que se elige a mano.
                      if (!frequencyTouched) frequency = s.suggestedFrequency;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text('CADA CUÁNTO LO COMPRAS', style: theme.textTheme.labelSmall),
            const SizedBox(height: 8),
            GradientSegmented<ShoppingFrequency>(
              value: frequency,
              small: true,
              options: {for (final f in ShoppingFrequency.values) f: f.label},
              onChanged: (f) => setSheet(() {
                frequency = f;
                frequencyTouched = true;
              }),
            ),
            const SizedBox(height: 18),
            Text('UNIDAD', style: theme.textTheme.labelSmall),
            const SizedBox(height: 4),
            Text(
              'Cuenta siempre en la misma unidad, para que la app sume bien lo que sobra.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final u in shoppingUnits)
                  ChoiceChip(
                    label: Text(u),
                    selected: customUnit.text.trim().isEmpty && unit == u,
                    onSelected: (_) => setSheet(() {
                      unit = u;
                      customUnit.clear();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: customUnit,
              onChanged: (_) => setSheet(() {}),
              decoration: const InputDecoration(labelText: 'Otra unidad (opcional)', hintText: 'manojo, docena…'),
            ),
            const SizedBox(height: 14),
            NumberField(
              controller: qty,
              label: 'Cuánto compras cada vez',
              suffix: effectiveUnit,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final q = parseNumber(qty.text);
                if (name.text.trim().isEmpty || q == null || q <= 0) return;
                await sheetContext.read<ShoppingCubit>().saveProduct(
                      id: product?.id,
                      name: name.text,
                      section: section,
                      frequency: frequency,
                      unit: effectiveUnit,
                      usualQty: q,
                      photo: photo,
                      removePhoto: removePhoto,
                    );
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
