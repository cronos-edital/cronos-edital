import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/db/fabrica_sqflite_desktop.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fabrica desktop abre um banco SQLite nativo', () async {
    final db = await fabricaSqfliteDesktop().openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);

    final linhas = await db.rawQuery('select 1 as valor');

    expect(linhas.single['valor'], 1);
  });

  test('no Linux o DatabaseHelper configura a fabrica sozinho', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final db = await DatabaseHelper.instance.database;
    addTearDown(() => deleteDatabase(db.path));

    final linhas = await db.rawQuery('select 1 as valor');

    expect(linhas.single['valor'], 1);
  });
}
