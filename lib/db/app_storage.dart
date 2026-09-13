import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'database_helper.dart';
import '../log_utils.dart';
import '../servicos/data_recovery_service.dart';
import '../utils/collection_deduplicator.dart';

/// Compatibilidade para preferências simples e armazenamento transacional do domínio.
class AppStorage {
  AppStorage._(this._prefs);

  static AppStorage? _instance;
  static Future<AppStorage>? _initialization;
  final SharedPreferences _prefs;
  final _cache = <String, String>{};
  Future<void> _writeQueue = Future<void>.value();

  static Future<AppStorage> getInstance() async {
    if (_instance != null) return _instance!;
    if (_initialization != null) return _initialization!;
    _initialization = _initialize();
    try {
      return await _initialization!;
    } finally {
      _initialization = null;
    }
  }

  static Future<AppStorage> _initialize() async {
    final prefs = await SharedPreferences.getInstance();

    // Antes da migração para SQLite, quarentena qualquer valor legado que não
    // seja uma lista JSON válida. O conteúdo bruto é preservado em backup e a
    // chave ativa é removida somente depois de o backup ter sido confirmado.
    // Assim a migração não trava nem converte corrupção em perda silenciosa.
    await _quarantineCorruptedLegacyJson(prefs);

    final storage = AppStorage._(prefs);
    await DatabaseHelper.instance.database;
    await DatabaseHelper.instance.migrarPreferenciasDeDominio(prefs);
    for (final key in _colecoes) {
      final records = await DatabaseHelper.instance.lerColecaoDominios(key);
      storage._cache[key] = jsonEncode(records);
    }
    storage._cache['ct_concursos'] = jsonEncode(
      await DatabaseHelper.instance.getConcursos(),
    );
    storage._cache['ct_materias'] = jsonEncode(await _lerMaterias());
    storage._cache['ct_sessoes'] = jsonEncode(
      await DatabaseHelper.instance.getSessoes(),
    );
    for (final key in _sqliteStrings) {
      var value = await DatabaseHelper.instance.lerConfiguracao(key);
      if (value == null) {
        value = prefs.getString(key);
        if (value != null && value.isNotEmpty) {
          await DatabaseHelper.instance.salvarConfiguracao(key, value);
          await prefs.remove(key);
        }
      }
      if (value != null) storage._cache[key] = value;
    }
    _instance = storage;
    return storage;
  }

  String? getString(String key) =>
      _colecoes.contains(key) ||
          _sqliteStrings.contains(key) ||
          _tabelasPrincipais.contains(key)
      ? _cache[key]
      : _prefs.getString(key);
  bool? getBool(String key) => _prefs.getBool(key);
  int? getInt(String key) => _prefs.getInt(key);

