import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda o cookie `sessao` do administrador no armazenamento seguro do
/// sistema (Keystore no Android, Keychain no iOS).
///
/// Essa sessão libera dispositivos, o que assina licenças, então não pode ficar
/// em texto puro no `SharedPreferences`. Versões anteriores gravavam lá; a
/// primeira leitura move o valor para o armazenamento seguro e apaga o antigo.
class SessionStore {
  SessionStore(this._secure, {SharedPreferences? legacyPreferences})
    : _legacy = legacyPreferences;

  static const _key = 'sessao';

  final FlutterSecureStorage _secure;
  final SharedPreferences? _legacy;

  Future<String?> read() async {
    final value = await _secure.read(key: _key);
    if (value != null && value.isNotEmpty) return value;

    final legacy = _legacy?.getString(_key);
    if (legacy == null) return null;
    await _legacy!.remove(_key);
    if (legacy.isEmpty) return null;
    await _secure.write(key: _key, value: legacy);
    return legacy;
  }

  Future<void> write(String value) async {
    if (value.isEmpty) {
      throw ArgumentError.value(value, 'value', 'A sessão não pode ser vazia.');
    }
    await _secure.write(key: _key, value: value);
  }

  Future<void> clear() async {
    await _secure.delete(key: _key);
    await _legacy?.remove(_key);
  }
}
