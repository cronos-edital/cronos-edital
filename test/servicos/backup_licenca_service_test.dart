import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/modelos/questao.dart';
import 'package:tracker_editais/servicos/backup_licenca_service.dart';
import 'package:tracker_editais/servicos/banco_questoes_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempDir;
  late BackupLicencaService backup;
  late BancoQuestoesService banco;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('backup_test_');
    backup = BackupLicencaService(resolverDiretorio: () async => tempDir);
    banco = BancoQuestoesService();
    final db = await DatabaseHelper.instance.database;
    await db.delete('questoes');
    await db.delete('cadernos');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('criarBackup grava um arquivo JSON com questões e cadernos', () async {
    await banco.adicionarQuestao(
      const Questao(
        id: 'q1',
        enunciado: 'Enunciado',
        alternativas: ['A', 'B'],
        gabarito: 0,
        banca: 'CESPE',
      ),
    );
    await banco.salvarCaderno(
      'Caderno 1',
      const FiltroQuestoes(banca: 'CESPE'),
    );

    final arquivo = await backup.criarBackup();

    expect(await arquivo.exists(), isTrue);
    expect(arquivo.path, startsWith(tempDir.path));
    expect(arquivo.path, contains('backup-banco-questoes-'));
  });

  test('restaurarBackup importa questões e cadernos de volta', () async {
    await banco.adicionarQuestao(
      const Questao(
        id: 'q1',
        enunciado: 'Enunciado',
        alternativas: ['A', 'B'],
        gabarito: 0,
        banca: 'CESPE',
      ),
    );
    await banco.salvarCaderno(
      'Caderno 1',
      const FiltroQuestoes(banca: 'CESPE'),
    );
    final arquivo = await backup.criarBackup();

    // Simula reinstalação: esvazia o banco antes de restaurar.
    final db = await DatabaseHelper.instance.database;
    await db.delete('questoes');
    await db.delete('cadernos');

    final resultado = await backup.restaurarBackup(arquivo);

    expect(resultado.questoesRestauradas, 1);
    expect(resultado.cadernosRestaurados, 1);
    expect(await banco.listarQuestoes(), hasLength(1));
    expect(await banco.listarCadernos(), hasLength(1));
  });

  test(
    'restaurarBackup é idempotente -- não duplica ao restaurar 2x',
    () async {
      await banco.adicionarQuestao(
        const Questao(
          id: 'q1',
          enunciado: 'Enunciado',
          alternativas: ['A', 'B'],
          gabarito: 0,
        ),
      );
      final arquivo = await backup.criarBackup();

      await backup.restaurarBackup(arquivo);
      final resultadoSegundaVez = await backup.restaurarBackup(arquivo);

      expect(resultadoSegundaVez.questoesRestauradas, 0);
      expect(await banco.listarQuestoes(), hasLength(1));
    },
  );

  test(
    'restaurarBackup importa só registros válidos de backup adulterado',
    () async {
      final arquivo = File('${tempDir.path}/adulterado.json');
      await arquivo.writeAsString(
        jsonEncode(<String, Object?>{
          'versaoFormato': BackupLicencaService.versaoFormato,
          'deviceCode': 'X',
          'questoes': [
            {
              'id': 'boa',
              'enunciado': 'Enunciado',
              'alternativas': jsonEncode(['A', 'B']),
              'gabarito': 1,
            },
            {
              'id': 'coluna-extra',
              'enunciado': 'E',
              'alternativas': jsonEncode(['A', 'B']),
              'gabarito': 0,
              'x) VALUES (1); DROP TABLE questoes; --': 1,
            },
            {'id': 123, 'enunciado': 'E', 'alternativas': '[]', 'gabarito': 0},
            {
              'id': 'gabarito-fora',
              'enunciado': 'E',
              'alternativas': jsonEncode(['A']),
              'gabarito': 5,
            },
            {
              'id': 'json-ruim',
              'enunciado': 'E',
              'alternativas': '{',
              'gabarito': 0,
            },
            {
              'id': 'sem-enunciado',
              'enunciado': '',
              'alternativas': jsonEncode(['A', 'B']),
              'gabarito': 0,
            },
          ],
          'cadernos': [
            {'id': 'c1', 'nome': 'Caderno', 'filtroBanca': 'CESPE'},
            {'id': 'c2', 'nome': 7},
            {'id': '', 'nome': 'Sem id'},
          ],
        }),
      );

      final resultado = await backup.restaurarBackup(arquivo);

      final ids = (await banco.listarQuestoes()).map((q) => q.id).toSet();
      expect(ids, {'boa', 'coluna-extra'});
      expect(resultado.questoesRestauradas, 2);
      expect(resultado.cadernosRestaurados, 1);
      expect(resultado.registrosInvalidos, 6);
      expect((await banco.listarCadernos()).single.filtro.banca, 'CESPE');
    },
  );

  test(
    'restaurarBackup rejeita arquivo que não é um backup reconhecido',
    () async {
      final arquivoInvalido = File('${tempDir.path}/invalido.json');
      await arquivoInvalido.writeAsString('{"qualquer":"coisa"}');

      expect(
        () => backup.restaurarBackup(arquivoInvalido),
        throwsA(isA<FormatException>()),
      );
    },
  );
}