  Future<bool> setString(String key, String value) async {
    if (_tabelasPrincipais.contains(key)) {
      final decoded = await _decodeListWithBackup(
        key,
        value,
        reason: 'json_invalido_em_escrita',
      );
      final registros = decoded
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .toList();
      final operation = _writeQueue.then((_) async {
        if (key == 'ct_concursos') {
          await DatabaseHelper.instance.substituirConcursosLocais(registros);
        } else if (key == 'ct_materias') {
          await DatabaseHelper.instance.substituirMateriasLocais(registros);
        } else {
          await DatabaseHelper.instance.substituirSessoesLocais(registros);
        }
        _cache[key] = jsonEncode(decoded);
      });
      _writeQueue = operation.catchError((_) {});
      await operation;
      return true;
    }
    if (_sqliteStrings.contains(key)) {
      await DatabaseHelper.instance.salvarConfiguracao(key, value);
      _cache[key] = value;
      return true;
    }
    if (!_colecoes.contains(key)) return _prefs.setString(key, value);

    final decoded = await _decodeListWithBackup(
      key,
      value,
      reason: 'json_invalido_em_escrita',
    );

    // IDs estáveis têm precedência. Nome normalizado só é fallback explícito
    // para registros sem ID em tópicos/subtópicos. Entidades com IDs distintos
    // nunca são colapsadas apenas porque possuem o mesmo nome.
    final deduplication = CollectionDeduplicator.deduplicate(key, decoded);
    if (deduplication.changed) {
      await DataRecoveryService.preserve(
        prefs: _prefs,
        sourceKey: key,
        rawValue: value,
        reason: 'antes_deduplicacao',
        affectedRecordIds: deduplication.removed.map(
          CollectionDeduplicator.describeRecord,
        ),
      );
    }

    final listaDeduplicada = deduplication.records;

    final operation = _writeQueue.then((_) async {
      await DatabaseHelper.instance.substituirColecaoDominios(
        key,
        listaDeduplicada,
      );
      _cache[key] = jsonEncode(listaDeduplicada);
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
    return true;
  }

  Future<bool> setBool(String key, bool value) => _prefs.setBool(key, value);
  Future<bool> setInt(String key, int value) => _prefs.setInt(key, value);

  /// Lê uma coleção sem esconder corrupção. Se o JSON estiver inválido, cria
  /// um backup recuperável e lança a exceção para que a operação chamadora
  /// aborte antes de persistir qualquer lista vazia derivada do erro.
  Future<List<dynamic>> lerListaJsonProtegida(
    String key, {
    required String origem,
  }) async {
    final raw = getString(key);
    if (raw == null || raw.isEmpty) return [];
    return _decodeListWithBackup(
      key,
      raw,
      reason: 'json_corrompido_em_leitura:$origem',
    );
  }

  /// Snapshot explícito antes de limpeza/exclusão. Retorna `null` quando não
  /// existe conteúdo ativo para preservar.
  Future<DataRecoveryBackup?> criarBackupColecao(
    String key, {
    required String reason,
    Iterable<String> affectedRecordIds = const [],
  }) async {
    final raw = getString(key);
    if (raw == null) return null;
    return DataRecoveryService.preserve(
      prefs: _prefs,
      sourceKey: key,
      rawValue: raw,
      reason: reason,
      affectedRecordIds: affectedRecordIds,
    );
  }

  List<DataRecoveryBackup> listarBackupsRecuperacao() {
    return DataRecoveryService.list(_prefs);
  }

  Future<String> exportarBackupRecuperacao(String backupId) {
    return DataRecoveryService.exportToFile(_prefs, backupId);
  }

  /// Restaura diretamente apenas snapshots que ainda são listas JSON válidas.
  /// Um backup de JSON realmente corrompido deve primeiro ser exportado e
  /// reparado manualmente; reintroduzir corrupção automaticamente seria repetir
  /// o problema que esta proteção tenta evitar.
  Future<void> restaurarBackupRecuperacao(String backupId) async {
    final backup = DataRecoveryService.getBackup(_prefs, backupId);
    final raw = DataRecoveryService.readPayload(_prefs, backupId);
    if (backup == null || raw == null) {
      throw StateError('Backup $backupId não encontrado.');
    }

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw FormatException(
        'O backup de ${backup.sourceKey} não contém uma lista JSON válida. '
        'Exporte e repare o arquivo antes de restaurar.',
      );
    }

    await setString(backup.sourceKey, raw);
  }

  Future<void> atualizarTabelasPrincipaisNoCache() async {
    _cache['ct_concursos'] = jsonEncode(
      await DatabaseHelper.instance.getConcursos(),
    );
    _cache['ct_materias'] = jsonEncode(await _lerMaterias());
    _cache['ct_sessoes'] = jsonEncode(
      await DatabaseHelper.instance.getSessoes(),
    );
  }

  Future<void> registrarSessaoLocal(Map<String, dynamic> sessao) async {
    await DatabaseHelper.instance.inserirSessao(sessao);
    await atualizarTabelasPrincipaisNoCache();
  }

  // Exclui um edital somente depois de validar todas as coleções e criar
  // snapshots recuperáveis das fontes que serão alteradas.
  Future<void> apagarConcursoCompleto(String concursoId) async {
    final materias = await DatabaseHelper.instance.getMateriasPorConcurso(
      concursoId,
    );
    final materiaIds = materias.map((m) => m['id'].toString()).toSet();

    // Primeiro lê e valida TODAS as coleções. Se uma delas estiver corrompida,
    // _decodeListWithBackup preserva o valor bruto e lança antes de qualquer
    // exclusão no SQLite ou gravação de listas filtradas.
    final registrosPorColecao = <String, List<dynamic>>{};
    for (final collection in _colecoes) {
      final jsonStr = _cache[collection];
      if (jsonStr == null || jsonStr.isEmpty) {
        registrosPorColecao[collection] = const [];
        continue;
      }
      registrosPorColecao[collection] = await _decodeListWithBackup(
        collection,
        jsonStr,
        reason: 'json_corrompido_antes_exclusao_concurso',
      );
    }

    final topicoIds = (registrosPorColecao['ct_topicos'] ?? const [])
        .whereType<Map>()
        .where(
          (item) => materiaIds.contains((item['materiaId'] ?? '').toString()),
        )
        .map((item) => item['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();

    final filtradosPorColecao = <String, List<dynamic>>{};
    final colecoesAlteradas = <String>{};

    for (final collection in _colecoes) {
      final records = registrosPorColecao[collection] ?? const [];
      final filtrados = records.where((item) {
        if (item is! Map) return true;

        if (item['concursoId']?.toString() == concursoId) return false;

        final materiaId = item['materiaId']?.toString();
        if (materiaId != null && materiaIds.contains(materiaId)) return false;

        final topicoId = item['topicoId']?.toString();
        if (topicoId != null && topicoIds.contains(topicoId)) return false;

        return true;
      }).toList();

      filtradosPorColecao[collection] = filtrados;
      if (filtrados.length != records.length) {
        colecoesAlteradas.add(collection);
      }
    }

    final affectedIds = <String>{concursoId, ...materiaIds, ...topicoIds};

    // As tabelas principais também são preservadas antes da remoção SQLite.
    for (final key in const ['ct_concursos', 'ct_materias', 'ct_sessoes']) {
      await criarBackupColecao(
        key,
        reason: 'antes_exclusao_concurso',
        affectedRecordIds: affectedIds,
      );
    }
    for (final collection in colecoesAlteradas) {
      await criarBackupColecao(
        collection,
        reason: 'antes_exclusao_concurso',
        affectedRecordIds: affectedIds,
      );
    }

    // Somente após validação + backups a operação destrutiva começa.
    await DatabaseHelper.instance.excluirConcursoLocal(
      concursoId,
      materiaIds.toList(),
    );

    for (final collection in colecoesAlteradas) {
      final filtrados = filtradosPorColecao[collection] ?? const [];
      await DatabaseHelper.instance.substituirColecaoDominios(
        collection,
        filtrados,
      );
      _cache[collection] = jsonEncode(filtrados);
    }

    await atualizarTabelasPrincipaisNoCache();
  }

  Future<bool> remove(String key) async {
    if (_tabelasPrincipais.contains(key)) {
      final operation = _writeQueue.then((_) async {
        if (key == 'ct_concursos') {
          await DatabaseHelper.instance.substituirConcursosLocais(const []);
        } else if (key == 'ct_materias') {
          await DatabaseHelper.instance.substituirMateriasLocais(const []);
        } else {
          await DatabaseHelper.instance.substituirSessoesLocais(const []);
        }
        _cache.remove(key);
      });
      _writeQueue = operation.catchError((_) {});
      await operation;
      return true;
    }
    if (_sqliteStrings.contains(key)) {
      await DatabaseHelper.instance.removerConfiguracao(key);
      _cache.remove(key);
      return true;
    }
    if (!_colecoes.contains(key)) return _prefs.remove(key);
    final operation = _writeQueue.then((_) async {
      await DatabaseHelper.instance.substituirColecaoDominios(key, const []);
      _cache.remove(key);
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
    return true;
  }

  Future<List<dynamic>> _decodeListWithBackup(
    String key,
    String raw, {
    required String reason,
  }) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw FormatException('$key deve conter uma lista JSON');
      }
      return decoded;
    } catch (error, stackTrace) {
      await DataRecoveryService.preserve(
        prefs: _prefs,
        sourceKey: key,
        rawValue: raw,
        reason: reason,
        error: error,
      );
      logErroTratado(
        'AppStorage._decodeListWithBackup[$key]',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  static Future<void> _quarantineCorruptedLegacyJson(
    SharedPreferences prefs,
  ) async {
    final keys = <String>{..._colecoes, ..._tabelasPrincipais};

    for (final key in keys) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;

      try {
        final decoded = jsonDecode(raw);
        if (decoded is! List) {
          throw FormatException('$key deve conter uma lista JSON');
        }
      } catch (error, stackTrace) {
        await DataRecoveryService.preserve(
          prefs: prefs,
          sourceKey: key,
          rawValue: raw,
          reason: 'json_corrompido_antes_migracao',
          error: error,
        );
        logErroTratado(
          'AppStorage._quarantineCorruptedLegacyJson[$key]',
          error,
          stackTrace,
        );

        // A chave ativa só é retirada DEPOIS que preserve() confirma payload
        // e metadados. O valor original continua disponível no backup.
        await prefs.remove(key);
      }
    }
  }

  static const _colecoes = <String>{
    'ct_topicos',
    'ct_subtopicos',
    'ct_questoes',
    'ct_excluidos_concursos',
    'ct_simulados',
    'ct_recursos',
    'ct_flashcard_decks',
    'ct_flashcards',
    'ct_flashcard_log',
    'ct_revisoes',
  };

  static const _sqliteStrings = <String>{'ct_licenca_codigo'};
  static const _tabelasPrincipais = <String>{
    'ct_concursos',
    'ct_materias',
    'ct_sessoes',
  };

  static Future<List<Map<String, dynamic>>> _lerMaterias() async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.query('materias');
    return result.map((e) => Map<String, dynamic>.from(e)).toList();
  }
}
