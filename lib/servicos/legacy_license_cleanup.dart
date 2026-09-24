import 'package:shared_preferences/shared_preferences.dart';

import '../db/database_helper.dart';

/// Remove somente o estado legado do antigo licenciamento por chave.
///
/// A migração é idempotente e não toca nas coleções de domínio do usuário.
class LegacyLicenseCleanup {
  LegacyLicenseCleanup._();

  static const legacyKeys = <String>{
    'ct_licenca_codigo',
    'ct_licenca_validada',
    'ct_licenca_ultimo_relogio',
    'ct_licenca_identificador_web',
  };

  static Future<void> run() async {
    final preferences = await SharedPreferences.getInstance();
    await DatabaseHelper.instance.database;

    for (final key in legacyKeys) {
      await preferences.remove(key);
      await DatabaseHelper.instance.removerConfiguracao(key);
    }
  }
}
