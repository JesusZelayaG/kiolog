import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/features/progress/presentation/bloc/progress_overview_cubit.dart';
import 'package:kiolog/features/progress/presentation/widgets/progress_charts.dart';
import 'package:kiolog/shared/widgets/kiolog_charts.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.of(KiologThemeId.noche),
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
    );

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('BarChartCard: tocar una barra muestra su valor y volver a tocarla lo oculta', (tester) async {
    await tester.pumpWidget(_wrap(BarChartCard(
      title: 'Agua',
      caption: 'Litros por día',
      bars: const [ChartBar('lun', [1.5]), ChartBar('mar', [2.5]), ChartBar('mié', [2.0])],
      goal: 2.5,
      goalLabel: 'Meta 2.5 L',
      unit: ' L',
      describe: (bar) => '${bar.label}: ${bar.total} L',
    )));
    await tester.pumpAndSettle();
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('Toca una barra para ver su valor'), findsOneWidget);

    final chart = tester.getRect(find.byType(BarChart));
    // La segunda de tres barras está en el centro de la gráfica.
    await tester.tapAt(Offset(chart.center.dx, chart.bottom - 40));
    await tester.pumpAndSettle();
    expect(find.text('mar: 2.5 L'), findsOneWidget);

    await tester.tapAt(Offset(chart.center.dx, chart.bottom - 40));
    await tester.pumpAndSettle();
    expect(find.text('Toca una barra para ver su valor'), findsOneWidget);
  });

  testWidgets('BarChartCard: barras apiladas con dos series', (tester) async {
    await tester.pumpWidget(_wrap(BarChartCard(
      title: 'Ejercicio',
      caption: 'Días por semana',
      bars: const [ChartBar('1 dic', [3, 2]), ChartBar('8 dic', [4, 1])],
      seriesNames: const ['Rutina', 'Cardio'],
      describe: (bar) => bar.label,
    )));
    await tester.pumpAndSettle();
    final data = tester.widget<BarChart>(find.byType(BarChart)).data;
    expect(data.barGroups.first.barRods.single.rodStackItems, hasLength(2));
    expect(data.barGroups.first.barRods.single.toY, 5);
  });

  testWidgets('TrendLineChart dibuja un punto por registro con su descripción', (tester) async {
    await tester.pumpWidget(_wrap(TrendLineChart(
      points: [
        (date: DateTime.utc(2026, 11, 24), value: 78.4),
        (date: DateTime.utc(2026, 12, 8), value: 77.0),
        (date: DateTime.utc(2026, 12, 22), value: 76.1),
      ],
      gradient: const LinearGradient(colors: [Colors.green, Colors.lightGreen]),
      unit: 'kg',
    )));
    await tester.pumpAndSettle();
    final data = tester.widget<LineChart>(find.byType(LineChart)).data;
    expect(data.lineBarsData.single.spots.map((s) => s.y), [78.4, 77.0, 76.1]);
    expect(find.bySemanticsLabel(RegExp('22 dic: 76.1 kg')), findsOneWidget);
  });
}
