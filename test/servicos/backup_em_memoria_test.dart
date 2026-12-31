import 'dart:convert';

import 'package:cronos_edital/db/database_helper.dart';
import 'package:cronos_edital/modelos/questao.dart';
import 'package:cronos_edital/servicos/backup_licenca_service.dart';
import 'package:cronos_edital/servicos/banco_questoes_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// No navegador não há pasta de documentos nem `File`: o backup precisa ser
/// gerado e restaurado só em memória (texto), sem tocar o disco.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late BackupLicencaService backup;
  late BancoQuestoesService banco;

  Future<void> semear() => banco.adicionarQuestao(
    const Questao(
      id: 'q1',
      enunciado: 'Enunciado',
      alternativas: ['A', 'B'],
      gabarito: 0,
      banca: 'CESPE',
    ),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Falha alto se alguém tentar gravar em disco.
    backup = BackupLicencaService(
      resolverDiretorio: () async => throw StateError('sem disco'),
    );
    banco = BancoQuestoesService();
    final db = await DatabaseHelper.instance.database;
    await db.delete('questoes');
    await db.delete('cadernos');
  });

  test('gerarBackup devolve nome e JSON sem usar o disco', () async {
    await semear();

    final gerado = await backup.gerarBackup();

    expect(gerado.nome, startsWith('backup-banco-questoes-'));
    expect(gerado.nome, endsWith('.json'));
    final dados = jsonDecode(gerado.conteudo) as Map;
    expect(dados['versaoFormato'], BackupLicencaService.versaoFormato);
    expect((dados['questoes'] as List).single['id'], 'q1');
  });

  test('restaurarDeTexto recupera o que gerarBackup gerou', () async {
    await semear();
    final gerado = await backup.gerarBackup();
    final db = await DatabaseHelper.instance.database;
    await db.delete('questoes');

    final r = await backup.restaurarDeTexto(gerado.conteudo);

    expect(r.questoesRestauradas, 1);
    expect(await db.query('questoes'), hasLength(1));
  });

  test('restaurarDeTexto rejeita texto que não é backup', () async {
    expect(
      () => backup.restaurarDeTexto('{"qualquer":"coisa"}'),
      throwsA(isA<FormatException>()),
    );
  });
}
