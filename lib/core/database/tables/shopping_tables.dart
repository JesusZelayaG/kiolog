import 'package:drift/drift.dart';

import 'nutrition_tables.dart';

// Lista de compras. Las fotos de productos y de etiquetas de precio van en
// MealPhotos, el mismo almacén de fotos de la app: el álbum de comidas solo
// muestra las que cuelgan de un registro de comida, así que no se mezclan.

/// Un súper donde compras o ves precios.
class ShoppingStores extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// La página del súper, para abrirla desde la app.
  TextColumn get url => text().nullable()();
}

/// Un producto de la despensa, lo que sueles comprar.
class PantryProducts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// Ver ShoppingSection: frutas, carnes, lacteos, granos, proteinas, panaderia,
  /// bebidas, limpieza, otros.
  TextColumn get section => text()();

  /// weekly | biweekly | monthly
  TextColumn get frequency => text()();

  /// La unidad en que se cuenta siempre: lb, kg, unidad, cartón, bolsa…
  TextColumn get unit => text()();

  /// Cuánto compras normalmente en cada compra de su frecuencia.
  RealColumn get usualQty => real()();
  IntColumn get photoId => integer().nullable().references(MealPhotos, #id)();

  /// Ya no se compra: sale de la lista pero guarda su historial.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
}

/// Una compra terminada: un viaje al súper.
class ShoppingTrips extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// El día, como medianoche UTC del día local (ver core/domain/day.dart).
  DateTimeColumn get day => dateTime()();
  IntColumn get storeId => integer().nullable().references(ShoppingStores, #id)();
}

/// Lo que se compró de un producto en una compra.
class PurchaseItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get tripId => integer().references(ShoppingTrips, #id)();
  IntColumn get productId => integer().references(PantryProducts, #id)();

  /// En la unidad del producto.
  RealColumn get qty => real()();

  /// Lo que se pagó por toda la línea, no por unidad.
  RealColumn get price => real().nullable()();

  /// Lo que la lista sugería comprar, para saber si se compró de más.
  RealColumn get suggestedQty => real().nullable()();

  /// Foto de la etiqueta de precio.
  IntColumn get photoId => integer().nullable().references(MealPhotos, #id)();
}

/// Un precio visto sin comprar, en la página del súper o en la tienda.
class PriceSightings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(PantryProducts, #id)();
  IntColumn get storeId => integer().references(ShoppingStores, #id)();
  DateTimeColumn get day => dateTime()();

  /// El precio de [qty] unidades del producto.
  RealColumn get price => real()();
  RealColumn get qty => real().withDefault(const Constant(1.0))();

  /// La página del producto, para volver a revisarlo.
  TextColumn get url => text().nullable()();
}

/// Correcciones del inventario estimado.
class StockEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(PantryProducts, #id)();
  DateTimeColumn get at => dateTime()();

  /// count: "me quedan [qty]". waste: "se perdieron [qty]".
  TextColumn get kind => text()();
  RealColumn get qty => real()();
}

/// Los días de compra. Una sola fila.
class ShoppingConfig extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 1 = lunes … 7 = domingo.
  IntColumn get weeklyWeekday => integer().withDefault(const Constant(6))();

  /// Los dos días de la quincena. 30 en febrero es el último día del mes.
  IntColumn get biweeklyFirstDay => integer().withDefault(const Constant(15))();
  IntColumn get biweeklySecondDay => integer().withDefault(const Constant(30))();
  IntColumn get monthlyDay => integer().withDefault(const Constant(1))();
}
