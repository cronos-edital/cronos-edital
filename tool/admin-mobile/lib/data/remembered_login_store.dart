import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class RememberedLogin {
  const RememberedLogin({required this.email, required this.password});

  final String email;
  final String password;
}

/// Guarda credenciais apenas com consentimento, no armazenamento seguro.
class RememberedLoginStore {
  const RememberedLoginStore(this._storage);

  static const _emailKey = 'admin_login_email';
  static const _passwordKey = 'admin_login_password';
  final FlutterSecureStorage _storage;

  Future<RememberedLogin?> read() async {
    final email = await _storage.read(key: _emailKey);
    final password = await _storage.read(key: _passwordKey);
    if (email == null ||
        email.isEmpty ||
        password == null ||
        password.isEmpty) {
      return null;
    }
    return RememberedLogin(email: email, password: password);
  }

  Future<void> save({required String email, required String password}) async {
    await _storage.write(key: _emailKey, value: email);
    await _storage.write(key: _passwordKey, value: password);
  }

  Future<void> clear() async {
    await _storage.delete(key: _emailKey);
    await _storage.delete(key: _passwordKey);
  }
}
