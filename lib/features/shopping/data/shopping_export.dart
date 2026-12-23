import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:kiolog/features/reports/data/pdf_charts.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/shopping_logic.dart';
import '../domain/shopping_stats.dart';
import '../presentation/shopping_cubit.dart';

// ── CSV ─────────────────────────────────────────────────────────────────────

/// Los datos de compras en tres tablas CSV, por nombre de archivo. Llevan BOM
/// para que Excel lea bien los acentos.
Map<String, Uint8List> shoppingCsvFiles(ShoppingState state) {
  final date = DateFormat('yyyy-MM-dd');
  String num(double? v, [int decimals = 2]) => v == null ? '' : v.toStringAsFixed(decimals);
  String qty(double v) => formatQty(v);
  String product(int id) => state.product(id)?.name ?? '';
  String unit(int id) => state.product(id)?.unit ?? '';
  String section(int id) {
    final p = state.product(id);
    return p == null ? '' : ShoppingSection.fromId(p.section).label;
  }

  String store(int? id) => state.store(id)?.name ?? '';

  final purchases = [
    ['Fecha', 'Súper', 'Producto', 'Sección', 'Cantidad', 'Unidad', 'Sugerido', 'Total pagado', 'Precio por unidad'],
    for (final l in state.purchases)
      [
        date.format(l.day),
        store(l.storeId),
        product(l.productId),
        section(l.productId),
        qty(l.qty),
        unit(l.productId),
        l.suggestedQty == null ? '' : qty(l.suggestedQty!),
        num(l.price),
        num(unitPrice(l.price, l.qty)),
      ],
  ];
  final prices = [
    ['Fecha', 'Súper', 'Producto', 'Precio', 'Por', 'Unidad', 'Precio por unidad', 'Enlace'],
    for (final s in state.seen)
      [
        date.format(s.day),
        store(s.storeId),
        product(s.productId),
        num(s.price),
        qty(s.qty),
        unit(s.productId),
        num(unitPrice(s.price, s.qty)),
        s.url ?? '',
      ],
  ];
  final waste = [
    ['Fecha', 'Producto', 'Sección', 'Cantidad', 'Unidad', 'Costo estimado'],
    for (final w in state.waste)
      [
        date.format(w.at),
        product(w.productId),
        section(w.productId),
        qty(w.qty),
        unit(w.productId),
        num(_wasteCost(w, state)),
      ],
  ];
  return {
    'kiolog_compras.csv': _csvBytes(purchases),
    'kiolog_precios_vistos.csv': _csvBytes(prices),
    'kiolog_perdidas.csv': _csvBytes(waste),
  };
}

double? _wasteCost(WasteLine w, ShoppingState state) {
  final unit = lastUnitPrice(w.productId, state.purchases, w.at);
  return unit == null ? null : unit * w.qty;
}

/// Une filas en CSV (RFC 4180): comas, comillas cuando hacen falta y CRLF.
String toCsv(List<List<String>> rows) => rows
    .map((r) => r.map((c) => RegExp(r'[",\r\n]').hasMatch(c) ? '"${c.replaceAll('"', '""')}"' : c).join(','))
    .join('\r\n');

Uint8List _csvBytes(List<List<String>> rows) => Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(toCsv(rows))]);

// ── PDF ─────────────────────────────────────────────────────────────────────

final _heading = PdfColor.fromHex('#0B1123');
final _body = PdfColor.fromHex('#1B2A22');
final _muted = PdfColor.fromHex('#66756C');
final _line = PdfColor.fromHex('#E4EBE0');
final _zebra = PdfColor.fromHex('#F8FAF5');
final _bandText = PdfColor.fromHex('#B9C6D2');
final _deepGreen = PdfColor.fromHex('#123A28');
final _brand = pw.LinearGradient(colors: [ChartColors.primary, ChartColors.lime, PdfColor.fromHex('#A8D86A')]);

