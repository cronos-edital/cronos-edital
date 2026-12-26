import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tracker_editais/db/database_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no Windows o DatabaseHelper configura a fabrica sozinho', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    databaseFactory = null;

    final db = await DatabaseHelper.instance.database;
    addTearDown(() => deleteDatabase(db.path));

    final linhas = await db.rawQuery('select 1 as valor');

    expect(linhas.single['valor'], 1);
  });
}
