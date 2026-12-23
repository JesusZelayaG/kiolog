import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/domain/day.dart';
import 'package:kiolog/features/shopping/data/shopping_export.dart';
import 'package:kiolog/features/shopping/domain/shopping_logic.dart';
import 'package:kiolog/features/shopping/presentation/shopping_cubit.dart';

import '../helpers/database_helper.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('toCsv pone comillas solo donde hace falta', () {
    expect(
      toCsv([
        ['a', 'b, c', 'di "hola"'],
        ['1', '2', 'línea\nnueva'],
      ]),
      'a,"b, c","di ""hola"""\r\n1,2,"línea\nnueva"',
    );
  });

  group('con compras guardadas', () {
    late AppDatabase db;
    late ShoppingCubit cubit;

    setUp(() async {
      db = createTestDatabase();
      cubit = ShoppingCubit(db.shoppingDao, db.nutritionDao);
      await cubit.saveProduct(
        name: 'Pechuga, sin hueso',
        section: ShoppingSection.carnes,
        frequency: ShoppingFrequency.biweekly,
        unit: 'lb',
        usualQty: 4,
      );
      final store = await cubit.saveStore(name: 'Súper Norte');
      final id = cubit.state.products.single.id;
      await cubit.finishTrip(storeId: store, lines: [
        (productId: id, qty: 4, price: 9.60, suggestedQty: 4, photo: null),
      ]);
      await cubit.addSighting(productId: id, storeId: store!, price: 2.25, qty: 1);
      await cubit.recordWaste(id, 1);
    });
    tearDown(() async {
      await cubit.close();
      await db.close();
    });

    test('los CSV traen BOM, encabezados y las filas', () {
      final files = shoppingCsvFiles(cubit.state);
      expect(files.keys, ['kiolog_compras.csv', 'kiolog_precios_vistos.csv', 'kiolog_perdidas.csv']);
      final compras = files['kiolog_compras.csv']!;
      expect(compras.take(3), [0xEF, 0xBB, 0xBF]);
      final rows = utf8.decode(compras.skip(3).toList()).split('\r\n');
      expect(rows.first, startsWith('Fecha,Súper,Producto'));
      expect(rows[1], endsWith('Súper Norte,"Pechuga, sin hueso",Carnes y pescado,4,lb,4,9.60,2.40'));
      final perdidas = utf8.decode(files['kiolog_perdidas.csv']!.skip(3).toList());
      expect(perdidas, contains(',1,lb,2.40'));
    });

    test('un enlace con coma va entre comillas y una pérdida sin precio queda en blanco', () async {
      await cubit.saveProduct(
        name: 'Cilantro',
        section: ShoppingSection.frutas,
        frequency: ShoppingFrequency.weekly,
        unit: 'manojo',
        usualQty: 1,
      );
      final cilantro = cubit.state.products.firstWhere((p) => p.name == 'Cilantro').id;
      final store = cubit.state.stores.single.id;
      await cubit.addSighting(productId: cilantro, storeId: store, price: 0.5, qty: 2, url: 'www.ejemplo.com/a,b');
      await cubit.recordWaste(cilantro, 1);

      final files = shoppingCsvFiles(cubit.state);
      final precios = utf8.decode(files['kiolog_precios_vistos.csv']!.skip(3).toList());
      expect(precios, contains('Cilantro,0.50,2,manojo,0.25,"www.ejemplo.com/a,b"'));
      final perdidas = utf8.decode(files['kiolog_perdidas.csv']!.skip(3).toList()).split('\r\n');
      expect(perdidas.last, endsWith('Cilantro,Frutas y verduras,1,manojo,'));
    });

    test('el PDF se genera', () async {
      final bytes = await shoppingPdf(cubit.state, now: todayUtcDay());
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(bytes.length, greaterThan(2000));
    });

    test('el PDF también se genera sin compras', () async {
      const empty = ShoppingState(status: ShoppingStatus.ready);
      final bytes = await shoppingPdf(empty, now: todayUtcDay());
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    });
  });
}
