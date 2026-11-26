import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';

void main() {
  late Directory pasta;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    pasta = await Directory.systemTemp.createTemp('nome_banco');
    await databaseFactory.setDatabasesPath(pasta.path);
  });

  tearDown(() => pasta.delete(recursive: true));

  test('instalação nova usa o nome da marca atual', () async {
    expect(
      await DatabaseHelper.resolverNomeBancoParaCompatibilidade(),
      'cronos_edital.db',
    );
  });

  for (final legado in ['track_concursos.db', 'editais_pro.db']) {
    test('instalação existente continua em $legado', () async {
      await File(join(pasta.path, legado)).writeAsBytes([0]);

      expect(
        await DatabaseHelper.resolverNomeBancoParaCompatibilidade(),
        legado,
      );
    });
  }
}
