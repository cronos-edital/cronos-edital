import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/telas/tela_cadastro_edital.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sufixo = DateTime.now().microsecondsSinceEpoch;
  final cId = 'ce_$sufixo';

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final s = await AppStorage.getInstance();
    await s.setString(
      'ct_concursos',
      jsonEncode([
        {'id': cId, 'nome': 'Edital', 'banca': 'X'},
      ]),
    );
    await s.setString(
      'ct_materias',
      jsonEncode([
        {'id': 'm1_$sufixo', 'concursoId': cId, 'nome': 'Português'},
        {'id': 'm2_$sufixo', 'concursoId': cId, 'nome': 'Informática'},
      ]),
    );
    await s.setString(
      'ct_topicos',
      jsonEncode([
        {'id': 't1_$sufixo', 'materiaId': 'm1_$sufixo', 'nome': 'Crase'},
      ]),
    );
  });

  testWidgets('editar edital mostra as matérias que ele já tem', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(500, 1600));
    await tester.pumpWidget(
      MaterialApp(
        home: TelaCadastroEdital(
          concursoExistente: {'id': cId, 'nome': 'Edital', 'banca': 'X'},
        ),
      ),
    );
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 200)),
    );
    await tester.tap(find.text('Próximo →').first);
    await tester.pump();
    await tester.tap(find.text('Próximo →').first);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Matérias deste edital (2)'), findsOneWidget);
    expect(find.textContaining('Português (1 tópicos)'), findsOneWidget);
    expect(find.textContaining('Informática'), findsOneWidget);
  });
}
