import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kiolog/core/dao/nutrition_dao.dart';
import 'package:kiolog/core/dao/shopping_dao.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/domain/day.dart';

import '../domain/shopping_logic.dart';
import '../domain/shopping_stats.dart';

enum ShoppingStatus { loading, ready, failure }

/// Una línea del modo compra antes de guardarla.
typedef TripLine = ({int productId, double qty, double? price, double? suggestedQty, Uint8List? photo});

/// Todo lo de la lista de compras, leído de una vez: son pocos datos.
class ShoppingState extends Equatable {
  const ShoppingState({
    this.status = ShoppingStatus.loading,
    this.products = const [],
    this.stores = const [],
    this.schedule = const ShoppingSchedule(),
    this.config,
    this.purchases = const [],
    this.sightings = const [],
    this.stockEvents = const [],
    this.plans = const [],
  });

  final ShoppingStatus status;
  final List<PantryProduct> products;
  final List<ShoppingStore> stores;
  final ShoppingSchedule schedule;
  final ShoppingConfigData? config;
  final List<PurchaseLine> purchases;
  final List<PriceSighting> sightings;
  final List<StockEvent> stockEvents;
  final List<PlanPeriod> plans;

  List<PantryProduct> get activeProducts => products.where((p) => !p.archived).toList();

  PantryProduct? product(int id) => products.where((p) => p.id == id).firstOrNull;

  ShoppingStore? store(int? id) => id == null ? null : stores.where((s) => s.id == id).firstOrNull;

  List<PriceSeen> get seen => [
        for (final s in sightings)
          (day: s.day.toUtc(), productId: s.productId, storeId: s.storeId, price: s.price, qty: s.qty, url: s.url),
      ];

  List<WasteLine> get waste => [
        for (final e in stockEvents)
          if (e.kind == 'waste') (at: e.at.toUtc(), productId: e.productId, qty: e.qty),
      ];

  /// El inventario estimado de un producto, hoy.
  StockSummary stockOf(PantryProduct p, {DateTime? now}) {
    final frequency = ShoppingFrequency.fromId(p.frequency);
    return estimateStock(
      entries: [
        for (final l in purchases)
          if (l.productId == p.id) (at: l.day, kind: StockEntryKind.purchase, qty: l.qty),
        for (final e in stockEvents)
          if (e.productId == p.id)
            (at: e.at.toUtc(), kind: e.kind == 'waste' ? StockEntryKind.waste : StockEntryKind.count, qty: e.qty),
      ],
      defaultRatePerDay: p.usualQty / frequency.cycleDays,
      now: now ?? DateTime.now().toUtc(),
    );
  }

  /// Qué comprar de [p] en [shoppingDay].
  BuySuggestion suggestionFor(PantryProduct p, DateTime shoppingDay) => suggestPurchase(
        usualQty: p.usualQty,
        unit: p.unit,
        stock: stockOf(p),
        today: todayUtcDay(),
        shoppingDay: shoppingDay,
      );

  @override
  List<Object?> get props => [status, products, stores, schedule, config, purchases, sightings, stockEvents, plans];
}

/// Lee y cambia la lista de compras. Cada cambio vuelve a leer todo.
class ShoppingCubit extends Cubit<ShoppingState> {
  ShoppingCubit(this._dao, this._nutrition) : super(const ShoppingState());

  final ShoppingDao _dao;
  final NutritionDao _nutrition;

  Future<void> load() => _run(() async {});

  // ── Productos ────────────────────────────────────────────────────────────

  Future<void> saveProduct({
    int? id,
    required String name,
    required ShoppingSection section,
    required ShoppingFrequency frequency,
    required String unit,
    required double usualQty,
    Uint8List? photo,
    bool removePhoto = false,
  }) =>
      _run(() async {
        final existing = id == null ? null : state.product(id);
        var photoId = removePhoto ? null : existing?.photoId;
        if (photo != null) photoId = await _nutrition.insertPhoto(photo);
        if (existing == null) {
          await _dao.insertProduct(PantryProductsCompanion.insert(
            name: name.trim(),
            section: section.id,
            frequency: frequency.id,
            unit: unit.trim(),
            usualQty: usualQty,
            photoId: Value(photoId),
            createdAt: DateTime.now(),
          ));
        } else {
          await _dao.updateProduct(existing.copyWith(
            name: name.trim(),
            section: section.id,
            frequency: frequency.id,
            unit: unit.trim(),
            usualQty: usualQty,
            photoId: Value(photoId),
          ));
        }
      });

