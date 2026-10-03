import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('painel referencia AdminLTE e Bootstrap locais sem CDN', () {
    final index = File('web/index.html').readAsStringSync();

    expect(index, contains('/vendor/bootstrap/bootstrap.min.css'));
    expect(index, contains('/vendor/adminlte/adminlte.min.css'));
    expect(index, contains('/vendor/bootstrap/bootstrap.bundle.min.js'));
    expect(index, contains('/vendor/adminlte/adminlte.min.js'));
    expect(index, isNot(contains('http://')));
    expect(index, isNot(contains('https://')));
    expect(File('web/vendor/bootstrap/bootstrap.min.css').existsSync(), isTrue);
    expect(
      File('web/vendor/bootstrap/bootstrap.bundle.min.js').existsSync(),
      isTrue,
    );
    expect(File('web/vendor/adminlte/adminlte.min.css').existsSync(), isTrue);
    expect(File('web/vendor/adminlte/adminlte.min.js').existsSync(), isTrue);
  });

  test('a CSP permite imagens inline usadas pelo AdminLTE', () {
    final servidor = File(
      'bin/ferramenta_gerar_licenca.dart',
    ).readAsStringSync();

    expect(servidor, contains("img-src 'self' data:"));
  });

  test('arquivos locais do painel não são encaminhados ao catálogo', () {
    final servidor = File(
      'bin/ferramenta_gerar_licenca.dart',
    ).readAsStringSync();

    expect(servidor, contains("/vendor/"));
    expect(
      servidor,
      contains("caminho.startsWith('/vendor/')"),
      reason: 'o proxy de editais não deve capturar assets locais',
    );
  });
}
