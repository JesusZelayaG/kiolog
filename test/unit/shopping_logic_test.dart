import 'package:flutter_test/flutter_test.dart';
import 'package:kiolog/features/shopping/domain/shopping_logic.dart';
import 'package:kiolog/features/shopping/domain/shopping_stats.dart';

DateTime d(int m, int day, [int y = 2026]) => DateTime.utc(y, m, day);

void main() {
  group('ShoppingSchedule', () {
    const s = ShoppingSchedule(); // sábado, 15 y 30, día 1

    test('semanal: el próximo sábado, o hoy si es sábado', () {
      expect(s.nextDate(ShoppingFrequency.weekly, d(12, 22)), d(12, 26)); // martes
      expect(s.nextDate(ShoppingFrequency.weekly, d(12, 26)), d(12, 26));
    });

    test('quincenal: 15 y 30, y el último día en febrero', () {
      expect(s.nextDate(ShoppingFrequency.biweekly, d(12, 22)), d(12, 30));
      expect(s.nextDate(ShoppingFrequency.biweekly, d(12, 31)), d(1, 15, 2027));
      expect(s.nextDate(ShoppingFrequency.biweekly, d(2, 16, 2027)), d(2, 28, 2027));
    });

    test('mensual: el día 1, pasando de año', () {
      expect(s.nextDate(ShoppingFrequency.monthly, d(12, 22)), d(1, 1, 2027));
      expect(s.nextDate(ShoppingFrequency.monthly, d(1, 1, 2027)), d(1, 1, 2027));
    });

    test('dueOn junta las frecuencias que coinciden', () {
      const sched = ShoppingSchedule(weeklyWeekday: DateTime.wednesday);
      // El 30 de diciembre de 2026 es miércoles: toca semanal y quincenal.
      expect(sched.dueOn(d(12, 30)), {ShoppingFrequency.weekly, ShoppingFrequency.biweekly});
      expect(sched.nextShoppingDay(d(12, 24)), d(12, 30));
    });

    test('la próxima compra ignora las frecuencias sin productos', () {
      // Sábado 26 toca la semanal, pero solo hay productos quincenales.
      expect(s.nextShoppingDay(d(12, 22)), d(12, 26));
      expect(s.nextShoppingDay(d(12, 22), used: {ShoppingFrequency.biweekly}), d(12, 30));
    });
  });

  group('estimateStock', () {
    test('sin revisiones gasta al ritmo de la cantidad habitual', () {
      final s = estimateStock(
        entries: [(at: d(12, 1), kind: StockEntryKind.purchase, qty: 3)],
        defaultRatePerDay: 0.2,
        now: d(12, 6),
      );
      expect(s.learnedRatePerDay, isNull);
      expect(s.stock, closeTo(2, 1e-9));
    });

    test('aprende el consumo de una revisión y no baja de cero', () {
      final s = estimateStock(
        entries: [
          (at: d(12, 1), kind: StockEntryKind.purchase, qty: 5),
          // 10 días después quedan 3: se consumieron 2, o sea 0.2 por día.
          (at: d(12, 11), kind: StockEntryKind.count, qty: 3),
        ],
        defaultRatePerDay: 1,
        now: d(12, 31),
      );
      expect(s.learnedRatePerDay, closeTo(0.2, 1e-9));
      expect(s.stock, 0);
    });

    test('el desperdicio cuenta como perdido, no como consumido', () {
      final s = estimateStock(
        entries: [
          (at: d(12, 1), kind: StockEntryKind.purchase, qty: 6),
          (at: d(12, 3), kind: StockEntryKind.waste, qty: 2),
          (at: d(12, 11), kind: StockEntryKind.count, qty: 2),
        ],
        defaultRatePerDay: 1,
        now: d(12, 11),
      );
      // 6 − 2 perdidos − 2 que quedan = 2 consumidos en 10 días.
      expect(s.learnedRatePerDay, closeTo(0.2, 1e-9));
    });
  });

  group('suggestPurchase', () {
    StockSummary stock(double qty, double rate) =>
        StockSummary(stock: qty, ratePerDay: rate, learnedRatePerDay: null, series: const []);

    test('descuenta lo que sobrará y redondea a media libra', () {
      final s = suggestPurchase(usualQty: 3, unit: 'lb', stock: stock(2.2, 0.1), today: d(12, 22), shoppingDay: d(12, 26));
      // Quedarán 1.8: faltan 1.2, que se redondea a 1.5.
      expect(s.leftover, closeTo(1.8, 1e-9));
      expect(s.qty, 1.5);
    });

    test('si alcanza, no sugiere comprar y dice hasta cuándo', () {
      final s = suggestPurchase(usualQty: 1, unit: 'bolsa', stock: stock(3, 0.1), today: d(12, 22), shoppingDay: d(12, 26));
      expect(s.qty, 0);
      expect(s.lastsUntil, d(1, 21, 2027));
    });
  });

  test('suggestUsualQty propone ajustar si el consumo real se aleja', () {
    // 0.16 lb por día × 15.2 días ≈ 2.4 → 2.5 lb en vez de 3.
    expect(
      suggestUsualQty(usualQty: 3, unit: 'lb', frequency: ShoppingFrequency.biweekly, learnedRatePerDay: 0.16),
      2.5,
    );
    expect(
      suggestUsualQty(usualQty: 3, unit: 'lb', frequency: ShoppingFrequency.biweekly, learnedRatePerDay: 0.2),
      isNull,
    );
  });

  group('estadísticas', () {
    PurchaseLine line(DateTime day, int product, double qty, double? price, {int? store, double? suggested}) =>
        (day: day, productId: product, storeId: store, qty: qty, price: price, suggestedQty: suggested);

    test('gasto mensual y lo pagado de más', () {
      final lines = [
        line(d(11, 10), 1, 3, 6, suggested: 3),
        line(d(12, 5), 1, 5, 10, suggested: 3),
        line(d(12, 20), 2, 1, 2.5),
      ];
      final months = monthlySpend(lines, now: d(12, 22), months: 2);
      expect(months.map((m) => m.total), [6, 12.5]);
      // 2 lb de más a $2 la libra.
      expect(overbuyCost(lines), 4);
      expect(purchaseAccuracy(lines), (exact: 1, over: 1, under: 0));
    });

    test('precio por súper: gana el más reciente y se ordena del más barato', () {
      final lines = [line(d(12, 1), 1, 2, 5, store: 10), line(d(12, 15), 1, 2, 6, store: 10)];
      final seen = <PriceSeen>[(day: d(12, 18), productId: 1, storeId: 20, price: 2.5, qty: 1, url: 'https://x')];
      final prices = storePrices(1, lines, seen);
      expect(prices.map((p) => p.storeId), [20, 10]);
      expect(prices.last.unitPrice, 3);
      expect(prices.first.paid, isFalse);
    });

    test('desperdicio con el último precio pagado', () {
      final lines = [line(d(12, 1), 1, 4, 8)];
      final waste = <WasteLine>[(at: d(12, 10), productId: 1, qty: 1.5)];
      expect(monthlyWaste(waste, lines, now: d(12, 22), months: 1).single.cost, 3);
    });

    test('gasto por semana de cada plan', () {
      final lines = [line(d(11, 3), 1, 1, 30), line(d(11, 20), 1, 1, 30), line(d(12, 5), 1, 1, 50)];
      final plans = <PlanPeriod>[
        (name: 'Octubre', start: d(10, 27), end: null),
        (name: 'Diciembre', start: d(12, 1), end: null),
      ];
      final result = spendPerPlan(plans, lines, now: d(12, 15));
      expect(result.map((r) => r.name), ['Octubre', 'Diciembre']);
      expect(result.first.total, 60);
      expect(result.last.perWeek, closeTo(25, 1e-9)); // $50 en 2 semanas
    });
  });
}