/// Reporte de compras en PDF: gasto, secciones, planes, precisión, precios
/// por súper y pérdidas. [now] es el día de hoy (medianoche UTC).
Future<Uint8List> shoppingPdf(ShoppingState state, {required DateTime now, Uint8List? logo}) {
  final logoImage = logo == null ? null : pw.MemoryImage(logo);
  final lines = state.purchases;
  const money = formatMoney;
  final fmt = DateFormat.yMMMd('es');
  final first = lines.isEmpty ? now : lines.first.day;
  final period = '${fmt.format(first)} al ${fmt.format(now)}';
  final doc = pw.Document(title: 'Reporte de compras', author: 'Kiolog');

  final since30 = now.subtract(const Duration(days: 30));
  final last30 = lines.where((l) => !l.day.isBefore(since30));
  final spent30 = last30.fold(0.0, (s, l) => s + (l.price ?? 0));
  final weeks = weeklySpend(lines, now: now, weeks: 12);
  final weekAvg = weeks.isEmpty ? 0.0 : weeks.fold(0.0, (s, w) => s + w.total) / weeks.length;
  final month = DateTime.utc(now.year, now.month);
  final extraMonth = overbuyCost(lines.where((l) => !l.day.isBefore(month)));
  final wasteTotal = state.waste.fold(0.0, (s, w) => s + (_wasteCost(w, state) ?? 0));

  // Por sección, últimos 30 días.
  final bySection = <ShoppingSection, double>{};
  for (final l in last30) {
    final p = state.product(l.productId);
    if (p == null || l.price == null) continue;
    final s = ShoppingSection.fromId(p.section);
    bySection[s] = (bySection[s] ?? 0) + l.price!;
  }
  final sections = bySection.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

  final plans = spendPerPlan(state.plans, lines, now: now);
  final acc = purchaseAccuracy(lines);
  final accTotal = acc.exact + acc.over + acc.under;
  String pct(int n) => accTotal == 0 ? '-' : '${(n / accTotal * 100).round()} %';

  // Precios por súper de cada producto activo con al menos un precio.
  final priceRows = <List<String>>[];
  for (final p in state.activeProducts) {
    final prices = storePrices(p.id, lines, state.seen);
    if (prices.isEmpty) continue;
    final best = prices.first;
    final others = prices.skip(1).map((s) {
      final diff = (s.unitPrice / best.unitPrice - 1) * 100;
      return '${state.store(s.storeId)?.name ?? 'Súper'} +${diff.round()} %';
    }).join(', ');
    priceRows.add([
      p.name,
      state.store(best.storeId)?.name ?? 'Súper',
      '${money(best.unitPrice)}/${p.unit}',
      others.isEmpty ? '-' : others,
    ]);
  }

  final wasteRows = [
    for (final m in monthlyWaste(state.waste, lines, now: now))
      if (m.cost > 0) [_capitalize(DateFormat('MMMM yyyy', 'es').format(m.month)), money(m.cost)],
  ];

  doc.addPage(pw.MultiPage(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(30, 0, 30, 24),
      buildBackground: (context) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Column(children: [
          pw.Container(
            height: context.pageNumber == 1 ? 82 : 44,
            decoration: pw.BoxDecoration(
              gradient: pw.LinearGradient(
                colors: [ChartColors.navy, ChartColors.navy, _deepGreen],
                stops: const [0, 0.55, 1],
              ),
            ),
          ),
          pw.Container(height: 4, decoration: pw.BoxDecoration(gradient: _brand)),
        ]),
      ),
    ),
    header: (context) => _header(period, logoImage, first: context.pageNumber == 1),
    footer: (context) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Generado por Kiolog · ${fmt.format(now)}', style: pw.TextStyle(fontSize: 7.5, color: _muted)),
        pw.Text('Página ${context.pageNumber} de ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 7.5, color: _muted)),
      ]),
    ),
    build: (context) => [
      pw.Row(children: [
        _kpi('GASTO 30 DÍAS', money(spent30)),
        pw.SizedBox(width: 8),
        _kpi('PROMEDIO SEMANAL', money(weekAvg)),
        pw.SizedBox(width: 8),
        _kpi('DE MÁS ESTE MES', money(extraMonth)),
        pw.SizedBox(width: 8),
        _kpi('SE PERDIÓ', money(wasteTotal)),
      ]),
      if (lines.isEmpty)
        _card([_note('Aún no hay compras registradas.')])
      else ...[
        _card([
          _section('Gasto por semana'),
          _note('Últimas 12 semanas. Cada barra empieza el lunes.'),
          barChart(
            dates: [for (final w in weeks) w.weekStart],
            series: [ChartSeries('Gasto', ChartColors.primary, [for (final w in weeks) w.total])],
            yFormat: (v) => '\$${v.toStringAsFixed(0)}',
          ),
        ]),
        _card([
          _section('Gasto por mes'),
          _table(['Mes', 'Total'], [
            for (final m in monthlySpend(lines, now: now).skipWhile((m) => m.total == 0))
              [_capitalize(DateFormat('MMMM yyyy', 'es').format(m.month)), money(m.total)],
          ]),
        ]),
        if (sections.isNotEmpty)
          _card([
            _section('En qué se va el dinero'),
            _note('Últimos 30 días.'),
            _table(['Sección', 'Total', 'Parte'], [
              for (final e in sections)
                [e.key.label, money(e.value), '${(e.value / spent30 * 100).round()} %'],
            ]),
          ]),
        if (plans.isNotEmpty)
          _card([
            _section('Costo de cada plan alimenticio'),
            _table(['Plan', 'Por semana', 'Total'], [
              for (final p in plans) [p.name, money(p.perWeek), money(p.total)],
            ]),
          ]),
        if (accTotal > 0)
          _card([
            _section('Qué tanto se compra lo justo'),
            _note('Comparado con lo que sugería la lista (±15 %).'),
            _table(['Lo justo', 'De más', 'De menos', 'Pagado de más este mes'], [
              [pct(acc.exact), pct(acc.over), pct(acc.under), money(extraMonth)],
            ]),
          ]),
        if (priceRows.isNotEmpty)
          _card([
            _section('Precios por súper'),
            _note('El precio más reciente de cada súper, pagado o visto en su página.'),
            _table(['Producto', 'Más barato', 'Precio', 'Otros súpers'], priceRows),
          ]),
        if (wasteRows.isNotEmpty)
          _card([
            _section('Lo que se perdió'),
            _table(['Mes', 'Costo estimado'], wasteRows),
          ]),
      ],
    ],
  ));
  return doc.save();
}

