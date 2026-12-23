import 'package:drift/drift.dart' hide isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:kiolog/core/database/app_database.dart';
import '../helpers/database_helper.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = createTestDatabase());
  tearDown(() async => db.close());

  Future<int> product(String name) => db.shoppingDao.insertProduct(PantryProductsCompanion.insert(
        name: name,
        section: 'carnes',
        frequency: 'biweekly',
        unit: 'lb',
        usualQty: 3,
        createdAt: DateTime.utc(2026, 12, 1),
      ));

  test('la configuración se crea con los días por defecto', () async {
    final c = await db.shoppingDao.getConfig();
    expect((c.weeklyWeekday, c.biweeklyFirstDay, c.biweeklySecondDay, c.monthlyDay), (6, 15, 30, 1));
    await db.shoppingDao.saveConfig(c.copyWith(weeklyWeekday: 3));
    expect((await db.shoppingDao.getConfig()).weeklyWeekday, 3);
  });

  test('una compra guarda sus líneas con el día y el súper', () async {
    final pollo = await product('Pollo');
    final store = await db.shoppingDao.insertStore(ShoppingStoresCompanion.insert(name: 'Súper A'));
    await db.shoppingDao.insertTrip(
      day: DateTime.utc(2026, 12, 15),
      storeId: store,
      items: [
        PurchaseItemsCompanion.insert(
          tripId: 0,
          productId: pollo,
          qty: 5,
          price: const Value(11.5),
          suggestedQty: const Value(3),
        ),
      ],
    );
    final rows = await db.shoppingDao.getPurchases();
    expect(rows, hasLength(1));
    expect(rows.single.storeId, store);
    expect(rows.single.item.qty, 5);
    expect(rows.single.day.toUtc(), DateTime.utc(2026, 12, 15));
  });

  test('borrar un producto borra su historial y las compras vacías', () async {
    final pollo = await product('Pollo');
    final arroz = await product('Arroz');
    final store = await db.shoppingDao.insertStore(ShoppingStoresCompanion.insert(name: 'Súper A'));
    await db.shoppingDao.insertTrip(day: DateTime.utc(2026, 12, 1), items: [
      PurchaseItemsCompanion.insert(tripId: 0, productId: pollo, qty: 3),
    ]);
    await db.shoppingDao.insertTrip(day: DateTime.utc(2026, 12, 2), items: [
      PurchaseItemsCompanion.insert(tripId: 0, productId: pollo, qty: 3),
      PurchaseItemsCompanion.insert(tripId: 0, productId: arroz, qty: 1),
    ]);
    await db.shoppingDao.insertSighting(PriceSightingsCompanion.insert(
      productId: pollo,
      storeId: store,
      day: DateTime.utc(2026, 12, 3),
      price: 2.3,
    ));
    await db.shoppingDao.insertStockEvent(StockEventsCompanion.insert(
      productId: pollo,
      at: DateTime.utc(2026, 12, 4),
      kind: 'count',
      qty: 1,
    ));

    await db.shoppingDao.deleteProduct(pollo);

    final rows = await db.shoppingDao.getPurchases();
    expect(rows.map((r) => r.item.productId), [arroz]);
    expect(await db.shoppingDao.getSightings(), isEmpty);
    expect(await db.shoppingDao.getStockEvents(), isEmpty);
    expect(await db.select(db.shoppingTrips).get(), hasLength(1));
  });
}
