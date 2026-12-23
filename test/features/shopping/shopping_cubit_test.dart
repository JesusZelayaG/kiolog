import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/domain/day.dart';
import 'package:kiolog/features/shopping/domain/shopping_logic.dart';
import 'package:kiolog/features/shopping/presentation/shopping_cubit.dart';

import '../../helpers/database_helper.dart';

void main() {
  late AppDatabase db;
  late ShoppingCubit cubit;

  setUp(() async {
    db = createTestDatabase();
    cubit = ShoppingCubit(db.shoppingDao, db.nutritionDao);
    await cubit.load();
  });
  tearDown(() async {
    await cubit.close();
    await db.close();
  });

  Future<PantryProduct> addChicken() async {
    await cubit.saveProduct(
      name: '  Pollo ',
      section: ShoppingSection.carnes,
      frequency: ShoppingFrequency.biweekly,
      unit: 'lb',
      usualQty: 4,
    );
    return cubit.state.products.single;
  }

  test('carga vacía queda lista', () {
    expect(cubit.state.status, ShoppingStatus.ready);
    expect(cubit.state.products, isEmpty);
    expect(cubit.state.config, isNotNull);
  });

  test('guarda un producto con el nombre limpio y lo edita', () async {
    final p = await addChicken();
    expect(p.name, 'Pollo');
    expect(p.frequency, 'biweekly');

    await cubit.saveProduct(
      id: p.id,
      name: 'Pechuga',
      section: ShoppingSection.carnes,
      frequency: ShoppingFrequency.weekly,
      unit: 'lb',
      usualQty: 3,
    );
    final edited = cubit.state.products.single;
    expect(edited.name, 'Pechuga');
    expect(edited.usualQty, 3);
    expect(edited.frequency, 'weekly');
  });

  test('la foto del producto se guarda y se puede quitar', () async {
    await cubit.saveProduct(
      name: 'Avena',
      section: ShoppingSection.granos,
      frequency: ShoppingFrequency.monthly,
      unit: 'paquete',
      usualQty: 2,
      photo: Uint8List.fromList([1, 2, 3]),
    );
    final p = cubit.state.products.single;
    expect(p.photoId, isNotNull);

    await cubit.saveProduct(
      id: p.id,
      name: p.name,
      section: ShoppingSection.granos,
      frequency: ShoppingFrequency.monthly,
      unit: 'paquete',
      usualQty: 2,
      removePhoto: true,
    );
    expect(cubit.state.products.single.photoId, isNull);
  });

  test('terminar una compra guarda cantidad, precio, súper y lo sugerido', () async {
    final p = await addChicken();
    final store = await cubit.saveStore(name: 'Súper Norte', url: '  ');
    expect(cubit.state.store(store)!.url, isNull, reason: 'un enlace vacío no se guarda');

    await cubit.finishTrip(storeId: store, lines: [
      (productId: p.id, qty: 5, price: 12.0, suggestedQty: 4, photo: null),
    ]);
    final line = cubit.state.purchases.single;
    expect(line.day, todayUtcDay());
    expect(line.storeId, store);
    expect(line.qty, 5);
    expect(line.price, 12.0);
    expect(line.suggestedQty, 4);
    // Lo comprado queda en casa.
    expect(cubit.state.stockOf(p).stock, closeTo(5, 0.5));
  });

  test('una revisión de lo que queda manda sobre la estimación', () async {
    final p = await addChicken();
    await cubit.finishTrip(lines: [(productId: p.id, qty: 4, price: null, suggestedQty: 4, photo: null)]);
    await cubit.recordCounts({p.id: 1});
    expect(cubit.state.stockOf(p).stock, closeTo(1, 0.01));
  });

  test('lo que se pierde se descuenta y aparece como pérdida', () async {
    final p = await addChicken();
    await cubit.finishTrip(lines: [(productId: p.id, qty: 4, price: 8, suggestedQty: 4, photo: null)]);
    await cubit.recordWaste(p.id, 1);
    expect(cubit.state.waste.single.qty, 1);
    expect(cubit.state.stockOf(p).stock, closeTo(3, 0.5));
  });

  test('precios vistos se anotan y se borran', () async {
    final p = await addChicken();
    final store = await cubit.saveStore(name: 'Súper Centro');
    await cubit.addSighting(productId: p.id, storeId: store!, price: 2.5, qty: 1, url: 'www.ejemplo.com/pollo');
    final s = cubit.state.seen.single;
    expect(s.price, 2.5);
    expect(s.url, 'www.ejemplo.com/pollo');

    await cubit.deleteSighting(cubit.state.sightings.single.id);
    expect(cubit.state.seen, isEmpty);
  });

  test('ajustar la cantidad habitual y archivar', () async {
    final p = await addChicken();
    await cubit.setUsualQty(p, 3);
    expect(cubit.state.products.single.usualQty, 3);

    await cubit.setArchived(cubit.state.products.single, true);
    expect(cubit.state.activeProducts, isEmpty);
    expect(cubit.state.products, hasLength(1));
  });

  test('borrar un producto borra su historial', () async {
    final p = await addChicken();
    final store = await cubit.saveStore(name: 'Súper Norte');
    await cubit.finishTrip(storeId: store, lines: [(productId: p.id, qty: 4, price: 9, suggestedQty: 4, photo: null)]);
    await cubit.addSighting(productId: p.id, storeId: store!, price: 2, qty: 1);
    await cubit.recordWaste(p.id, 1);

    await cubit.deleteProduct(p.id);
    expect(cubit.state.products, isEmpty);
    expect(cubit.state.purchases, isEmpty);
    expect(cubit.state.sightings, isEmpty);
    expect(cubit.state.stockEvents, isEmpty);
  });

  test('los días de compra se guardan', () async {
    await cubit.saveSchedule(const ShoppingSchedule(
      weeklyWeekday: DateTime.wednesday,
      biweeklyFirstDay: 14,
      biweeklySecondDay: 28,
      monthlyDay: 5,
    ));
    final s = cubit.state.schedule;
    expect(s.weeklyWeekday, DateTime.wednesday);
    expect([s.biweeklyFirstDay, s.biweeklySecondDay, s.monthlyDay], [14, 28, 5]);
  });
}
