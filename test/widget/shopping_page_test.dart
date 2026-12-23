import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/features/shopping/domain/shopping_logic.dart';
import 'package:kiolog/features/shopping/presentation/pages/shopping_page.dart';
import 'package:kiolog/features/shopping/presentation/shopping_cubit.dart';
import 'package:kiolog/features/shopping/presentation/widgets/shopping_widgets.dart';

import '../helpers/database_helper.dart';

void main() {
  late AppDatabase db;
  late ShoppingCubit cubit;

  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    db = createTestDatabase();
    cubit = ShoppingCubit(db.shoppingDao, db.nutritionDao);
  });
  tearDown(() async {
    await cubit.close();
    await db.close();
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.of(KiologThemeId.noche),
      home: BlocProvider.value(value: cubit, child: const ShoppingPage()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('sin productos invita a llenar la despensa', (tester) async {
    await tester.runAsync(cubit.load);
    await pump(tester);
    expect(find.text('Empieza por tu despensa'), findsOneWidget);
  });

  testWidgets('la lista sugiere comprar y descuenta lo que sobra', (tester) async {
    await tester.runAsync(() async {
      for (final f in ShoppingFrequency.values) {
        await cubit.saveProduct(
          name: 'Producto ${f.label}',
          section: ShoppingSection.otros,
          frequency: f,
          unit: 'lb',
          usualQty: 3,
        );
      }
      // Lo que sobra hace que el semanal no haga falta esta vez.
      final weekly = cubit.state.products.firstWhere((p) => p.frequency == 'weekly');
      await cubit.recordCounts({weekly.id: 10});
    });
    await pump(tester);

    await tester.tap(find.text('Semanal').first);
    await tester.pumpAndSettle();
    expect(find.text('NO HACE FALTA COMPRAR (1)'), findsOneWidget);

    await tester.tap(find.text('Mensual').first);
    await tester.pumpAndSettle();
    expect(find.text('Producto Mensual'), findsOneWidget);
    expect(find.text('3 lb'), findsOneWidget);
  });

  testWidgets('se agrega un súper desde la hoja para elegirlo', (tester) async {
    await tester.runAsync(cubit.load);
    int? picked;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.of(KiologThemeId.noche),
      home: BlocProvider.value(
        value: cubit,
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked = await pickStore(context),
              child: const Text('elegir'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('elegir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar súper'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Super A');
    await tester.runAsync(() async {
      await tester.tap(find.text('Guardar'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(cubit.state.stores.single.name, 'Super A');
    expect(picked, cubit.state.stores.single.id);
  });
}
