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

    return await openDatabase(path, version: 4, onCreate: _createDB, onUpgrade: _upgradeDB);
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
  }

  Future _createDB(Database db, int version) async {
    // Tabela de Concursos (vem do PC via sync)
    await db.execute('''
      CREATE TABLE concursos (
        id TEXT PRIMARY KEY,
        nome TEXT,
        banca TEXT
      )
    ''');

    // Tabela de Matérias (vem do PC via sync)
    await db.execute('''
      CREATE TABLE materias (
        id TEXT PRIMARY KEY,
        concursoId TEXT,
        nome TEXT
      )
    ''');

    // Tabela de Sessões (Leitura e ESCRITA no App - OFFLINE FIRST)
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
        sincronizado INTEGER DEFAULT 0
      )
    ''');
    await _createDomainRecordsTable(db);
    await _createSettingsTable(db);
    // Nota: 'sincronizado' = 0 (Não enviado ao PC), 1 (Já enviado ao PC)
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

  Future<String?> lerConfiguracao(String key) async {
    final db = await instance.database;
    final rows = await db.query('app_settings', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> salvarConfiguracao(String key, String value) async {
    final db = await instance.database;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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
      await txn.delete('domain_records', where: 'collection = ?', whereArgs: [collection]);
      final batch = txn.batch();
      for (var index = 0; index < records.length; index++) {
        final record = records[index];
        final map = record is Map ? Map<String, dynamic>.from(record) : null;
        final id = map?['id']?.toString();
        final recordId = id == null || id.isEmpty ? 'position_$index' : id;
        batch.insert('domain_records', {
          'collection': collection,
          'recordId': recordId,
          'position': index,
          'payload': jsonEncode(record),
        });
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> migrarPreferenciasDeDominio(SharedPreferences prefs) async {
    for (final key in _colecoesMigraveis) {
      final json = prefs.getString(key);
      if (json == null || json.isEmpty) continue;
      final registros = jsonDecode(json);
      if (registros is! List) continue;
      if (key == 'ct_concursos') {
        await sincronizarConcursos(registros.whereType<Map>().map(Map<String, dynamic>.from).toList());
        await prefs.remove(key);
        continue;
      }
      if (key == 'ct_materias') {
        await sincronizarMaterias(registros.whereType<Map>().map(Map<String, dynamic>.from).toList());
        await prefs.remove(key);
        continue;
      }
      if (key == 'ct_sessoes') {
        await substituirSessoes(registros.whereType<Map>().map(Map<String, dynamic>.from).toList());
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
    'ct_concursos', 'ct_materias', 'ct_topicos', 'ct_subtopicos', 'ct_sessoes',
    'ct_questoes', 'ct_excluidos_concursos', 'ct_simulados', 'ct_recursos',
    'ct_flashcard_decks', 'ct_flashcards', 'ct_flashcard_log', 'ct_revisoes',
  };

  // ----------------------------------------------------
  // MÉTODOS PARA O CRONÔMETRO (SESSÕES)
  // ----------------------------------------------------

  // Grava o tempo que você estudou no parque (offline)
  Future<void> inserirSessao(Map<String, dynamic> sessao) async {
    final db = await instance.database;
    // Força o status para não sincronizado (0) ao inserir localmente
    final registro = Map<String, dynamic>.from(sessao);
    registro['sincronizado'] = 0;
    await db.insert('sessoes', registro, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // Busca todas as sessões que o celular gravou mas ainda não enviou pro Python
  Future<List<Map<String, dynamic>>> getSessoesNaoSincronizadas() async {
    final db = await instance.database;
    return await db.query('sessoes', where: 'sincronizado = ?', whereArgs: [0]);
  }

  Future<List<Map<String, dynamic>>> getSessoes() async {
    final db = await instance.database;
    return db.query('sessoes', orderBy: 'data DESC, horaInicio DESC');
  }

  Future<void> substituirSessoes(List<Map<String, dynamic>> sessoes) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('sessoes');
      final batch = txn.batch();
      for (final sessao in sessoes) {
        final id = sessao['id']?.toString();
        if (id == null || id.isEmpty) continue;
        batch.insert('sessoes', {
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
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  // Chamado após a API do Python responder "Recebi os dados!"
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

  // ----------------------------------------------------
  // MÉTODOS PARA OS EDITAIS (PULL DO PC)
  // ----------------------------------------------------

  // Substitui o cache local de concursos pelo estado atual do PC.
  // Usamos delete + insert em transação para que concursos removidos
  // no desktop também somem do celular (evita "fantasmas" na lista).
  Future<void> sincronizarConcursos(List<Map<String, dynamic>> concursos) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('concursos');
      final batch = txn.batch();
      for (var c in concursos) {
        final id = c['id']?.toString();
        if (id == null || id.isEmpty) continue;
        batch.insert(
          'concursos',
          {
            'id': id,
            'nome': (c['nome'] ?? '').toString(),
            'banca': (c['banca'] ?? '').toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> sincronizarMaterias(List<Map<String, dynamic>> materias) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('materias');
      final batch = txn.batch();
      for (var m in materias) {
        final id = m['id']?.toString();
        if (id == null || id.isEmpty) continue;
        // O desktop pode gravar a chave do concurso-pai como concursoId,
        // concurso_id ou id_concurso dependendo da versão do payload.
        final concursoId = (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '').toString();
        batch.insert(
          'materias',
          {
            'id': id,
            'concursoId': concursoId,
            'nome': (m['nome'] ?? '').toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  // Para carregar a lista nos Dropdowns da interface do App
  Future<List<Map<String, dynamic>>> getConcursos() async {
    final db = await instance.database;
    return await db.query('concursos');
  }

  Future<List<Map<String, dynamic>>> getMateriasPorConcurso(String concursoId) async {
    final db = await instance.database;
    return await db.query('materias', where: 'concursoId = ?', whereArgs: [concursoId]);
  }

  // Insere/atualiza um concurso cadastrado localmente no app (fluxo offline
  // de "Cadastrar Novo Concurso"), sem esperar por um sync do PC.
  Future<void> inserirConcursoLocal(Map<String, dynamic> concurso) async {
    final db = await instance.database;
    await db.insert('concursos', concurso, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> inserirMateriaLocal(Map<String, dynamic> materia) async {
    final db = await instance.database;
    await db.insert('materias', materia, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // Remove um concurso e as matérias listadas (já filtradas pelo chamador)
  // do SQLite local — usado tanto pela exclusão manual quanto pela
  // aplicação de tombstones vindos de um sync.
  Future<void> excluirConcursoLocal(String concursoId, List<String> materiaIds) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('concursos', where: 'id = ?', whereArgs: [concursoId]);
      await txn.delete('materias', where: 'concursoId = ?', whereArgs: [concursoId]);
      if (materiaIds.isNotEmpty) {
        final placeholders = List.filled(materiaIds.length, '?').join(',');
        await txn.delete('materias', where: 'id IN ($placeholders)', whereArgs: materiaIds);
      }
    });
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}