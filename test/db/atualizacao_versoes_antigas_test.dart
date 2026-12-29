// Garante que atualizar o app nunca perde nem embaralha dados de uma instalação
// antiga. Os esquemas abaixo reproduzem a ORDEM FÍSICA das colunas em aparelhos
// reais: colunas acrescentadas por ALTER TABLE ficam no fim da tabela, e não na
// posição em que aparecem numa instalação nova.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:cronos_edital/db/database_helper.dart';

const _versaoAtual = 12;

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('versão nova do banco exige ampliar estes testes', () async {
    final db = await DatabaseHelper.instance.database;

    expect(
      await db.getVersion(),
      _versaoAtual,
      reason:
          'Ao mudar o esquema, acrescente aqui a atualização a partir da '
          'versão publicada antes de atualizar _versaoAtual.',
    );
  });

  test('instalação nascida na v1 mantém cada valor na sua coluna', () async {
    final db = await _abrirNascidoNaV1();
    await _semear(db);
    await db.insert('sessoes', _sessao('s1', topicoId: 'topico-1'));

    await _atualizar(db, 2);

    final sessao = (await db.query('sessoes')).single;
    expect(sessao, containsPair('concursoId', 'c1'));
    expect(sessao, containsPair('concursoNome', 'Concurso'));
    expect(sessao, containsPair('materiaId', 'm1'));
    expect(sessao, containsPair('materiaNome', 'Matéria'));
    expect(sessao, containsPair('topicoId', 'topico-1'));
    expect(sessao, containsPair('data', '2026-01-02'));
    expect(sessao, containsPair('horaInicio', '08:00'));
    expect(sessao, containsPair('duracaoSegundos', 120));
    expect(sessao, containsPair('origem', 'cronometro'));
    expect(sessao, containsPair('sincronizado', 0));
    await db.close();
  });

  test(
    'atualização direta da v1 acrescenta colunas sem perder dados',
    () async {
      final db = await _abrirV1Pura();
      await _semear(db);
      await db.insert('sessoes', {
        'id': 's1',
        'concursoId': 'c1',
        'materiaId': 'm1',
        'topicoId': 'topico-1',
        'duracaoSegundos': 120,
      });

      await _atualizar(db, 1);

      final sessao = (await db.query('sessoes')).single;
      expect(sessao['materiaId'], 'm1');
      expect(sessao['topicoId'], 'topico-1');
      expect(sessao['concursoNome'], isNull);
      expect(sessao['duracaoSegundos'], 120);
      await db.close();
    },
  );

  test('sessão com referência vazia não impede a atualização', () async {
    final db = await _abrirNascidoNaV1();
    await _semear(db);
    await db.insert('sessoes', _sessao('livre', concursoId: '', materiaId: ''));

    await _atualizar(db, 2);

    final sessao = (await db.query('sessoes')).single;
    expect(sessao['concursoId'], isNull);
    expect(sessao['materiaId'], isNull);
    expect(sessao['duracaoSegundos'], 120);
    await db.close();
  });

  test('sessão órfã preserva o histórico de estudo', () async {
    final db = await _abrirNascidoNaV1();
    await _semear(db);
    await db.insert(
      'sessoes',
      _sessao('orfa', concursoId: 'apagado', materiaId: 'apagada'),
    );

    await _atualizar(db, 2);

    final sessao = (await db.query('sessoes')).single;
    expect(sessao['id'], 'orfa');
    expect(sessao['concursoId'], isNull);
    expect(sessao['materiaId'], isNull);
    expect(sessao['concursoNome'], 'Concurso');
    expect(sessao['materiaNome'], 'Matéria');
    expect(sessao['duracaoSegundos'], 120);
    await db.close();
  });

  test(
    'atualização da v9 cria o banco de questões sem tocar nos dados',
    () async {
      final db = await _abrirNascidoNaV1();
      await _semear(db);
      await db.insert('sessoes', _sessao('s1'));
      await _atualizar(db, 2);
      await db.execute('DROP TABLE IF EXISTS questoes');
      await db.execute('DROP TABLE IF EXISTS cadernos');

      await _atualizar(db, 9);

      final tabelas = (await db.query(
        'sqlite_master',
        columns: ['name'],
        where: "type = 'table'",
      )).map((linha) => linha['name']);
      expect(tabelas, containsAll(['questoes', 'cadernos']));
      expect((await db.query('sessoes')).single['duracaoSegundos'], 120);
      await db.close();
    },
  );

  test(
    'atualização da v10 cria o rastreio de sincronização e marca os dados',
    () async {
      final db = await _abrirNascidoNaV1();
      await _semear(db);
      await db.insert('sessoes', _sessao('s1'));
      await _atualizar(db, 2);
      for (final t in [
        'sync_dirty',
        'sync_meta',
        'sync_outbox',
        'sync_quarantine',
      ]) {
        await db.execute('DROP TABLE IF EXISTS $t');
      }

      await _atualizar(db, 10);

      final dirty = await db.query('sync_dirty');
      expect(
        dirty.map((l) => '${l['collection']}:${l['recordId']}'),
        containsAll(['ct_concursos:c1', 'ct_materias:m1', 'ct_sessoes:s1']),
      );
      // Gatilhos ativos depois da migração.
      await db.update(
        'sessoes',
        {'duracaoSegundos': 5},
        where: 'id = ?',
        whereArgs: ['s1'],
      );
      expect((await db.query('sync_dirty')).length, dirty.length);
      expect((await db.query('sessoes')).single['duracaoSegundos'], 5);
      await db.close();
    },
  );

  test(
    'atualização da v11 acrescenta materias.vinculoId sem perder dados',
    () async {
      final db = await _abrirNascidoNaV1();
      await _semear(db);
      await db.insert('sessoes', _sessao('s1'));
      await _atualizar(db, 2);
      await db.execute('ALTER TABLE materias DROP COLUMN vinculoId');

      await _atualizar(db, 11);

      final materia = (await db.query('materias')).single;
      expect(materia['id'], 'm1');
      expect(materia['nome'], 'Matéria');
      expect(materia.containsKey('vinculoId'), isTrue);
      expect(materia['vinculoId'], isNull);
      await db.update('materias', {'vinculoId': 'v1'});
      expect((await db.query('materias')).single['vinculoId'], 'v1');
      expect((await db.query('sessoes')).single['duracaoSegundos'], 120);
      await db.close();
    },
  );

  test('reatualizar após voltar a uma versão antiga não quebra', () async {
    final db = await _abrirNascidoNaV1();
    await _semear(db);
    await db.insert('sessoes', _sessao('s1'));
    await _atualizar(db, 2);
    await db.update('concursos', {'payload': '{"cargo":"Analista"}'});

    // Um APK antigo regrava só o número da versão; as colunas continuam lá.
    for (var antiga = 1; antiga < _versaoAtual; antiga++) {
      await _atualizar(db, antiga);
    }

    expect((await db.query('concursos')).single['payload'], contains('cargo'));
    expect((await db.query('sessoes')).single['materiaId'], 'm1');
    await db.close();
  });
}

