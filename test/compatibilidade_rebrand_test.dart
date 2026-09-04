import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('o app considera as identidades antigas e novas como a mesma instalação', () {
    expect(LicencaService.tiposDePacoteCompativeis('com.editaispro.app'), isTrue);
    expect(LicencaService.tiposDePacoteCompativeis('com.example.tracker_editais'), isTrue);
    expect(LicencaService.tiposDePacoteCompativeis('com.trackconcursos.app'), isTrue);
    expect(LicencaService.tiposDePacoteCompativeis('com.outra.app'), isFalse);
  });

  test('o rebrand do app preserva o mesmo fingerprint de dispositivo', () {
    final aliases = LicencaService.pacotesCompativeisParaDispositivo('com.trackconcursos.app');
    expect(aliases, contains('com.trackconcursos.app'));
    expect(aliases, contains('com.editaispro.app'));
    expect(aliases, contains('com.example.tracker_editais'));
    expect(aliases, isNotEmpty);
  });

  test('o banco preserva o nome legado quando existe para não perder concursos instalados', () async {
    final nomeBanco = await DatabaseHelper.resolverNomeBancoParaCompatibilidade();
    expect(nomeBanco, isNotEmpty);
    expect(nomeBanco == 'track_concursos.db' || nomeBanco == 'editais_pro.db', isTrue);
  });

  test('coleções de domínio são persistidas no SQLite em uma operação atômica', () async {
    await DatabaseHelper.instance.substituirColecaoDominios('ct_teste_migracao', [
      {'id': '1', 'nome': 'Primeiro'},
      {'id': '2', 'nome': 'Segundo'},
    ]);

    final registros = await DatabaseHelper.instance.lerColecaoDominios('ct_teste_migracao');

    expect(registros, [
      {'id': '1', 'nome': 'Primeiro'},
      {'id': '2', 'nome': 'Segundo'},
    ]);
  });

  test('o código da licença permanece persistido no SQLite', () async {
    await DatabaseHelper.instance.salvarConfiguracao('ct_teste_licenca', 'codigo-persistido');

    expect(
      await DatabaseHelper.instance.lerConfiguracao('ct_teste_licenca'),
      'codigo-persistido',
    );

    await DatabaseHelper.instance.removerConfiguracao('ct_teste_licenca');
  });
}
