import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:cronos_edital/db/database_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  for (var version = 1; version <= 9; version++) {
    test('migra banco v$version sequencialmente até v10', () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: (db, _) => _criarFixture(db, version),
        ),
      );

      await DatabaseHelper.instance.upgradeDatabaseForTesting(db, version, 10);

      final concursos = await db.query('concursos');
      final materias = await db.query('materias');
      final sessoes = await db.query('sessoes');
      expect(concursos.single['id'], 'concurso-fixture');
      expect(materias.single['concursoId'], 'concurso-fixture');
      expect(sessoes.single['id'], 'sessao-fixture');

      final colunasConcursos = await db.rawQuery(
        'PRAGMA table_info(concursos)',
      );
      expect(colunasConcursos.any((row) => row['name'] == 'payload'), isTrue);

      final tabelas = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final nomesTabelas = tabelas.map((row) => row['name']).toSet();
      expect(
        nomesTabelas,
        containsAll(<Object>{
          'domain_records',
          'app_settings',
          'questoes',
          'cadernos',
        }),
      );

      final indices = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index'",
      );
      final nomesIndices = indices.map((row) => row['name']).toSet();
      expect(
        nomesIndices,
        containsAll(<Object>{
          'idx_sessoes_data',
          'idx_sessoes_concurso',
          'idx_questoes_filtro',
        }),
      );

      await db.close();
    });
  }

  test(
    'migra v11 para v12 adicionando materias.vinculoId sem perder dados',
    () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 9,
          onCreate: (db, _) => _criarFixture(db, 9),
        ),
      );

      await DatabaseHelper.instance.upgradeDatabaseForTesting(db, 9, 12);

      final colunas = await db.rawQuery('PRAGMA table_info(materias)');
      expect(colunas.any((row) => row['name'] == 'vinculoId'), isTrue);
      final materias = await db.query('materias');
      expect(materias.single['id'], isNotNull);
      expect(materias.single['vinculoId'], isNull);
      await db.close();
    },
  );

  test('migração interrompida faz rollback da alteração parcial', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => _criarFixture(db, 1),
      ),
    );

    await expectLater(
      db.transaction((txn) async {
        await DatabaseHelper.instance.upgradeDatabaseForTesting(txn, 1, 10);
        throw StateError('falha simulada durante a migração');
      }),
      throwsA(isA<StateError>()),
    );

    final colunas = await db.rawQuery('PRAGMA table_info(concursos)');
    expect(colunas.any((row) => row['name'] == 'logoBase64'), isFalse);
    expect(colunas.any((row) => row['name'] == 'payload'), isFalse);
    final integridade = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE name = 'concursos_integrity'",
    );
    expect(integridade, isEmpty);
    final tabelaQuestoes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE name = 'questoes'",
    );
    expect(tabelaQuestoes, isEmpty);
    await db.close();
  });
}

Future<void> _criarFixture(DatabaseExecutor db, int version) async {
  await db.execute('''
    CREATE TABLE concursos (
      id TEXT PRIMARY KEY,
      nome TEXT,
      banca TEXT${version >= 6 ? ', logoBase64 TEXT, logoEmoji TEXT' : ''}${version >= 7 ? ', updatedAt TEXT' : ''}${version >= 9 ? ', payload TEXT' : ''}
    )
  ''');
  await db.execute('''
    CREATE TABLE materias (
      id TEXT PRIMARY KEY,
      concursoId TEXT NOT NULL,
      nome TEXT${version >= 7 ? ', updatedAt TEXT' : ''}
    )
  ''');
  await db.execute('''
    CREATE TABLE sessoes (
      id TEXT PRIMARY KEY,
      concursoId TEXT,
      ${version >= 2 ? 'concursoNome TEXT,' : ''}
      materiaId TEXT,
      ${version >= 2 ? 'materiaNome TEXT,' : ''}
      topicoId TEXT,
      data TEXT,
      horaInicio TEXT,
      duracaoSegundos INTEGER,
      origem TEXT,
      sincronizado INTEGER DEFAULT 0${version >= 7 ? ', updatedAt TEXT' : ''}
    )
  ''');
  await db.insert('concursos', {
    'id': 'concurso-fixture',
    'nome': 'Concurso preservado',
    'banca': 'Banca fixture',
  });
  await db.insert('materias', {
    'id': 'materia-fixture',
    'concursoId': 'concurso-fixture',
    'nome': 'Matéria preservada',
  });
  await db.insert('sessoes', {
    'id': 'sessao-fixture',
    'concursoId': 'concurso-fixture',
    'materiaId': 'materia-fixture',
    'duracaoSegundos': 120,
  });

  if (version >= 3) {
    await db.execute('''
      CREATE TABLE domain_records (
        collection TEXT NOT NULL,
        recordId TEXT NOT NULL,
        position INTEGER NOT NULL,
        payload TEXT NOT NULL,
        PRIMARY KEY (collection, recordId)
      )
    ''');
    await db.insert('domain_records', {
      'collection': 'ct_flashcards',
      'recordId': 'flashcard-fixture',
      'position': 0,
      'payload': '{"id":"flashcard-fixture"}',
    });
  }
  if (version >= 4) {
    await db.execute(
      'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    await db.insert('app_settings', {'key': 'tema', 'value': 'dark'});
  }
  if (version >= 5) {
    await db.execute('CREATE INDEX idx_sessoes_data ON sessoes (data)');
    await db.execute(
      'CREATE INDEX idx_sessoes_concurso ON sessoes (concursoId)',
    );
  }
}
