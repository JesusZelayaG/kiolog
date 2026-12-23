import 'dart:math' as math;

// Cuentas para las gráficas de la lista de compras, sobre datos ya leídos.

/// Lo comprado de un producto en una compra.
typedef PurchaseLine = ({
  DateTime day,
  int productId,
  int? storeId,
  double qty,
  double? price,
  double? suggestedQty,
});

/// Un precio visto sin comprar.
typedef PriceSeen = ({DateTime day, int productId, int storeId, double price, double qty, String? url});

/// Lo que se perdió de un producto.
typedef WasteLine = ({DateTime at, int productId, double qty});

/// El precio de una unidad, o null si no se anotó.
double? unitPrice(double? price, double qty) => price == null || qty <= 0 ? null : price / qty;

DateTime _month(DateTime d) => DateTime.utc(d.year, d.month);

DateTime _weekStart(DateTime d) {
  final day = DateTime.utc(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

/// Lo gastado en cada uno de los últimos [months] meses, el más antiguo primero.
List<({DateTime month, double total})> monthlySpend(List<PurchaseLine> lines, {required DateTime now, int months = 6}) {
  final current = _month(now);
  final keys = [for (var i = months - 1; i >= 0; i--) DateTime.utc(current.year, current.month - i)];
  final totals = {for (final k in keys) k: 0.0};
  for (final l in lines) {
    final k = _month(l.day);
    if (totals.containsKey(k)) totals[k] = totals[k]! + (l.price ?? 0);
  }
  return [for (final k in keys) (month: k, total: totals[k]!)];
}

/// Lo gastado en cada una de las últimas [weeks] semanas (de lunes a domingo).
List<({DateTime weekStart, double total})> weeklySpend(List<PurchaseLine> lines, {required DateTime now, int weeks = 8}) {
  final current = _weekStart(now);
  final keys = [for (var i = weeks - 1; i >= 0; i--) current.subtract(Duration(days: 7 * i))];
  final totals = {for (final k in keys) k: 0.0};
  for (final l in lines) {
    final k = _weekStart(l.day);
    if (totals.containsKey(k)) totals[k] = totals[k]! + (l.price ?? 0);
  }
  return [for (final k in keys) (weekStart: k, total: totals[k]!)];
}

/// Lo pagado por comprar más de lo que sugería la lista.
double overbuyCost(Iterable<PurchaseLine> lines) {
  var total = 0.0;
  for (final l in lines) {
    final unit = unitPrice(l.price, l.qty);
    final suggested = l.suggestedQty;
    if (unit == null || suggested == null) continue;
    total += math.max(0, l.qty - suggested) * unit;
  }
  return total;
}

/// Cuántas veces se compró lo justo (±15 % de lo sugerido), de más o de menos.
({int exact, int over, int under}) purchaseAccuracy(Iterable<PurchaseLine> lines) {
  var exact = 0, over = 0, under = 0;
  for (final l in lines) {
    final s = l.suggestedQty;
    if (s == null || s <= 0) continue;
    if ((l.qty - s).abs() <= s * 0.15) {
      exact++;
    } else if (l.qty > s) {
      over++;
    } else {
      under++;
    }
  }
  return (exact: exact, over: over, under: under);
}

/// El último precio por unidad pagado por [productId] hasta [until], o el
/// primero después si antes no hay ninguno.
double? lastUnitPrice(int productId, List<PurchaseLine> lines, DateTime until) {
  double? before, after;
  DateTime? beforeDay, afterDay;
  for (final l in lines) {
    if (l.productId != productId) continue;
    final unit = unitPrice(l.price, l.qty);
    if (unit == null) continue;
    if (!l.day.isAfter(until)) {
      if (beforeDay == null || !l.day.isBefore(beforeDay)) (before, beforeDay) = (unit, l.day);
    } else if (afterDay == null || l.day.isBefore(afterDay)) {
      (after, afterDay) = (unit, l.day);
    }
  }
  return before ?? after;
}

/// Lo que costó lo perdido en cada uno de los últimos [months] meses, con el
/// último precio pagado por cada producto.
List<({DateTime month, double cost})> monthlyWaste(
  List<WasteLine> waste,
  List<PurchaseLine> lines, {
  required DateTime now,
  int months = 6,
}) {
  final current = _month(now);
  final keys = [for (var i = months - 1; i >= 0; i--) DateTime.utc(current.year, current.month - i)];
  final totals = {for (final k in keys) k: 0.0};
  for (final w in waste) {
    final k = _month(w.at);
    if (!totals.containsKey(k)) continue;
    totals[k] = totals[k]! + w.qty * (lastUnitPrice(w.productId, lines, w.at) ?? 0);
  }
  return [for (final k in keys) (month: k, cost: totals[k]!)];
}

/// El precio más reciente de un producto en un súper.
typedef StorePrice = ({int storeId, double unitPrice, DateTime day, bool paid, String? url});

/// El precio más reciente de [productId] en cada súper, del más barato al
/// más caro. Cuenta lo pagado y lo visto; si hay ambos el mismo día, gana lo pagado.
List<StorePrice> storePrices(int productId, List<PurchaseLine> lines, List<PriceSeen> seen) {
  final best = <int, StorePrice>{};
  void offer(StorePrice p) {
    final current = best[p.storeId];
    if (current == null ||
        p.day.isAfter(current.day) ||
        (p.day == current.day && p.paid && !current.paid)) {
      best[p.storeId] = p;
    }
  }

  for (final l in lines) {
    final unit = unitPrice(l.price, l.qty);
    if (l.productId != productId || l.storeId == null || unit == null) continue;
    offer((storeId: l.storeId!, unitPrice: unit, day: l.day, paid: true, url: null));
  }
  for (final s in seen) {
    final unit = unitPrice(s.price, s.qty);
    if (s.productId != productId || unit == null) continue;
    offer((storeId: s.storeId, unitPrice: unit, day: s.day, paid: false, url: s.url));
  }
  return best.values.toList()..sort((a, b) => a.unitPrice.compareTo(b.unitPrice));
}

/// Un plan alimenticio y sus fechas.
typedef PlanPeriod = ({String name, DateTime start, DateTime? end});

/// Lo gastado por semana mientras duró cada plan, del más antiguo al más nuevo.
/// Los planes sin compras en su período no aparecen.
List<({String name, double perWeek, double total})> spendPerPlan(
  List<PlanPeriod> plans,
  List<PurchaseLine> lines, {
  required DateTime now,
}) {
  final result = <({String name, double perWeek, double total})>[];
  final sorted = [...plans]..sort((a, b) => a.start.compareTo(b.start));
  for (var i = 0; i < sorted.length; i++) {
    final p = sorted[i];
    // Sin fecha de fin, el plan dura hasta que empieza el siguiente o hasta hoy.
    final end = p.end ?? (i + 1 < sorted.length ? sorted[i + 1].start : now);
    final inPlan = lines.where((l) => !l.day.isBefore(p.start) && !l.day.isAfter(end));
    final total = inPlan.fold(0.0, (sum, l) => sum + (l.price ?? 0));
    if (total <= 0) continue;
    final weeks = math.max(1.0, end.difference(p.start).inDays / 7);
    result.add((name: p.name, perWeek: total / weeks, total: total));
  }
  return result;
}
