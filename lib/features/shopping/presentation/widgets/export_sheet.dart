import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';
import 'package:kiolog/core/domain/day.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/shopping_export.dart';
import '../shopping_cubit.dart';
import 'shopping_widgets.dart';

enum _Format { pdf, csv }

/// Pregunta en qué formato exportar las estadísticas de compras y abre el
/// menú de compartir del teléfono con el archivo.
Future<void> exportShoppingSheet(BuildContext context) async {
  final format = await showShoppingSheet<_Format>(
    context,
    title: 'Exportar compras',
    builder: (sheetContext) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(IconsaxPlusLinear.document_text),
          title: const Text('Reporte en PDF'),
          subtitle: const Text('Gasto, secciones, planes, precios por súper y pérdidas. Para compartir o imprimir.'),
          onTap: () => Navigator.pop(sheetContext, _Format.pdf),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(IconsaxPlusLinear.grid_3),
          title: const Text('Datos en CSV'),
          subtitle: const Text('Compras, precios vistos y pérdidas, para abrir en Excel o Google Sheets.'),
          onTap: () => Navigator.pop(sheetContext, _Format.csv),
        ),
      ],
    ),
  );
  if (format == null || !context.mounted) return;
  final state = context.read<ShoppingCubit>().state;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
    final files = <XFile>[];
    if (format == _Format.pdf) {
      final logo = await rootBundle.load('assets/img/splash_logo.png');
      final bytes = await shoppingPdf(state, now: todayUtcDay(), logo: logo.buffer.asUint8List());
      files.add(await _write(dir, 'kiolog_compras_$stamp.pdf', bytes));
    } else {
      for (final MapEntry(:key, :value) in shoppingCsvFiles(state).entries) {
        files.add(await _write(dir, key.replaceFirst('.csv', '_$stamp.csv'), value));
      }
    }
    await SharePlus.instance.share(ShareParams(files: files, subject: 'Compras Kiolog'));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('No se pudo exportar: $e')));
  }
}

Future<XFile> _write(Directory dir, String name, Uint8List bytes) async {
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes);
  return XFile(file.path);
}
