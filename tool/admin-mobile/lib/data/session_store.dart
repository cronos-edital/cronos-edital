import 'package:shared_preferences/shared_preferences.dart';

class SessionStore {
  SessionStore(this._preferences);

  static const _key = 'sessao';

  final SharedPreferences _preferences;

  Future<String?> read() async => _preferences.getString(_key);

  Future<void> write(String value) async {
    if (value.isEmpty) {
      throw ArgumentError.value(value, 'value', 'A sessão não pode ser vazia.');
    }
    await _preferences.setString(_key, value);
  }

  Future<void> clear() async {
    await _preferences.remove(_key);
  }
}
