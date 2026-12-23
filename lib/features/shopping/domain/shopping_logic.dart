import 'dart:math' as math;

// La lógica de la lista de compras, sin base de datos ni Flutter.
// Todos los días son medianoche UTC del día local (ver core/domain/day.dart).

/// Cada cuánto se compra un producto.
enum ShoppingFrequency {
  weekly('weekly', 'Semanal', 7),
  biweekly('biweekly', 'Quincenal', 365.25 / 24),
  monthly('monthly', 'Mensual', 365.25 / 12);

  const ShoppingFrequency(this.id, this.label, this.cycleDays);

  final String id;
  final String label;

  /// Los días que dura en promedio un ciclo.
  final double cycleDays;

  static ShoppingFrequency fromId(String id) =>
      values.firstWhere((f) => f.id == id, orElse: () => ShoppingFrequency.weekly);
}

/// Las secciones del súper, en el orden en que suelen recorrerse. Cada una
/// sugiere una frecuencia al crear un producto.
enum ShoppingSection {
  frutas('frutas', 'Frutas y verduras', ShoppingFrequency.weekly),
  panaderia('panaderia', 'Panadería', ShoppingFrequency.weekly),
  lacteos('lacteos', 'Lácteos y huevos', ShoppingFrequency.weekly),
  carnes('carnes', 'Carnes y pescado', ShoppingFrequency.biweekly),
  proteinas('proteinas', 'Proteínas y suplementos', ShoppingFrequency.monthly),
  granos('granos', 'Granos, arroz y pastas', ShoppingFrequency.monthly),
  bebidas('bebidas', 'Bebidas', ShoppingFrequency.biweekly),
  limpieza('limpieza', 'Limpieza y hogar', ShoppingFrequency.monthly),
  otros('otros', 'Otros', ShoppingFrequency.biweekly);

  const ShoppingSection(this.id, this.label, this.suggestedFrequency);

  final String id;
  final String label;
  final ShoppingFrequency suggestedFrequency;

  static ShoppingSection fromId(String id) =>
      values.firstWhere((s) => s.id == id, orElse: () => ShoppingSection.otros);
}

/// Las unidades que se ofrecen al crear un producto; se puede escribir otra.
const shoppingUnits = ['lb', 'kg', 'unidad', 'cartón', 'bolsa', 'paquete', 'litro', 'galón', 'lata', 'frasco'];

/// De cuánto en cuánto se redondea: media libra, un cartón entero.
double unitStep(String unit) => const {'lb', 'kg', 'litro', 'l', 'galón'}.contains(unit.toLowerCase()) ? 0.5 : 1;

/// Redondea hacia arriba al múltiplo de [step] (con tolerancia para no
/// convertir 2.0000001 en 2.5).
double roundUpTo(double value, double step) => (value / step - 1e-6).ceil() * step;

double roundTo(double value, double step) => (value / step).round() * step;

/// Los días de compra de cada frecuencia.
class ShoppingSchedule {
  const ShoppingSchedule({
    this.weeklyWeekday = DateTime.saturday,
    this.biweeklyFirstDay = 15,
    this.biweeklySecondDay = 30,
    this.monthlyDay = 1,
  });

  final int weeklyWeekday;
  final int biweeklyFirstDay;
  final int biweeklySecondDay;
  final int monthlyDay;

  static int _daysIn(int year, int month) => DateTime.utc(year, month + 1, 0).day;

  /// El día [day] del mes, o el último si el mes es más corto.
  static DateTime _dayOfMonth(int year, int month, int day) =>
      DateTime.utc(year, month, math.min(day, _daysIn(year, month)));

  /// El próximo día de compra de [frequency], contando [from] mismo.
  DateTime nextDate(ShoppingFrequency frequency, DateTime from) {
    final d = DateTime.utc(from.year, from.month, from.day);
    switch (frequency) {
      case ShoppingFrequency.weekly:
        return d.add(Duration(days: (weeklyWeekday - d.weekday + 7) % 7));
      case ShoppingFrequency.biweekly:
        final days = [biweeklyFirstDay, biweeklySecondDay]..sort();
        for (final month in [d.month, d.month + 1]) {
          for (final day in days) {
            final candidate = _dayOfMonth(d.year, month, day);
            if (!candidate.isBefore(d)) return candidate;
          }
        }
        return _dayOfMonth(d.year, d.month + 2, days.first);
      case ShoppingFrequency.monthly:
        final thisMonth = _dayOfMonth(d.year, d.month, monthlyDay);
        return thisMonth.isBefore(d) ? _dayOfMonth(d.year, d.month + 1, monthlyDay) : thisMonth;
    }
  }

  /// Las frecuencias que tocan en [day].
  Set<ShoppingFrequency> dueOn(DateTime day) => {
        for (final f in ShoppingFrequency.values)
          if (nextDate(f, day) == DateTime.utc(day.year, day.month, day.day)) f,
      };

  /// El próximo día en que toca alguna compra de [used] (por defecto, todas),
  /// desde [from]. Las frecuencias sin productos no cuentan.
  DateTime nextShoppingDay(DateTime from, {Set<ShoppingFrequency>? used}) {
    final frequencies = used == null || used.isEmpty ? ShoppingFrequency.values : used;
    return frequencies.map((f) => nextDate(f, from)).reduce((a, b) => a.isBefore(b) ? a : b);
  }
}

// ── Inventario estimado ──────────────────────────────────────────────────────

enum StockEntryKind { purchase, count, waste }

