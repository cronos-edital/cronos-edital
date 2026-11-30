import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/servicos/banco_questoes_service.dart';
import 'package:tracker_editais/servicos/importacao_questoes_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late ImportacaoQuestoesService importacao;
  late BancoQuestoesService banco;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    importacao = ImportacaoQuestoesService();
    banco = BancoQuestoesService();
    final db = await DatabaseHelper.instance.database;
    await db.delete('questoes');
  });

  Map<String, Object?> questao(String enunciado, {Object? gabarito = 1}) => {
    'banca': 'CEBRASPE',
    'ano': '2024',
    'materia': 'Português',
    'enunciado': enunciado,
    'alternativas': ['Certo', 'Errado'],
    'gabarito': gabarito,
  };

  test('importa o exemplo documentado em docs/', () async {
    final texto = File(
      'docs/questoes/exemplo-importacao.json',
    ).readAsStringSync();

    final resultado = await importacao.importar(texto);

    expect(resultado.invalidas, 0);
    expect(resultado.importadas, greaterThanOrEqualTo(3));
    expect(await banco.listarQuestoes(), hasLength(resultado.importadas));
  });

  test('aceita lista direta e objeto com formato e versão', () async {
    final lista = jsonEncode([questao('Q1')]);
    final objeto = jsonEncode({
      'formato': 'cronos-questoes',
      'versao': 1,
      'questoes': [questao('Q2')],
    });

    expect((await importacao.importar(lista)).importadas, 1);
    expect((await importacao.importar(objeto)).importadas, 1);
    expect(await banco.listarQuestoes(), hasLength(2));
  });

  test('importar o mesmo arquivo duas vezes não duplica', () async {
    final texto = jsonEncode([questao('Q1'), questao('Q2')]);

    await importacao.importar(texto);
    final segunda = await importacao.importar(texto);

    expect(segunda.importadas, 0);
    expect(segunda.duplicadas, 2);
    expect(await banco.listarQuestoes(), hasLength(2));
  });

  test('aceita gabarito por letra e descarta questões inválidas', () async {
    final texto = jsonEncode([
      questao('Letra', gabarito: 'B'),
      questao('Fora da faixa', gabarito: 3),
      questao('', gabarito: 0),
      {
        'enunciado': 'Uma alternativa',
        'alternativas': ['A'],
        'gabarito': 0,
      },
      'não é objeto',
      {'enunciado': 'Tipos errados', 'alternativas': 'A,B', 'gabarito': 0},
    ]);

    final resultado = await importacao.importar(texto);

    expect(resultado.importadas, 1);
    expect(resultado.invalidas, 5);
    expect((await banco.listarQuestoes()).single.gabarito, 1);
  });

  test('rejeita arquivo que não é JSON de questões', () async {
    expect(
      () => importacao.importar('{"formato":"outro","questoes":[]}'),
      throwsA(isA<FormatException>()),
    );
    expect(() => importacao.importar('{'), throwsA(isA<FormatException>()));
    expect(
      () => importacao.importar(
        jsonEncode(List.filled(ImportacaoQuestoesService.maxQuestoes + 1, {})),
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
