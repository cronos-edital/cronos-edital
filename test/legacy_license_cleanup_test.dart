import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/servicos/legacy_license_cleanup.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'ct_licenca_codigo': 'codigo-antigo',
      'ct_licenca_validada': true,
      'ct_licenca_ultimo_relogio': 123456,
      'ct_licenca_identificador_web': 'web-antigo',
      'ct_usuario_dado': 'preservado',
    });
  });

  test('cleanup remove somente estado legado de licença', () async {
    await DatabaseHelper.instance.salvarConfiguracao(
      'ct_licenca_codigo',
      'codigo-no-sqlite',
    );

    await LegacyLicenseCleanup.run();

    final preferences = await SharedPreferences.getInstance();
    for (final key in LegacyLicenseCleanup.legacyKeys) {
      expect(preferences.containsKey(key), isFalse, reason: key);
      expect(
        await DatabaseHelper.instance.lerConfiguracao(key),
        isNull,
        reason: key,
      );
    }

    expect(preferences.getString('ct_usuario_dado'), 'preservado');
  });
}
