import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables/shopping_tables.dart';

part 'shopping_dao.g.dart';

/// Una línea de compra con el día y el súper de su compra.
typedef PurchaseRow = ({PurchaseItem item, DateTime day, int? storeId});

@DriftAccessor(tables: [
  ShoppingStores,
  PantryProducts,
  ShoppingTrips,
  PurchaseItems,
  PriceSightings,
  StockEvents,
  ShoppingConfig,
])
class ShoppingDao extends DatabaseAccessor<AppDatabase> with _$ShoppingDaoMixin {
  ShoppingDao(super.db);

  // ── Productos ────────────────────────────────────────────────────────────

  Future<List<PantryProduct>> getProducts() =>
      (select(pantryProducts)..orderBy([(t) => OrderingTerm.asc(t.name)])).get();

  Future<int> insertProduct(PantryProductsCompanion product) => into(pantryProducts).insert(product);

  Future<bool> updateProduct(PantryProduct product) => update(pantryProducts).replace(product);

  /// Borra el producto y todo su historial.
  Future<void> deleteProduct(int id) => transaction(() async {
        await (delete(purchaseItems)..where((t) => t.productId.equals(id))).go();
        await (delete(priceSightings)..where((t) => t.productId.equals(id))).go();
        await (delete(stockEvents)..where((t) => t.productId.equals(id))).go();
        await (delete(pantryProducts)..where((t) => t.id.equals(id))).go();
        // Las compras que se quedaron sin líneas ya no dicen nada.
        await customStatement(
          'DELETE FROM shopping_trips WHERE id NOT IN (SELECT DISTINCT trip_id FROM purchase_items)',
        );
      });

  // ── Súper ────────────────────────────────────────────────────────────────

  Future<List<ShoppingStore>> getStores() =>
      (select(shoppingStores)..orderBy([(t) => OrderingTerm.asc(t.name)])).get();

  Future<int> insertStore(ShoppingStoresCompanion store) => into(shoppingStores).insert(store);

  Future<bool> updateStore(ShoppingStore store) => update(shoppingStores).replace(store);

  // ── Compras ──────────────────────────────────────────────────────────────

  /// Guarda una compra con sus líneas y devuelve su id.
  Future<int> insertTrip({
    required DateTime day,
    int? storeId,
    required List<PurchaseItemsCompanion> items,
  }) =>
      transaction(() async {
        final tripId = await into(shoppingTrips).insert(
          ShoppingTripsCompanion.insert(day: day, storeId: Value(storeId)),
        );
        for (final item in items) {
          await into(purchaseItems).insert(item.copyWith(tripId: Value(tripId)));
        }
        return tripId;
      });

  /// Todas las líneas de compra, de la más antigua a la más reciente.
  Future<List<PurchaseRow>> getPurchases() async {
    final q = select(purchaseItems).join([
      innerJoin(shoppingTrips, shoppingTrips.id.equalsExp(purchaseItems.tripId)),
    ])
      ..orderBy([OrderingTerm.asc(shoppingTrips.day), OrderingTerm.asc(purchaseItems.id)]);
    return [
      for (final row in await q.get())
        (
          item: row.readTable(purchaseItems),
          day: row.readTable(shoppingTrips).day,
          storeId: row.readTable(shoppingTrips).storeId,
        ),
    ];
  }

  // ── Precios vistos ───────────────────────────────────────────────────────

  Future<int> insertSighting(PriceSightingsCompanion sighting) => into(priceSightings).insert(sighting);

  Future<List<PriceSighting>> getSightings() =>
      (select(priceSightings)..orderBy([(t) => OrderingTerm.asc(t.day)])).get();

  Future<int> deleteSighting(int id) => (delete(priceSightings)..where((t) => t.id.equals(id))).go();

  // ── Inventario ───────────────────────────────────────────────────────────

  Future<int> insertStockEvent(StockEventsCompanion event) => into(stockEvents).insert(event);

  Future<List<StockEvent>> getStockEvents() =>
      (select(stockEvents)..orderBy([(t) => OrderingTerm.asc(t.at)])).get();

  // ── Días de compra ───────────────────────────────────────────────────────

  Future<ShoppingConfigData> getConfig() async {
    final existing = await (select(shoppingConfig)..limit(1)).getSingleOrNull();
    if (existing != null) return existing;
    final id = await into(shoppingConfig).insert(const ShoppingConfigCompanion());
    return (select(shoppingConfig)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<bool> saveConfig(ShoppingConfigData config) => update(shoppingConfig).replace(config);
}
