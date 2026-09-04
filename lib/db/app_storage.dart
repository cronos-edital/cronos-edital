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

  String? getString(String key) => _colecoes.contains(key) || _sqliteStrings.contains(key)
      ? _cache[key]
      : _prefs.getString(key);
  bool? getBool(String key) => _prefs.getBool(key);
  int? getInt(String key) => _prefs.getInt(key);

  Future<bool> setString(String key, String value) async {
    if (_sqliteStrings.contains(key)) {
      await DatabaseHelper.instance.salvarConfiguracao(key, value);
      _cache[key] = value;
      return true;
    }
    if (!_colecoes.contains(key)) return _prefs.setString(key, value);
    final decoded = jsonDecode(value);
    if (decoded is! List) throw FormatException('$key deve conter uma lista JSON');
    final operation = _writeQueue.then((_) async {
      await DatabaseHelper.instance.substituirColecaoDominios(key, decoded);
      _cache[key] = jsonEncode(decoded);
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
    return true;
  }

  Future<bool> setBool(String key, bool value) => _prefs.setBool(key, value);
  Future<bool> setInt(String key, int value) => _prefs.setInt(key, value);

  Future<bool> remove(String key) async {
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
    'ct_concursos', 'ct_materias', 'ct_topicos', 'ct_subtopicos', 'ct_sessoes',
    'ct_questoes', 'ct_excluidos_concursos', 'ct_simulados', 'ct_recursos',
    'ct_flashcard_decks', 'ct_flashcards', 'ct_flashcard_log', 'ct_revisoes',
  };

  static const _sqliteStrings = <String>{'ct_licenca_codigo'};
}