/// Algo que cambió cuánto hay de un producto.
typedef StockEntry = ({DateTime at, StockEntryKind kind, double qty});

/// Lo que se sabe del inventario de un producto.
class StockSummary {
  const StockSummary({
    required this.stock,
    required this.ratePerDay,
    required this.learnedRatePerDay,
    required this.series,
  });

  /// Cuánto queda ahora, estimado.
  final double stock;

  /// Lo que se consume por día: el aprendido o, si no hay, el de la cantidad habitual.
  final double ratePerDay;

  /// El consumo medido con las revisiones, o null si aún no hay suficientes.
  final double? learnedRatePerDay;

  /// Cuánto había en cada momento, para la gráfica.
  final List<({DateTime at, double stock})> series;
}

double _daysBetween(DateTime a, DateTime b) => b.difference(a).inMinutes / (60 * 24);

/// Estima el inventario de un producto con sus compras, revisiones y
/// desperdicio. Antes de la primera compra se supone que no había nada.
///
/// El consumo se aprende de las revisiones: entre una revisión (o la primera
/// compra) y la siguiente, lo consumido es lo que había, más lo comprado,
/// menos lo perdido, menos lo que quedó.
StockSummary estimateStock({
  required List<StockEntry> entries,
  required double defaultRatePerDay,
  required DateTime now,
}) {
  final sorted = [...entries]..sort((a, b) => a.at.compareTo(b.at));

  // 1. Aprender el consumo.
  final observed = <double>[];
  DateTime? knownAt;
  var knownStock = 0.0;
  var added = 0.0;
  for (final e in sorted) {
    switch (e.kind) {
      case StockEntryKind.purchase:
        knownAt ??= e.at;
        added += e.qty;
      case StockEntryKind.waste:
        added -= e.qty;
      case StockEntryKind.count:
        if (knownAt != null) {
          final days = _daysBetween(knownAt, e.at);
          final consumed = knownStock + added - e.qty;
          if (days >= 2 && consumed >= 0) observed.add(consumed / days);
        }
        knownAt = e.at;
        knownStock = e.qty;
        added = 0;
    }
  }
  final recent = observed.length > 3 ? observed.sublist(observed.length - 3) : observed;
  final learned = recent.isEmpty ? null : recent.reduce((a, b) => a + b) / recent.length;
  final rate = (learned != null && learned > 0) ? learned : defaultRatePerDay;

  // 2. Recorrer el tiempo gastando a ese ritmo.
  final series = <({DateTime at, double stock})>[];
  var stock = 0.0;
  DateTime? t;
  for (final e in sorted) {
    if (t != null) {
      stock = math.max(0, stock - rate * _daysBetween(t, e.at));
      series.add((at: e.at, stock: stock));
    }
    t = e.at;
    stock = switch (e.kind) {
      StockEntryKind.purchase => stock + e.qty,
      StockEntryKind.count => e.qty,
      StockEntryKind.waste => math.max(0, stock - e.qty),
    };
    series.add((at: e.at, stock: stock));
  }
  if (t != null && now.isAfter(t)) {
    stock = math.max(0, stock - rate * _daysBetween(t, now));
    series.add((at: now, stock: stock));
  }
  return StockSummary(stock: stock, ratePerDay: rate, learnedRatePerDay: learned, series: series);
}

/// Qué comprar de un producto en un día de compra.
class BuySuggestion {
  const BuySuggestion({required this.qty, required this.leftover, required this.lastsUntil});

  /// Cuánto comprar; 0 si alcanza con lo que hay.
  final double qty;

  /// Lo que se estima que quedará ese día.
  final double leftover;

  /// Hasta cuándo alcanza lo que hay, o null si no se sabe.
  final DateTime? lastsUntil;
}

/// Lo que hay que comprar en [shoppingDay] para tener la cantidad habitual,
/// descontando lo que quedará de antes.
BuySuggestion suggestPurchase({
  required double usualQty,
  required String unit,
  required StockSummary stock,
  required DateTime today,
  required DateTime shoppingDay,
}) {
  final step = unitStep(unit);
  final rate = stock.ratePerDay;
  final leftover = math.max(0.0, stock.stock - rate * math.max(0, _daysBetween(today, shoppingDay)));
  final need = usualQty - leftover;
  final qty = need <= step * 0.25 ? 0.0 : roundUpTo(need, step);
  final lastsUntil = rate > 0 && stock.stock > 0
      ? DateTime.utc(today.year, today.month, today.day).add(Duration(days: (stock.stock / rate).floor()))
      : null;
  return BuySuggestion(qty: qty, leftover: leftover, lastsUntil: lastsUntil);
}

/// Si lo que se consume de verdad se aleja un 15 % o más de la cantidad
/// habitual, la cantidad que conviene comprar en cada ciclo.
double? suggestUsualQty({
  required double usualQty,
  required String unit,
  required ShoppingFrequency frequency,
  required double? learnedRatePerDay,
}) {
  if (learnedRatePerDay == null || learnedRatePerDay <= 0 || usualQty <= 0) return null;
  final ideal = math.max(unitStep(unit), roundTo(learnedRatePerDay * frequency.cycleDays, unitStep(unit)));
  return (ideal - usualQty).abs() / usualQty >= 0.15 ? ideal : null;
}

/// "2", "2.5", "0.75".
String formatQty(double qty) {
  if (qty == qty.roundToDouble()) return qty.toStringAsFixed(0);
  final s = qty.toStringAsFixed(2);
  return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
}

/// "\$3.45".
String formatMoney(double amount) => '\$${amount.toStringAsFixed(2)}';