pw.Widget _header(String period, pw.ImageProvider? logo, {required bool first}) {
  final white = pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold);
  final light = pw.TextStyle(fontSize: 8.5, color: _bandText);
  return pw.Container(
    height: first ? 100 : 60,
    padding: pw.EdgeInsets.only(bottom: first ? 18 : 16),
    child: pw.Row(children: [
      if (logo != null) ...[pw.Image(logo, width: first ? 46 : 24, height: first ? 46 : 24), pw.SizedBox(width: 12)],
      if (first)
        pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Reporte de compras', style: white.copyWith(fontSize: 18)),
            pw.SizedBox(height: 3),
            pw.Text(period, style: light),
          ],
        )
      else ...[
        pw.Text('Reporte de compras', style: white.copyWith(fontSize: 11)),
        pw.Spacer(),
        pw.Text(period, style: light),
      ],
    ]),
  );
}

pw.Widget _kpi(String label, String value) => pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.only(top: 4),
        padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _line, width: 0.8),
          borderRadius: pw.BorderRadius.circular(10),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(label,
              style: pw.TextStyle(fontSize: 7, color: ChartColors.primary, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 3),
          pw.Text(value, style: pw.TextStyle(fontSize: 16, color: _heading, fontWeight: pw.FontWeight.bold)),
        ]),
      ),
    );

pw.Widget _section(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(children: [
        pw.Container(
          width: 8,
          height: 8,
          decoration: pw.BoxDecoration(gradient: _brand, borderRadius: pw.BorderRadius.circular(2.5)),
        ),
        pw.SizedBox(width: 6),
        pw.Text(text, style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: _heading)),
      ]),
    );

pw.Widget _card(List<pw.Widget> children) => pw.Inseparable(
      child: pw.Container(
        margin: const pw.EdgeInsets.only(top: 12),
        padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _line, width: 0.8),
          borderRadius: pw.BorderRadius.circular(12),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
      ),
    );

pw.Widget _note(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Text(text, style: pw.TextStyle(fontSize: 8, color: _muted)),
    );

pw.Widget _table(List<String> headers, List<List<String>> rows) => pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: _muted),
      headerAlignment: pw.Alignment.centerLeft,
      cellStyle: pw.TextStyle(fontSize: 8, color: _body),
      cellAlignment: pw.Alignment.centerLeft,
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      oddRowDecoration: pw.BoxDecoration(color: _zebra),
      border: pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
    );

String _capitalize(String text) => text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
