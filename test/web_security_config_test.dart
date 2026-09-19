import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final root = Directory.current.path;

  test('a configuração Web publica headers e CSP mínimos', () {
    final headers = File('$root/web/_headers').readAsStringSync();
    final index = File('$root/web/index.html').readAsStringSync();

    for (final value in [
      'Content-Security-Policy:',
      'Strict-Transport-Security:',
      'X-Content-Type-Options: nosniff',
      'X-Frame-Options: DENY',
      'Referrer-Policy:',
      'Permissions-Policy:',
    ]) {
      expect(headers, contains(value));
    }

    expect(index, contains('http-equiv="Content-Security-Policy"'));
    expect(index, contains("object-src 'none'"));
    expect(index, contains("frame-ancestors 'none'"));
  });

  test('os binários SQLite Web versionados estão presentes', () {
    expect(File('$root/web/sqlite3.wasm').existsSync(), isTrue);
    expect(File('$root/web/sqflite_sw.js').existsSync(), isTrue);
  });

  test('o banco seleciona o factory SQLite Web somente no navegador', () {
    final source = File('$root/lib/db/database_helper.dart').readAsStringSync();
    expect(source, contains('if (kIsWeb)'));
    expect(source, contains('databaseFactoryFfiWeb'));
  });

  test('o licenciamento Web não usa fingerprint vazio compartilhado', () {
    final source = File(
      '$root/lib/servicos/licenca_service.dart',
    ).readAsStringSync();
    expect(source, contains('if (kIsWeb)'));
    expect(source, contains('ct_licenca_identificador_web'));
    expect(source, contains('Random.secure()'));
  });
}
