import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:sqflite/sqflite.dart';
import '../sync/core/sync_schema.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fabrica_sqflite_desktop.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  static bool _factoryConfigured = false;

  DatabaseHelper._init();

  static Future<void> _configureFactory() async {
    if (_factoryConfigured) return;
    if (kIsWeb) {
      // No navegador, o sqflite usa SQLite WASM persistido no IndexedDB.
      // O banco continua sendo a fonte principal, como no Android.
      databaseFactory = databaseFactoryFfiWeb;
    } else if (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows) {
      // No Linux e no Windows o sqflite padrão não tem driver; usa o SQLite FFI.
      databaseFactory = fabricaSqfliteDesktop();
      await _usarPastaDoUsuario();
    }
    _factoryConfigured = true;
  }

  /// O padrão do sqflite FFI é `.dart_tool/`, relativo à pasta de onde o app
  /// foi aberto. No computador o banco fica na pasta de dados do usuário.
  static Future<void> _usarPastaDoUsuario() async {
    try {
      final suporte = await getApplicationSupportDirectory();
      await databaseFactory.setDatabasesPath(join(suporte.path, 'databases'));
    } on MissingPluginException {
      // Testes unitários não têm path_provider e definem a própria pasta.
    }
  }

  static Future<String> resolverNomeBancoParaCompatibilidade() async {
    final dbPath = await getDatabasesPath();
    // Nomes de versões anteriores: não remover, ou quem já instalou o app
    // abre um banco vazio e deixa de ver os próprios dados.
    final nomes = ['cronos_edital.db', 'track_concursos.db', 'editais_pro.db'];

    for (final nome in nomes) {
      final arquivo = join(dbPath, nome);
      final exists = await databaseExists(arquivo);
      if (exists) return nome;
    }

    return 'cronos_edital.db';
  }

  Future<Database> get database async {
    await _configureFactory();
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
      version: 12,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<void> upgradeDatabaseForTesting(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) {
    return _upgradeDB(db, oldVersion, newVersion);
  }

  Future<void> _upgradeDB(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    // Cada passo precisa tolerar um banco que já o recebeu: voltar a um APK
    // antigo regrava só o número da versão, sem desfazer o esquema.
    if (oldVersion < 2) {
      await _adicionarColunas(db, 'sessoes', ['concursoNome', 'materiaNome']);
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
      await _adicionarColunas(db, 'concursos', ['logoBase64', 'logoEmoji']);
    }
    if (oldVersion < 7) {
      for (final tabela in ['concursos', 'materias', 'sessoes']) {
        await _adicionarColunas(db, tabela, ['updatedAt']);
      }
    }
    if (oldVersion < 8) {
      await _soltarReferenciasInvalidas(db);
      await _recriarTabelasComIntegridade(db);
    }
    if (oldVersion < 9 && newVersion >= 9) {
      await _adicionarColunas(db, 'concursos', ['payload']);
    }
    if (oldVersion < 10) {
      await _createQuestoesTable(db);
      await _createCadernosTable(db);
    }
    if (oldVersion < 11) {
      await SyncSchema.criar(db);
      await SyncSchema.marcarTudoPendente(db);
    }
    if (oldVersion < 12) {
      // Matérias equivalentes entre editais compartilham o mesmo vinculoId.
      await _adicionarColunas(db, 'materias', ['vinculoId']);
    }
  }

  Future<Set<String>> _colunas(DatabaseExecutor db, String tabela) async {
    final linhas = await db.rawQuery('PRAGMA table_info($tabela)');
    return linhas.map((linha) => linha['name']! as String).toSet();
  }

  Future<void> _adicionarColunas(
    DatabaseExecutor db,
    String tabela,
    List<String> colunas,
  ) async {
    final existentes = await _colunas(db, tabela);
    for (final coluna in colunas) {
      if (existentes.contains(coluna)) continue;
      await db.execute('ALTER TABLE $tabela ADD COLUMN $coluna TEXT');
    }
  }

  /// Prepara dados antigos para as chaves estrangeiras da v8 sem apagar o
  /// histórico de estudo: a sessão fica, só perde o vínculo inexistente.
  Future<void> _soltarReferenciasInvalidas(DatabaseExecutor db) async {
    await db.delete(
      'materias',
      where: '''
      concursoId IS NULL OR concursoId = '' OR concursoId NOT IN (SELECT id FROM concursos)
    ''',
    );
    await db.update('sessoes', {
      'materiaId': null,
    }, where: 'materiaId NOT IN (SELECT id FROM materias)');
    await db.update('sessoes', {
      'concursoId': null,
    }, where: 'concursoId NOT IN (SELECT id FROM concursos)');
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE concursos (
        id TEXT PRIMARY KEY,
        nome TEXT,
        banca TEXT,
        logoBase64 TEXT,
        logoEmoji TEXT,
        updatedAt TEXT,
        payload TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE materias (
        id TEXT PRIMARY KEY,
        concursoId TEXT NOT NULL,
        nome TEXT,
        updatedAt TEXT,
        vinculoId TEXT,
        FOREIGN KEY (concursoId) REFERENCES concursos(id) ON DELETE CASCADE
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
        updatedAt TEXT,
        FOREIGN KEY (concursoId) REFERENCES concursos(id) ON DELETE CASCADE,
        FOREIGN KEY (materiaId) REFERENCES materias(id) ON DELETE CASCADE
      )
    ''');
    await _createDomainRecordsTable(db);
    await _createSettingsTable(db);
    await _createSessionIndexes(db);
    await _createQuestoesTable(db);
    await _createCadernosTable(db);
    await SyncSchema.criar(db);
  }

  @visibleForTesting
  Future<void> criarEsquemaParaTesting(Database db) => _createDB(db, 11);

  /// Banco de questões de concursos cadastradas manualmente pelo usuário
  /// (issue #34) -- não há fonte licenciada/gerada automaticamente; o
  /// usuário importa/digita questões de onde já tem assinatura própria.
  Future<void> _createQuestoesTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS questoes (
        id TEXT PRIMARY KEY,
        banca TEXT NOT NULL DEFAULT '',
        ano TEXT NOT NULL DEFAULT '',
        concurso TEXT NOT NULL DEFAULT '',
        materia TEXT NOT NULL DEFAULT '',
        topico TEXT NOT NULL DEFAULT '',
        enunciado TEXT NOT NULL,
        alternativas TEXT NOT NULL,
        gabarito INTEGER NOT NULL,
        comentario TEXT NOT NULL DEFAULT '',
        createdAt TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_questoes_filtro '
      'ON questoes (banca, ano, concurso, materia, topico)',
    );
  }

  /// Caderno salvo: um filtro nomeado (banca/ano/concurso/materia/topico)
  /// que o usuário reabre depois sem reconfigurar os campos.
  Future<void> _createCadernosTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cadernos (
        id TEXT PRIMARY KEY,
        nome TEXT NOT NULL,
        filtroBanca TEXT NOT NULL DEFAULT '',
        filtroAno TEXT NOT NULL DEFAULT '',
        filtroConcurso TEXT NOT NULL DEFAULT '',
        filtroMateria TEXT NOT NULL DEFAULT '',
        filtroTopico TEXT NOT NULL DEFAULT '',
        createdAt TEXT
      )
    ''');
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

  Map<String, Object?> _concursoParaPersistencia(
    Map<String, dynamic> concurso,
  ) {
    final id = concurso['id']?.toString();
    if (id == null || id.isEmpty) {
      throw ArgumentError('Concurso sem identificador.');
    }

    return <String, Object?>{
      'id': id,
      'nome': (concurso['nome'] ?? concurso['titulo'] ?? '').toString(),
      'banca': (concurso['banca'] ?? '').toString(),
      'logoBase64': concurso['logoBase64']?.toString(),
      'logoEmoji': concurso['logoEmoji']?.toString(),
      'updatedAt': concurso['updatedAt']?.toString(),
      'payload': jsonEncode(concurso),
    };
  }

  Map<String, dynamic> _concursoDoBanco(Map<String, Object?> row) {
    final colunas = Map<String, dynamic>.from(row);
    final rawPayload = colunas.remove('payload');
    final resultado = <String, dynamic>{};

    if (rawPayload is String && rawPayload.isNotEmpty) {
      final decoded = jsonDecode(rawPayload);
      if (decoded is! Map) {
        throw FormatException('Payload de concurso deve conter um objeto JSON');
      }
      resultado.addAll(Map<String, dynamic>.from(decoded));
    }

    // As colunas canônicas vencem o payload porque são usadas para relações,
    // consultas e sincronização. O payload preserva os demais campos de domínio.
    resultado.addAll(colunas);
    return resultado;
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

  /// Lê uma janela ordenada da coleção sem desserializar os demais registros.
  /// O índice `(collection, position)` atende o filtro e a ordenação.
  Future<List<dynamic>> lerPaginaColecaoDominios(
    String collection, {
    required int limite,
    int deslocamento = 0,
  }) async {
    if (limite <= 0) {
      throw ArgumentError.value(limite, 'limite', 'deve ser maior que zero');
    }
    if (deslocamento < 0) {
      throw ArgumentError.value(
        deslocamento,
        'deslocamento',
        'não pode ser negativo',
      );
    }

    final db = await instance.database;
    final rows = await db.query(
      'domain_records',
      columns: ['payload'],
      where: 'collection = ?',
      whereArgs: [collection],
      orderBy: 'position ASC',
      limit: limite,
      offset: deslocamento,
    );
    return List<dynamic>.unmodifiable(
      rows.map((row) => jsonDecode(row['payload']! as String)),
    );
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
    'ct_pastas_biblioteca',
    'ct_flashcard_decks',
    'ct_flashcards',
    'ct_flashcard_log',
    'ct_revisoes',
    'ct_eventos',
    'ct_caderno_erros',
    'ct_metas',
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
      final ids = <String>{};
      for (final concurso in concursos) {
        final id = concurso['id']?.toString();
        if (id == null || id.isEmpty) continue;
        ids.add(id);
        await _gravarSemApagar(
          txn,
          'concursos',
          _concursoParaPersistencia(concurso),
        );
      }
      await _apagarAusentes(txn, 'concursos', ids);
    });
  }

  /// Grava a linha SEM o "INSERT OR REPLACE": o REPLACE apaga a linha antiga
  /// e, com chaves estrangeiras ligadas, o ON DELETE CASCADE levaria junto as
  /// matérias e as sessões de estudo ligadas a ela.
  static Future<void> _gravarSemApagar(
    DatabaseExecutor txn,
    String tabela,
    Map<String, Object?> valores,
  ) async {
    final id = valores['id'];
    final alteradas = await txn.update(
      tabela,
      valores,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (alteradas == 0) await txn.insert(tabela, valores);
  }

  /// Remove só o que saiu da lista. Apagar a tabela inteira e regravar
  /// disparava o CASCADE e os gatilhos de sincronização para tudo.
  static Future<void> _apagarAusentes(
    DatabaseExecutor txn,
    String tabela,
    Set<String> idsMantidos,
  ) async {
    final existentes = await txn.query(tabela, columns: ['id']);
    for (final linha in existentes) {
      final id = linha['id']?.toString();
      if (id == null || idsMantidos.contains(id)) continue;
      await txn.delete(tabela, where: 'id = ?', whereArgs: [id]);
    }
  }

  static String? _textoOuNulo(Object? valor) {
    final texto = valor?.toString().trim();
    return texto == null || texto.isEmpty ? null : texto;
  }

  Future<void> substituirMateriasLocais(
    List<Map<String, dynamic>> materias,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      final ids = <String>{};
      for (final materia in materias) {
        final id = materia['id']?.toString();
        if (id == null || id.isEmpty) continue;
        ids.add(id);
        await _gravarSemApagar(txn, 'materias', {
          'id': id,
          'concursoId':
              (materia['concursoId'] ??
                      materia['concurso_id'] ??
                      materia['id_concurso'] ??
                      '')
                  .toString(),
          'nome': (materia['nome'] ?? '').toString(),
          'updatedAt': materia['updatedAt']?.toString(),
          'vinculoId': _textoOuNulo(materia['vinculoId']),
        });
      }
      await _apagarAusentes(txn, 'materias', ids);
    });
  }

  Future<void> substituirSessoesLocais(
    List<Map<String, dynamic>> sessoes,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      final ids = <String>{};
      for (final sessao in sessoes) {
        final id = sessao['id']?.toString();
        if (id == null || id.isEmpty) continue;
        ids.add(id);
        await _gravarSemApagar(txn, 'sessoes', {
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
        });
      }
      await _apagarAusentes(txn, 'sessoes', ids);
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
        await _gravarSemApagar(txn, 'concursos', _concursoParaPersistencia(c));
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
        await _gravarSemApagar(txn, 'materias', {
          'id': id,
          'concursoId': concursoId,
          'nome': (m['nome'] ?? '').toString(),
          'updatedAt': m['updatedAt']?.toString(),
        });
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
    return result.map(_concursoDoBanco).toList();
  }

  /// Só os ids de concursos salvos localmente, sem trazer colunas pesadas
  /// da tabela inteira. Para telas que só precisam decidir o que já está
  /// instalado, como a de editais premium (issue #24).
  Future<Set<String>> getConcursosIds() async {
    final db = await instance.database;
    final result = await db.query('concursos', columns: ['id']);
    return result
        .map((linha) => linha['id']?.toString())
        .whereType<String>()
        .toSet();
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
    await _gravarSemApagar(
      db,
      'concursos',
      _concursoParaPersistencia(concurso),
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
      await txn.insert(
        'concursos',
        _concursoParaPersistencia(concurso),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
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

  /// Retorna a quantidade de referências inválidas por relação.
  /// Valores nulos em sessões são permitidos porque a sessão pode ser geral.
  Future<Map<String, int>> diagnosticarRegistrosOrfaos() async {
    final db = await instance.database;
    return _contarRegistrosOrfaos(db);
  }

  /// Remove somente filhos que apontam para pais inexistentes.
  /// A operação é transacional e retorna o total removido por relação.
  Future<Map<String, int>> repararRegistrosOrfaos() async {
    final db = await instance.database;
    return db.transaction((txn) async {
      final antes = await _contarRegistrosOrfaos(txn);
      await _repararRegistrosOrfaos(txn);
      return antes;
    });
  }

  Future<Map<String, int>> _contarRegistrosOrfaos(DatabaseExecutor db) async {
    final materias = await db.rawQuery('''
      SELECT COUNT(*) AS total FROM materias m
      LEFT JOIN concursos c ON c.id = m.concursoId
      WHERE m.concursoId IS NULL OR m.concursoId = '' OR c.id IS NULL
    ''');
    final sessoesConcurso = await db.rawQuery('''
      SELECT COUNT(*) AS total FROM sessoes s
      LEFT JOIN concursos c ON c.id = s.concursoId
      WHERE s.concursoId IS NOT NULL AND s.concursoId != '' AND c.id IS NULL
    ''');
    final sessoesMateria = await db.rawQuery('''
      SELECT COUNT(*) AS total FROM sessoes s
      LEFT JOIN materias m ON m.id = s.materiaId
      WHERE s.materiaId IS NOT NULL AND s.materiaId != '' AND m.id IS NULL
    ''');
    int total(List<Map<String, Object?>> rows) =>
        (rows.single['total'] as num?)?.toInt() ?? 0;
    return {
      'materias_sem_concurso': total(materias),
      'sessoes_sem_concurso': total(sessoesConcurso),
      'sessoes_sem_materia': total(sessoesMateria),
    };
  }

  Future<void> _repararRegistrosOrfaos(DatabaseExecutor db) async {
    await db.delete(
      'sessoes',
      where: '''
      (concursoId IS NOT NULL AND concursoId != '' AND concursoId NOT IN (SELECT id FROM concursos))
      OR (materiaId IS NOT NULL AND materiaId != '' AND materiaId NOT IN (SELECT id FROM materias))
    ''',
    );
    await db.delete(
      'materias',
      where: '''
      concursoId IS NULL OR concursoId = '' OR concursoId NOT IN (SELECT id FROM concursos)
    ''',
    );
  }

  Future<void> _recriarTabelasComIntegridade(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE concursos_integrity (
        id TEXT PRIMARY KEY, nome TEXT, banca TEXT, logoBase64 TEXT,
        logoEmoji TEXT, updatedAt TEXT, payload TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE materias_integrity (
        id TEXT PRIMARY KEY, concursoId TEXT NOT NULL, nome TEXT, updatedAt TEXT,
        FOREIGN KEY (concursoId) REFERENCES concursos_integrity(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE sessoes_integrity (
        id TEXT PRIMARY KEY, concursoId TEXT, concursoNome TEXT, materiaId TEXT,
        materiaNome TEXT, topicoId TEXT, data TEXT, horaInicio TEXT,
        duracaoSegundos INTEGER, origem TEXT, sincronizado INTEGER DEFAULT 0,
        updatedAt TEXT,
        FOREIGN KEY (concursoId) REFERENCES concursos_integrity(id) ON DELETE CASCADE,
        FOREIGN KEY (materiaId) REFERENCES materias_integrity(id) ON DELETE CASCADE
      )
    ''');
    for (final tabela in ['concursos', 'materias', 'sessoes']) {
      await _copiarPorNome(db, tabela, '${tabela}_integrity');
    }
    await db.execute('DROP TABLE sessoes');
    await db.execute('DROP TABLE materias');
    await db.execute('DROP TABLE concursos');
    await db.execute('ALTER TABLE concursos_integrity RENAME TO concursos');
    await db.execute('ALTER TABLE materias_integrity RENAME TO materias');
    await db.execute('ALTER TABLE sessoes_integrity RENAME TO sessoes');
    await _createSessionIndexes(db);
  }

  /// Copia pelo NOME das colunas. A ordem física varia conforme a versão em
  /// que o app foi instalado, então `SELECT *` embaralha os valores.
  Future<void> _copiarPorNome(
    DatabaseExecutor db,
    String origem,
    String destino,
  ) async {
    final disponiveis = await _colunas(db, origem);
    final colunas = (await _colunas(
      db,
      destino,
    )).where(disponiveis.contains).join(', ');
    await db.execute(
      'INSERT INTO $destino ($colunas) SELECT $colunas FROM $origem',
    );
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}
