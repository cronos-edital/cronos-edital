import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  static Future<String> resolverNomeBancoParaCompatibilidade() async {
    final dbPath = await getDatabasesPath();
    final nomes = ['track_concursos.db', 'editais_pro.db'];

    for (final nome in nomes) {
      final arquivo = join(dbPath, nome);
      final exists = await databaseExists(arquivo);
      if (exists) return nome;
    }

    return 'track_concursos.db';
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    final nomeBanco = await resolverNomeBancoParaCompatibilidade();
    _database = await _initDB(nomeBanco);
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 7,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE sessoes ADD COLUMN concursoNome TEXT');
      await db.execute('ALTER TABLE sessoes ADD COLUMN materiaNome TEXT');
    }
    if (oldVersion < 3) {
      await _createDomainRecordsTable(db);
    }
    if (oldVersion < 4) {
      await _createSettingsTable(db);
    }
    if (oldVersion < 5) {
      await _createSessionIndexes(db);
    }
    if (oldVersion < 6) {
      await db.execute('ALTER TABLE concursos ADD COLUMN logoBase64 TEXT');
      await db.execute('ALTER TABLE concursos ADD COLUMN logoEmoji TEXT');
    }
    if (oldVersion < 7) {
      await db.execute('ALTER TABLE concursos ADD COLUMN updatedAt TEXT');
      await db.execute('ALTER TABLE materias ADD COLUMN updatedAt TEXT');
      await db.execute('ALTER TABLE sessoes ADD COLUMN updatedAt TEXT');
    }
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE concursos (
        id TEXT PRIMARY KEY,
        nome TEXT,
        banca TEXT,
        logoBase64 TEXT,
        logoEmoji TEXT,
        updatedAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE materias (
        id TEXT PRIMARY KEY,
        concursoId TEXT,
        nome TEXT,
        updatedAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE sessoes (
        id TEXT PRIMARY KEY,
        concursoId TEXT,
        concursoNome TEXT,
        materiaId TEXT,
        materiaNome TEXT,
        topicoId TEXT,
        data TEXT,
        horaInicio TEXT,
        duracaoSegundos INTEGER,
        origem TEXT,
        sincronizado INTEGER DEFAULT 0,
        updatedAt TEXT
      )
    ''');
    await _createDomainRecordsTable(db);
    await _createSettingsTable(db);
    await _createSessionIndexes(db);
  }

  Future<void> _createDomainRecordsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS domain_records (
        collection TEXT NOT NULL,
        recordId TEXT NOT NULL,
        position INTEGER NOT NULL,
        payload TEXT NOT NULL,
        PRIMARY KEY (collection, recordId)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_domain_records_collection_position
      ON domain_records (collection, position)
    ''');
  }

  Future<void> _createSettingsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createSessionIndexes(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sessoes_data ON sessoes (data)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sessoes_concurso ON sessoes (concursoId)',
    );
  }

  Future<String?> lerConfiguracao(String key) async {
    final db = await instance.database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> salvarConfiguracao(String key, String value) async {
    final db = await instance.database;
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> removerConfiguracao(String key) async {
    final db = await instance.database;
    await db.delete('app_settings', where: 'key = ?', whereArgs: [key]);
  }

  Future<List<dynamic>> lerColecaoDominios(String collection) async {
    final db = await instance.database;
    final rows = await db.query(
      'domain_records',
      columns: ['payload'],
      where: 'collection = ?',
      whereArgs: [collection],
      orderBy: 'position ASC',
    );
    return rows.map((row) => jsonDecode(row['payload']! as String)).toList();
  }

  Future<void> substituirColecaoDominios(
    String collection,
    List<dynamic> records,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      // Grava só o que mudou em vez de apagar a coleção inteira e reinserir
      // tudo de novo. Todo `AppStorage.setString`/`.remove` de uma coleção
      // de domínio (tópicos, flashcards, revisões, log de flashcards, etc.)
      // passa por aqui com a LISTA INTEIRA — e o caso mais comum de longe é
      // "adicionar 1 registro no fim" (1 flashcard, 1 revisão, 1 log de
      // estudo). Sem esse diff, cada uma dessas ações reescrevia no SQLite
      // a coleção inteira, o que piora a cada dia de uso acumulado.
      final existentes = await txn.query(
        'domain_records',
        columns: ['recordId', 'position', 'payload'],
        where: 'collection = ?',
        whereArgs: [collection],
      );
      final existentesPorId = {
        for (final row in existentes)
          row['recordId'] as String: (
            row['position'] as int,
            row['payload'] as String,
          ),
      };

      final idsNovos = <String>{};
      final batch = txn.batch();
      var houveEscrita = false;

      for (var index = 0; index < records.length; index++) {
        final record = records[index];
        final map = record is Map ? Map<String, dynamic>.from(record) : null;
        final id = map?['id']?.toString();
        final recordId = id == null || id.isEmpty ? 'position_$index' : id;
        idsNovos.add(recordId);

        final payload = jsonEncode(record);
        final atual = existentesPorId[recordId];
        if (atual != null && atual.$1 == index && atual.$2 == payload) {
          continue; // já está salvo exatamente assim — não regrava
        }

        houveEscrita = true;
        batch.insert('domain_records', {
          'collection': collection,
          'recordId': recordId,
          'position': index,
          'payload': payload,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      final idsRemovidos = existentesPorId.keys.toSet().difference(idsNovos);
      if (idsRemovidos.isNotEmpty) {
        final placeholders = List.filled(idsRemovidos.length, '?').join(',');
        batch.delete(
          'domain_records',
          where: 'collection = ? AND recordId IN ($placeholders)',
          whereArgs: [collection, ...idsRemovidos],
        );
        houveEscrita = true;
      }

      if (houveEscrita) {
        await batch.commit(noResult: true);
      }
    });
  }

  Future<void> migrarPreferenciasDeDominio(SharedPreferences prefs) async {
    for (final key in _colecoesMigraveis) {
      final json = prefs.getString(key);
      if (json == null || json.isEmpty) continue;
      final registros = jsonDecode(json);
      if (registros is! List) continue;
      if (key == 'ct_concursos') {
        await sincronizarConcursos(
          registros.whereType<Map>().map(Map<String, dynamic>.from).toList(),
        );
        await prefs.remove(key);
        continue;
      }
      if (key == 'ct_materias') {
        await sincronizarMaterias(
          registros.whereType<Map>().map(Map<String, dynamic>.from).toList(),
        );
        await prefs.remove(key);
        continue;
      }
      if (key == 'ct_sessoes') {
        await substituirSessoes(
          registros.whereType<Map>().map(Map<String, dynamic>.from).toList(),
        );
        await prefs.remove(key);
        continue;
      }
      final existentes = await lerColecaoDominios(key);
      if (existentes.isEmpty && registros.isNotEmpty) {
        await substituirColecaoDominios(key, registros);
      }
      await prefs.remove(key);
    }
  }

  static const _colecoesMigraveis = <String>{
    'ct_concursos',
    'ct_materias',
    'ct_topicos',
    'ct_subtopicos',
    'ct_sessoes',
    'ct_questoes',
    'ct_excluidos_concursos',
    'ct_simulados',
    'ct_recursos',
    'ct_flashcard_decks',
    'ct_flashcards',
    'ct_flashcard_log',
    'ct_revisoes',
  };

  Future<void> inserirSessao(Map<String, dynamic> sessao) async {
    final db = await instance.database;
    final registro = Map<String, dynamic>.from(sessao);
    registro['sincronizado'] = 0;
    await db.insert(
      'sessoes',
      registro,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> getSessoesNaoSincronizadas() async {
    final db = await instance.database;
    final result = await db.query(
      'sessoes',
      where: 'sincronizado = ?',
      whereArgs: [0],
    );
    return result.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> getSessoes() async {
    final db = await instance.database;
    final result = await db.query(
      'sessoes',
      orderBy: 'data DESC, horaInicio DESC',
    );
    return result.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Set<String>> getDiasEstudados() async {
    final db = await instance.database;
    final rows = await db.rawQuery('''
      SELECT DISTINCT substr(data, 1, 10) AS dia
      FROM sessoes
      WHERE duracaoSegundos > 0 AND data IS NOT NULL AND length(data) >= 10
    ''');
    return rows
        .map((row) => row['dia']?.toString())
        .whereType<String>()
        .toSet();
  }

  Future<Map<String, int>> getSegundosPorConcurso() async {
    final db = await instance.database;
    final rows = await db.rawQuery('''
      SELECT concursoId, COALESCE(SUM(duracaoSegundos), 0) AS segundos
      FROM sessoes
      WHERE concursoId IS NOT NULL AND concursoId != ''
      GROUP BY concursoId
    ''');
    return {
      for (final row in rows)
        row['concursoId'].toString(): (row['segundos'] as num?)?.toInt() ?? 0,
    };
  }

  Future<Map<String, int>> getSegundosPorDia({required DateTime desde}) async {
    final db = await instance.database;
    final inicio = desde.toIso8601String().substring(0, 10);
    final rows = await db.rawQuery(
      '''
      SELECT substr(data, 1, 10) AS dia, COALESCE(SUM(duracaoSegundos), 0) AS segundos
      FROM sessoes
      WHERE data >= ? AND duracaoSegundos > 0
      GROUP BY substr(data, 1, 10)
    ''',
      [inicio],
    );
    return {
      for (final row in rows)
        row['dia'].toString(): (row['segundos'] as num?)?.toInt() ?? 0,
    };
  }

  Future<void> substituirSessoes(List<Map<String, dynamic>> sessoes) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      // Payloads de sincronização são parciais: ausência não autoriza apagar.
      // A transação garante rollback automático se qualquer upsert falhar.
      for (final sessao in sessoes) {
        final id = sessao['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final existente = await txn.query(
          'sessoes',
          columns: ['updatedAt', 'sincronizado'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (existente.isNotEmpty &&
            (existente.first['sincronizado'] as int? ?? 1) == 0) {
          // Mantém a fila local pendente até confirmação individual.
          continue;
        }
        if (existente.isNotEmpty &&
            !_aceitarAtualizacao(
              sessao['updatedAt']?.toString(),
              existente.first['updatedAt']?.toString(),
            )) {
          continue;
        }
        await txn.insert('sessoes', {
          'id': id,
          'concursoId': sessao['concursoId']?.toString(),
          'concursoNome': sessao['concursoNome']?.toString(),
          'materiaId': sessao['materiaId']?.toString(),
          'materiaNome': sessao['materiaNome']?.toString(),
          'topicoId': sessao['topicoId']?.toString(),
          'data': sessao['data']?.toString(),
          'horaInicio': sessao['horaInicio']?.toString(),
          'duracaoSegundos': sessao['duracaoSegundos'] as int? ?? 0,
          'origem': sessao['origem']?.toString(),
          'sincronizado': sessao['sincronizado'] as int? ?? 1,
          'updatedAt': sessao['updatedAt']?.toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> substituirConcursosLocais(
    List<Map<String, dynamic>> concursos,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('concursos');
      for (final concurso in concursos) {
        final id = concurso['id']?.toString();
        if (id == null || id.isEmpty) continue;
        await txn.insert('concursos', {
          'id': id,
          'nome': (concurso['nome'] ?? '').toString(),
          'banca': (concurso['banca'] ?? '').toString(),
          'logoBase64': concurso['logoBase64']?.toString(),
          'logoEmoji': concurso['logoEmoji']?.toString(),
          'updatedAt': concurso['updatedAt']?.toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> substituirMateriasLocais(
    List<Map<String, dynamic>> materias,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('materias');
      for (final materia in materias) {
        final id = materia['id']?.toString();
        if (id == null || id.isEmpty) continue;
        await txn.insert('materias', {
          'id': id,
          'concursoId':
              (materia['concursoId'] ??
                      materia['concurso_id'] ??
                      materia['id_concurso'] ??
                      '')
                  .toString(),
          'nome': (materia['nome'] ?? '').toString(),
          'updatedAt': materia['updatedAt']?.toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> substituirSessoesLocais(
    List<Map<String, dynamic>> sessoes,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('sessoes');
      for (final sessao in sessoes) {
        final id = sessao['id']?.toString();
        if (id == null || id.isEmpty) continue;
        await txn.insert('sessoes', {
          'id': id,
          'concursoId': sessao['concursoId']?.toString(),
          'concursoNome': sessao['concursoNome']?.toString(),
          'materiaId': sessao['materiaId']?.toString(),
          'materiaNome': sessao['materiaNome']?.toString(),
          'topicoId': sessao['topicoId']?.toString(),
          'data': sessao['data']?.toString(),
          'horaInicio': sessao['horaInicio']?.toString(),
          'duracaoSegundos': sessao['duracaoSegundos'] as int? ?? 0,
          'origem': sessao['origem']?.toString(),
          'sincronizado': sessao['sincronizado'] as int? ?? 0,
          'updatedAt': sessao['updatedAt']?.toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> marcarSessoesComoSincronizadas(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await instance.database;
    final batch = db.batch();
    for (String id in ids) {
      batch.update(
        'sessoes',
        {'sincronizado': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> sincronizarConcursos(
    List<Map<String, dynamic>> concursos,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      // Upsert incremental: registros ausentes no payload permanecem locais.
      for (final c in concursos) {
        final id = c['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final existente = await txn.query(
          'concursos',
          columns: ['updatedAt'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (existente.isNotEmpty &&
            !_aceitarAtualizacao(
              c['updatedAt']?.toString(),
              existente.first['updatedAt']?.toString(),
            )) {
          continue;
        }
        await txn.insert('concursos', {
          'id': id,
          'nome': (c['nome'] ?? '').toString(),
          'banca': (c['banca'] ?? '').toString(),
          'logoBase64': c['logoBase64']?.toString(),
          'logoEmoji': c['logoEmoji']?.toString(),
          'updatedAt': c['updatedAt']?.toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> sincronizarMaterias(List<Map<String, dynamic>> materias) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      // Ausência não é deleção; a operação é incremental e transacional.
      for (final m in materias) {
        final id = m['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final concursoId =
            (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '')
                .toString();
        final existente = await txn.query(
          'materias',
          columns: ['updatedAt'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (existente.isNotEmpty &&
            !_aceitarAtualizacao(
              m['updatedAt']?.toString(),
              existente.first['updatedAt']?.toString(),
            )) {
          continue;
        }
        await txn.insert('materias', {
          'id': id,
          'concursoId': concursoId,
          'nome': (m['nome'] ?? '').toString(),
          'updatedAt': m['updatedAt']?.toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  /// Política explícita: vence o registro com updatedAt mais recente.
  /// Payloads sem timestamp usam last-write-wins para compatibilidade legada.
  bool _aceitarAtualizacao(String? incoming, String? existing) {
    if (incoming == null ||
        incoming.isEmpty ||
        existing == null ||
        existing.isEmpty) {
      return true;
    }
    final incomingAt = DateTime.tryParse(incoming);
    final existingAt = DateTime.tryParse(existing);
    if (incomingAt == null || existingAt == null) return true;
    return !incomingAt.isBefore(existingAt);
  }

  Future<List<Map<String, dynamic>>> getConcursos() async {
    final db = await instance.database;
    final result = await db.query('concursos');
    return result.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> getMateriasPorConcurso(
    String concursoId,
  ) async {
    final db = await instance.database;
    final result = await db.query(
      'materias',
      where: 'concursoId = ?',
      whereArgs: [concursoId],
    );
    return result.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> inserirConcursoLocal(Map<String, dynamic> concurso) async {
    final db = await instance.database;
    await db.insert(
      'concursos',
      concurso,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> inserirMateriaLocal(Map<String, dynamic> materia) async {
    final db = await instance.database;
    await db.insert(
      'materias',
      materia,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> substituirConcursoComMaterias(
    Map<String, dynamic> concurso,
    List<Map<String, dynamic>> materias,
  ) async {
    final concursoId = concurso['id']?.toString();
    if (concursoId == null || concursoId.isEmpty) {
      throw ArgumentError('Concurso sem identificador.');
    }

    final db = await instance.database;
    await db.transaction((txn) async {
      final existente = await txn.query(
        'concursos',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [concursoId],
        limit: 1,
      );
      if (existente.isNotEmpty) {
        throw StateError('O concurso $concursoId já está instalado.');
      }
      await txn.insert('concursos', {
        'id': concursoId,
        'nome': (concurso['nome'] ?? '').toString(),
        'banca': (concurso['banca'] ?? '').toString(),
        'logoBase64': concurso['logoBase64']?.toString(),
        'logoEmoji': concurso['logoEmoji']?.toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete(
        'materias',
        where: 'concursoId = ?',
        whereArgs: [concursoId],
      );

      for (final materia in materias) {
        final materiaId = materia['id']?.toString();
        if (materiaId == null || materiaId.isEmpty) continue;
        await txn.insert('materias', {
          'id': materiaId,
          'concursoId': concursoId,
          'nome': (materia['nome'] ?? '').toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> excluirConcursoLocal(
    String concursoId,
    List<String> materiaIds,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('concursos', where: 'id = ?', whereArgs: [concursoId]);
      await txn.delete(
        'materias',
        where: 'concursoId = ?',
        whereArgs: [concursoId],
      );

      // [CORREÇÃO] Apaga também as sessões associadas ao edital excluído
      await txn.delete(
        'sessoes',
        where: 'concursoId = ?',
        whereArgs: [concursoId],
      );

      if (materiaIds.isNotEmpty) {
        final placeholders = List.filled(materiaIds.length, '?').join(',');
        await txn.delete(
          'materias',
          where: 'id IN ($placeholders)',
          whereArgs: materiaIds,
        );
      }
    });
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}