  Future<void> setUsualQty(PantryProduct p, double qty) =>
      _run(() => _dao.updateProduct(p.copyWith(usualQty: qty)));

  Future<void> setArchived(PantryProduct p, bool archived) =>
      _run(() => _dao.updateProduct(p.copyWith(archived: archived)));

  Future<void> deleteProduct(int id) => _run(() => _dao.deleteProduct(id));

  // ── Súper ────────────────────────────────────────────────────────────────

  /// Guarda un súper y devuelve su id.
  Future<int?> saveStore({int? id, required String name, String? url}) async {
    int? result;
    await _run(() async {
      final cleanUrl = url == null || url.trim().isEmpty ? null : url.trim();
      if (id == null) {
        result = await _dao.insertStore(ShoppingStoresCompanion.insert(name: name.trim(), url: Value(cleanUrl)));
      } else {
        await _dao.updateStore(ShoppingStore(id: id, name: name.trim(), url: cleanUrl));
        result = id;
      }
    });
    return result;
  }

  // ── Compras, precios e inventario ────────────────────────────────────────

  Future<void> finishTrip({int? storeId, required List<TripLine> lines}) => _run(() async {
        final items = <PurchaseItemsCompanion>[];
        for (final l in lines) {
          final photoId = l.photo == null ? null : await _nutrition.insertPhoto(l.photo!);
          items.add(PurchaseItemsCompanion.insert(
            tripId: 0,
            productId: l.productId,
            qty: l.qty,
            price: Value(l.price),
            suggestedQty: Value(l.suggestedQty),
            photoId: Value(photoId),
          ));
        }
        await _dao.insertTrip(day: todayUtcDay(), storeId: storeId, items: items);
      });

  Future<void> addSighting({
    required int productId,
    required int storeId,
    required double price,
    required double qty,
    String? url,
  }) =>
      _run(() => _dao.insertSighting(PriceSightingsCompanion.insert(
            productId: productId,
            storeId: storeId,
            day: todayUtcDay(),
            price: price,
            qty: Value(qty),
            url: Value(url == null || url.trim().isEmpty ? null : url.trim()),
          )));

  Future<void> deleteSighting(int id) => _run(() => _dao.deleteSighting(id));

  /// "Me quedan [qty]" de cada producto.
  Future<void> recordCounts(Map<int, double> counts) => _run(() async {
        final now = DateTime.now().toUtc();
        for (final entry in counts.entries) {
          await _dao.insertStockEvent(
            StockEventsCompanion.insert(productId: entry.key, at: now, kind: 'count', qty: entry.value),
          );
        }
      });

  Future<void> recordWaste(int productId, double qty) => _run(() => _dao.insertStockEvent(
        StockEventsCompanion.insert(productId: productId, at: DateTime.now().toUtc(), kind: 'waste', qty: qty),
      ));

  Future<void> saveSchedule(ShoppingSchedule s) => _run(() async {
        final config = state.config ?? await _dao.getConfig();
        await _dao.saveConfig(config.copyWith(
          weeklyWeekday: s.weeklyWeekday,
          biweeklyFirstDay: s.biweeklyFirstDay,
          biweeklySecondDay: s.biweeklySecondDay,
          monthlyDay: s.monthlyDay,
        ));
      });

  Future<void> _run(Future<void> Function() change) async {
    try {
      await change();
      final config = await _dao.getConfig();
      final plans = await _nutrition.getMealPlans();
      emit(ShoppingState(
        status: ShoppingStatus.ready,
        products: await _dao.getProducts(),
        stores: await _dao.getStores(),
        config: config,
        schedule: ShoppingSchedule(
          weeklyWeekday: config.weeklyWeekday,
          biweeklyFirstDay: config.biweeklyFirstDay,
          biweeklySecondDay: config.biweeklySecondDay,
          monthlyDay: config.monthlyDay,
        ),
        purchases: [
          for (final r in await _dao.getPurchases())
            (
              day: r.day.toUtc(),
              productId: r.item.productId,
              storeId: r.storeId,
              qty: r.item.qty,
              price: r.item.price,
              suggestedQty: r.item.suggestedQty,
            ),
        ],
        sightings: await _dao.getSightings(),
        stockEvents: await _dao.getStockEvents(),
        plans: [
          for (final p in plans)
            (
              name: p.name,
              start: utcDayOf((p.periodStart ?? p.createdAt).toLocal()),
              end: p.periodEnd == null ? null : utcDayOf(p.periodEnd!.toLocal()),
            ),
        ],
      ));
    } catch (_) {
      emit(ShoppingState(status: ShoppingStatus.failure, products: state.products));
    }
  }
}
