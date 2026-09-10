import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'database_helper.dart';

/// Compatibilidade para preferências simples e armazenamento transacional do domínio.
class AppStorage {
  AppStorage._(this._prefs);

  static AppStorage? _instance;
  final SharedPreferences _prefs;
  final _cache = <String, String>{};
  Future<void> _writeQueue = Future<void>.value();

  static Future<AppStorage> getInstance() async {
    if (_instance != null) return _instance!;
    final prefs = await SharedPreferences.getInstance();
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
      _colecoes.contains(key) || _sqliteStrings.contains(key)
      ? _cache[key]
      : _prefs.getString(key);
  bool? getBool(String key) => _prefs.getBool(key);
  int? getInt(String key) => _prefs.getInt(key);

  Future<bool> setString(String key, String value) async {
    if (_tabelasPrincipais.contains(key)) {
      final decoded = jsonDecode(value);
      if (decoded is! List) {
        throw FormatException('$key deve conter uma lista JSON');
      }
      final registros = decoded
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .toList();
      if (key == 'ct_concursos') {
        await DatabaseHelper.instance.sincronizarConcursos(registros);
      } else if (key == 'ct_materias') {
        await DatabaseHelper.instance.sincronizarMaterias(registros);
      } else {
        await DatabaseHelper.instance.substituirSessoes(registros);
      }
      _cache[key] = jsonEncode(decoded);
      return true;
    }
    if (_sqliteStrings.contains(key)) {
      await DatabaseHelper.instance.salvarConfiguracao(key, value);
      _cache[key] = value;
      return true;
    }
    if (!_colecoes.contains(key)) return _prefs.setString(key, value);
    final decoded = jsonDecode(value);
    if (decoded is! List) {
      throw FormatException('$key deve conter uma lista JSON');
    }

    // [CORREÇÃO] Filtro Anti-Duplicação Agressivo (Bloqueia clones mesmo se o ID mudar no PC)
    final mapUnicos = <String, dynamic>{};
    final listaSemId = <dynamic>[];

    for (final item in decoded) {
      if (item is! Map) {
        listaSemId.add(item);
        continue;
      }

      final id = item['id']?.toString();
      final materiaId = item['materiaId']?.toString();
      final topicoId = item['topicoId']?.toString();
      final nome = (item['nome'] ?? item['titulo'] ?? '')
          .toString()
          .trim()
          .toLowerCase();

      String? signature;
      if (key == 'ct_topicos' &&
          materiaId != null &&
          materiaId.isNotEmpty &&
          nome.isNotEmpty) {
        signature = 'topico_${materiaId}_$nome';
      } else if (key == 'ct_subtopicos' &&
          topicoId != null &&
          topicoId.isNotEmpty &&
          nome.isNotEmpty) {
        signature = 'subtopico_${topicoId}_$nome';
      } else if (id != null && id.isNotEmpty) {
        signature = id;
      }

      if (signature != null) {
        mapUnicos[signature] =
            item; // O registro mais recente sobrepõe o antigo
      } else {
        listaSemId.add(item);
      }
    }

    final listaDeduplicada = [...listaSemId, ...mapUnicos.values];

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

  // [NOVO] Função definitiva para apagar um edital: Varre DB e limpa a memória do app em cascata
  Future<void> apagarConcursoCompleto(String concursoId) async {
    final materias = await DatabaseHelper.instance.getMateriasPorConcurso(
      concursoId,
    );
    final materiaIds = materias.map((m) => m['id'].toString()).toSet();

    await DatabaseHelper.instance.excluirConcursoLocal(
      concursoId,
      materiaIds.toList(),
    );

    final topicoIds = <String>{};

    for (final collection in _colecoes) {
      final jsonStr = _cache[collection];
      if (jsonStr == null || jsonStr.isEmpty) continue;

      final List<dynamic> records = jsonDecode(jsonStr);
      bool mudou = false;

      final filtrados = records.where((item) {
        if (item is! Map) return true;

        if (item['concursoId']?.toString() == concursoId) {
          mudou = true;
          return false;
        }

        final mId = item['materiaId']?.toString();
        if (mId != null && materiaIds.contains(mId)) {
          if (collection == 'ct_topicos' && item['id'] != null) {
            topicoIds.add(item['id'].toString());
          }
          mudou = true;
          return false;
        }

        final tId = item['topicoId']?.toString();
        if (tId != null && topicoIds.contains(tId)) {
          mudou = true;
          return false;
        }

        return true;
      }).toList();

      if (mudou) {
        await DatabaseHelper.instance.substituirColecaoDominios(
          collection,
          filtrados,
        );
        _cache[collection] = jsonEncode(filtrados);
      }
    }

    await atualizarTabelasPrincipaisNoCache();
  }

  Future<bool> remove(String key) async {
    if (_tabelasPrincipais.contains(key)) {
      if (key == 'ct_concursos') {
        await DatabaseHelper.instance.sincronizarConcursos(const []);
      } else if (key == 'ct_materias') {
        await DatabaseHelper.instance.sincronizarMaterias(const []);
      } else {
        await DatabaseHelper.instance.substituirSessoes(const []);
      }
      _cache.remove(key);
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