Future<void> _atualizar(Database db, int de) => db.transaction(
  (txn) =>
      DatabaseHelper.instance.upgradeDatabaseForTesting(txn, de, _versaoAtual),
);

Future<Database> _abrirV1Pura() => databaseFactory.openDatabase(
  inMemoryDatabasePath,
  options: OpenDatabaseOptions(
    version: 1,
    singleInstance: false,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE concursos (id TEXT PRIMARY KEY, nome TEXT, banca TEXT)',
      );
      await db.execute(
        'CREATE TABLE materias '
        '(id TEXT PRIMARY KEY, concursoId TEXT, nome TEXT)',
      );
      await db.execute(
        'CREATE TABLE sessoes (id TEXT PRIMARY KEY, concursoId TEXT, '
        'materiaId TEXT, topicoId TEXT, data TEXT, horaInicio TEXT, '
        'duracaoSegundos INTEGER, origem TEXT, '
        'sincronizado INTEGER DEFAULT 0)',
      );
    },
  ),
);

/// Instalação criada na v1 e já levada à v2.
Future<Database> _abrirNascidoNaV1() async {
  final db = await _abrirV1Pura();
  // As colunas novas da v2 entram no fim da tabela.
  await db.execute('ALTER TABLE sessoes ADD COLUMN concursoNome TEXT');
  await db.execute('ALTER TABLE sessoes ADD COLUMN materiaNome TEXT');
  return db;
}

Future<void> _semear(Database db) async {
  await db.insert('concursos', {'id': 'c1', 'nome': 'Concurso', 'banca': 'B'});
  await db.insert('materias', {
    'id': 'm1',
    'concursoId': 'c1',
    'nome': 'Matéria',
  });
}

Map<String, Object?> _sessao(
  String id, {
  String concursoId = 'c1',
  String materiaId = 'm1',
  String? topicoId,
}) => {
  'id': id,
  'concursoId': concursoId,
  'concursoNome': 'Concurso',
  'materiaId': materiaId,
  'materiaNome': 'Matéria',
  'topicoId': topicoId,
  'data': '2026-01-02',
  'horaInicio': '08:00',
  'duracaoSegundos': 120,
  'origem': 'cronometro',
  'sincronizado': 0,
};
