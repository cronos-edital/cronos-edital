import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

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

    // Incrementamos a versão caso precise alterar a estrutura no futuro
    // v2: adiciona concursoNome/materiaNome na tabela sessoes (usados como
    // fallback de casamento por nome quando o id de matéria diverge).
    return await openDatabase(path, version: 2, onCreate: _createDB, onUpgrade: _upgradeDB);
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE sessoes ADD COLUMN concursoNome TEXT');
      await db.execute('ALTER TABLE sessoes ADD COLUMN materiaNome TEXT');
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
    // Nota: 'sincronizado' = 0 (Não enviado ao PC), 1 (Já enviado ao PC)
  }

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