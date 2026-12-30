import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/servicos/pastas_biblioteca_service.dart';
import 'package:cronos_edital/servicos/recursos_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late AppStorage _s;

Future<List<Map<String, dynamic>>> _ler(String c) async {
  final b = _s.getString(c);
  if (b == null || b.isEmpty) return [];
  return (jsonDecode(b) as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _s = await AppStorage.getInstance();
    await _s.setString('ct_pastas_biblioteca', '[]');
    await _s.setString('ct_recursos', '[]');
  });

  test('cria pasta e subpasta, com nome limpo', () async {
    final a = await PastasBibliotecaService.criar('  Direito  ');
    expect(a.erro, isNull);
    final b = await PastasBibliotecaService.criar(
      'Constitucional',
      paiId: a.pasta!['id'] as String,
    );
    expect(b.pasta!['paiId'], a.pasta!['id']);
    expect((await _ler('ct_pastas_biblioteca')).first['nome'], 'Direito');
  });

  test('recusa nome vazio, repetido no nível e acima de 5 níveis', () async {
    expect((await PastasBibliotecaService.criar('  ')).erro, isNotNull);
    await PastasBibliotecaService.criar('Língua');
    expect((await PastasBibliotecaService.criar('LINGUA')).erro, isNotNull);
    String? pai;
    for (var i = 1; i <= 5; i++) {
      final r = await PastasBibliotecaService.criar('N$i', paiId: pai);
      expect(r.erro, isNull, reason: 'nível $i');
      pai = r.pasta!['id'] as String;
    }
    expect(
      (await PastasBibliotecaService.criar('N6', paiId: pai)).erro,
      isNotNull,
    );
  });

  test('renomear respeita nome único entre irmãs', () async {
    final a = (await PastasBibliotecaService.criar('A')).pasta!;
    await PastasBibliotecaService.criar('B');
    expect(
      (await PastasBibliotecaService.renomear(a['id'] as String, 'b')),
      isNotNull,
    );
    expect(
      (await PastasBibliotecaService.renomear(a['id'] as String, 'A2')),
      isNull,
    );
    expect((await _ler('ct_pastas_biblioteca')).first['nome'], 'A2');
  });

  test('mover recusa ciclo', () async {
    final a = (await PastasBibliotecaService.criar('A')).pasta!;
    final b = (await PastasBibliotecaService.criar(
      'B',
      paiId: a['id'] as String,
    )).pasta!;
    expect(
      await PastasBibliotecaService.mover(a['id'] as String, b['id'] as String),
      isNotNull,
    );
    expect(
      await PastasBibliotecaService.mover(b['id'] as String, null),
      isNull,
    );
    expect(
      (await _ler(
            'ct_pastas_biblioteca',
          )).firstWhere((p) => p['id'] == b['id'])['paiId'] ??
          '',
      '',
    );
  });

  test(
    'excluir sobe subpastas e itens para o pai, sem apagar conteúdo',
    () async {
      final a = (await PastasBibliotecaService.criar('A')).pasta!;
      final b = (await PastasBibliotecaService.criar(
        'B',
        paiId: a['id'] as String,
      )).pasta!;
      final c = (await PastasBibliotecaService.criar(
        'C',
        paiId: b['id'] as String,
      )).pasta!;
      await _s.setString(
        'ct_recursos',
        jsonEncode([
          {'id': 'r1', 'nome': 'x', 'tipo': 'pdf', 'pastaId': b['id']},
          {'id': 'r2', 'nome': 'y', 'tipo': 'pdf', 'pastaId': c['id']},
        ]),
      );
      await PastasBibliotecaService.excluir(b['id'] as String);

      final pastas = await _ler('ct_pastas_biblioteca');
      expect(pastas.any((p) => p['id'] == b['id']), isFalse);
      expect(pastas.firstWhere((p) => p['id'] == c['id'])['paiId'], a['id']);
      final r = await _ler('ct_recursos');
      expect(r.firstWhere((x) => x['id'] == 'r1')['pastaId'], a['id']);
      expect(r.firstWhere((x) => x['id'] == 'r2')['pastaId'], c['id']);
      expect(r.length, 2);
    },
  );

  test('excluir pasta da raiz leva itens e subpastas para a raiz', () async {
    final a = (await PastasBibliotecaService.criar('A')).pasta!;
    final b = (await PastasBibliotecaService.criar(
      'B',
      paiId: a['id'] as String,
    )).pasta!;
    await _s.setString(
      'ct_recursos',
      jsonEncode([
        {'id': 'r1', 'nome': 'x', 'tipo': 'pdf', 'pastaId': a['id']},
      ]),
    );
    await PastasBibliotecaService.excluir(a['id'] as String);
    final r = await _ler('ct_recursos');
    expect(r.single['pastaId'] ?? '', '');
    final bb = (await _ler('ct_pastas_biblioteca')).single;
    expect(bb['id'], b['id']);
    expect(bb['paiId'] ?? '', '');
  });

  test('RecursosService.moverParaPasta grava e limpa pastaId', () async {
    await _s.setString(
      'ct_recursos',
      jsonEncode([
        {'id': 'r1', 'nome': 'x', 'tipo': 'pdf'},
      ]),
    );
    await RecursosService.moverParaPasta('r1', 'pasta_1');
    expect((await _ler('ct_recursos')).single['pastaId'], 'pasta_1');
    await RecursosService.moverParaPasta('r1', null);
    expect((await _ler('ct_recursos')).single.containsKey('pastaId'), isFalse);
  });

  test('contagem de contagemPorPasta ignora pasta inexistente', () async {
    final a = (await PastasBibliotecaService.criar('A')).pasta!;
    await _s.setString(
      'ct_recursos',
      jsonEncode([
        {'id': 'r1', 'nome': 'x', 'tipo': 'pdf', 'pastaId': a['id']},
        {'id': 'r2', 'nome': 'y', 'tipo': 'pdf', 'pastaId': 'sumiu'},
      ]),
    );
    final pastas = await PastasBibliotecaService.listar();
    expect(pastas.length, 1);
    final n = await PastasBibliotecaService.contarItens(a['id'] as String);
    expect(n, 1);
  });
}
