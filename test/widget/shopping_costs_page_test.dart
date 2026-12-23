import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/features/shopping/domain/shopping_logic.dart';
import 'package:kiolog/features/shopping/presentation/pages/costs_page.dart';
import 'package:kiolog/features/shopping/presentation/shopping_cubit.dart';

import '../helpers/database_helper.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');
const _share = MethodChannel('dev.fluttercommunity.plus/share');

void main() {
  late AppDatabase db;
  late ShoppingCubit cubit;
  late Directory tmp;
  final shared = <MethodCall>[];

  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    db = createTestDatabase();
    cubit = ShoppingCubit(db.shoppingDao, db.nutritionDao);
    tmp = Directory.systemTemp.createTempSync('kiolog_export');
    shared.clear();
  });
  tearDown(() async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_pathProvider, null);
    messenger.setMockMethodCallHandler(_share, null);
    await cubit.close();
    await db.close();
    tmp.deleteSync(recursive: true);
  });

  Future<void> seed() async {
    await cubit.saveProduct(
      name: 'Tomate',
      section: ShoppingSection.frutas,
      frequency: ShoppingFrequency.weekly,
      unit: 'lb',
      usualQty: 2,
    );
    final id = cubit.state.products.single.id;
    final store = await cubit.saveStore(name: 'Súper Norte');
    await cubit.finishTrip(storeId: store, lines: [
      (productId: id, qty: 3, price: 2.70, suggestedQty: 2, photo: null),
    ]);
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.of(KiologThemeId.noche),
      home: BlocProvider.value(value: cubit, child: const CostsPage()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('sin compras no hay botón de exportar', (tester) async {
    await tester.runAsync(cubit.load);
    await pump(tester);
    expect(find.byTooltip('Exportar'), findsNothing);
  });

  testWidgets('con compras se ve la barra de lo justo con alto', (tester) async {
    await tester.runAsync(seed);
    await pump(tester);
    expect(find.text('Qué tanto compras lo justo'), findsOneWidget);
    // Fue una compra de más: el segmento naranja debe tener tamaño.
    final segment = find.byWidgetPredicate((w) => w is ColoredBox && w.color == const Color(0xFFF0A14A));
    expect(segment, findsOneWidget);
    expect(tester.getSize(segment).height, greaterThan(10));
  });

  for (final (option, expected) in [
    ('Reporte en PDF', ['.pdf']),
    ('Datos en CSV', ['kiolog_compras_', 'kiolog_precios_vistos_', 'kiolog_perdidas_']),
  ]) {
    testWidgets('exportar «$option» comparte los archivos', (tester) async {
      await tester.runAsync(seed);
      await pump(tester);
      await tester.tap(find.byTooltip('Exportar'));
      await tester.pumpAndSettle();
      expect(find.text('Reporte en PDF'), findsOneWidget);
      expect(find.text('Datos en CSV'), findsOneWidget);

      // Solo aquí: google_fonts también usa path_provider para su caché.
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_pathProvider, (call) async => tmp.path);
      messenger.setMockMethodCallHandler(_share, (call) async {
        shared.add(call);
        return 'dev.fluttercommunity.plus/share/unavailable';
      });
      await tester.tap(find.text(option));
      // Generar y escribir el archivo es trabajo real: se alterna con pump.
      for (var i = 0; i < 100 && shared.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      }
      await tester.pumpAndSettle();

      expect(shared, hasLength(1));
      final paths = ((shared.single.arguments as Map)['paths'] as List).cast<String>();
      expect(paths, hasLength(expected.length));
      for (final (i, part) in expected.indexed) {
        expect(paths[i], contains(part));
        expect(File(paths[i]).lengthSync(), greaterThan(0));
      }
      expect(find.textContaining('No se pudo exportar'), findsNothing);
    });
  }
}
