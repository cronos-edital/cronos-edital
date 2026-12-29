import 'dart:convert';

import 'package:cronos_edital/controllers/edital_controller.dart';
import 'package:cronos_edital/db/app_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sufixo = DateTime.now().microsecondsSinceEpoch;
  final cA = 'cvA_$sufixo';
  final cB = 'cvB_$sufixo';
  final mA = 'mvA_$sufixo';
  final mB = 'mvB_$sufixo';
  final mLivre = 'mvL_$sufixo';

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await AppStorage.getInstance();
    Future<void> anexar(String chave, List<Map<String, dynamic>> novos) async {
      final bruto = storage.getString(chave);
      final atuais = bruto == null || bruto.isEmpty
          ? []
          : jsonDecode(bruto) as List;
      await storage.setString(chave, jsonEncode([...atuais, ...novos]));
    }

    await anexar('ct_concursos', [
      {'id': cA, 'nome': 'Edital A', 'banca': 'X'},
      {'id': cB, 'nome': 'Edital B', 'banca': 'Y'},
    ]);
    await anexar('ct_materias', [
      {
        'id': mA,
        'concursoId': cA,
        'nome': 'Português',
        'vinculoId': 'v_$sufixo',
      },
      {
        'id': mB,
        'concursoId': cB,
        'nome': 'Língua Portuguesa',
        'vinculoId': 'v_$sufixo',
      },
      {'id': mLivre, 'concursoId': cB, 'nome': 'Informática'},
    ]);
    await anexar('ct_sessoes', [
      {
        'id': 's1_$sufixo',
        'concursoId': cA,
        'materiaId': mA,
        'data': '2026-12-01',
        'duracaoSegundos': 3600,
      },
      {
        'id': 's2_$sufixo',
        'concursoId': cB,
        'materiaId': mB,
        'data': '2026-12-02',
        'duracaoSegundos': 1800,
      },
      {
        'id': 's3_$sufixo',
        'concursoId': cB,
        'materiaId': mLivre,
        'data': '2026-12-02',
        'duracaoSegundos': 600,
      },
    ]);
  });

  tearDownAll(() async {
    final storage = await AppStorage.getInstance();
    for (final chave in ['ct_sessoes', 'ct_materias', 'ct_concursos']) {
      final bruto = storage.getString(chave);
      final atuais = bruto == null || bruto.isEmpty
          ? []
          : jsonDecode(bruto) as List;
      final restantes = atuais
          .whereType<Map>()
          .where((r) => !r.values.any((v) => v.toString().contains('_$sufixo')))
          .toList();
      await storage.setString(chave, jsonEncode(restantes));
    }
  });

  test('matéria vinculada soma o tempo estudado nos outros editais', () async {
    final a = await EditalController.processarEdital(cA);
    final b = await EditalController.processarEdital(cB);

    final portuguesA = a.materiasDesteConcurso.firstWhere(
      (m) => m.materia.id == mA,
    );
    final portuguesB = b.materiasDesteConcurso.firstWhere(
      (m) => m.materia.id == mB,
    );
    expect(portuguesA.segundos, 5400);
    expect(portuguesB.segundos, 5400);
  });

  test('matéria sem vínculo não recebe tempo de outros editais', () async {
    final b = await EditalController.processarEdital(cB);
    final informatica = b.materiasDesteConcurso.firstWhere(
      (m) => m.materia.id == mLivre,
    );
    expect(informatica.segundos, 600);
  });

  test(
    'o total do edital reflete o tempo compartilhado sem contar em dobro',
    () async {
      final b = await EditalController.processarEdital(cB);
      expect(b.totalSegundosConcurso, 5400 + 600);
    },
  );
}
