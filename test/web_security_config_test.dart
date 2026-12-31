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

  test('CSP deixa o CanvasKit buscar fontes de reserva (símbolos e emoji)', () {
    // Sem isso, "→", "✓" e emoji viram quadradinhos no app web.
    for (final arquivo in ['$root/web/index.html', '$root/web/_headers']) {
      final texto = File(arquivo).readAsStringSync();
      final fonte = RegExp(r'font-src[^;"]*').firstMatch(texto)!.group(0)!;
      final conexao = RegExp(r'connect-src[^;"]*').firstMatch(texto)!.group(0)!;
      expect(fonte, contains('https://fonts.gstatic.com'), reason: arquivo);
      expect(conexao, contains('https://fonts.gstatic.com'), reason: arquivo);
    }
  });

  test('Roboto vem embutida para o texto aparecer no app web', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('family: Roboto'));
    for (final f in ['Regular', 'Medium', 'Bold', 'Italic']) {
      expect(File('assets/fonts/Roboto-$f.ttf').existsSync(), isTrue);
    }
    expect(File('assets/fonts/ROBOTO-LICENSE.txt').existsSync(), isTrue);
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
}
