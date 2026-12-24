import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _criarApk = '''
import json, sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as apk:
    for nome, conteudo in json.loads(sys.argv[2]).items():
        apk.writestr(nome, conteudo)
''';

void main() {
  const script = 'tool/scan_apk_secrets.py';

  // Os valores são montados em tempo de execução para que o próprio
  // repositório não contenha nada parecido com um segredo real.
  final tokenGitlab = 'glpat-${'a1B2' * 6}';
  final chavePem = '-----BEGIN ${'PRIVATE'} KEY-----\nabc';

  Future<ProcessResult> examinar(Map<String, String> entradas) async {
    final dir = await Directory.systemTemp.createTemp('scan-apk-test-');
    addTearDown(() => dir.delete(recursive: true));
    final apk = '${dir.path}/app.apk';
    final criado = await Process.run('python3', <String>[
      '-c',
      _criarApk,
      apk,
      jsonEncode(entradas),
    ]);
    expect(criado.exitCode, 0, reason: criado.stderr.toString());
    return Process.run('python3', <String>[script, apk]);
  }

  test('aprova APK sem segredos', () async {
    final r = await examinar(<String, String>{
      'AndroidManifest.xml': 'manifesto',
      'lib/arm64-v8a/libapp.so': 'chave publica catalogo',
    });
    expect(r.exitCode, 0, reason: r.stderr.toString());
  });

  test('reprova chave privada PEM dentro de binário', () async {
    final r = await examinar(<String, String>{
      'lib/arm64-v8a/libapp.so': 'xx$chavePem',
    });
    expect(r.exitCode, 1);
    expect(r.stdout.toString(), contains('lib/arm64-v8a/libapp.so'));
    expect(r.stdout.toString(), contains('chave-privada-pem'));
  });

  test('reprova token e não imprime o valor encontrado', () async {
    final r = await examinar(<String, String>{
      'assets/config.txt': tokenGitlab,
    });
    expect(r.exitCode, 1);
    expect(r.stdout.toString(), contains('token-gitlab'));
    expect('${r.stdout}${r.stderr}', isNot(contains(tokenGitlab)));
  });

  test('reprova keystore e arquivo de ambiente empacotados', () async {
    final r = await examinar(<String, String>{
      'assets/release.jks': 'binario',
      'assets/flutter_assets/.env': 'A=1',
    });
    expect(r.exitCode, 1);
    expect(r.stdout.toString(), contains('assets/release.jks'));
    expect(r.stdout.toString(), contains('assets/flutter_assets/.env'));
  });

  test('falha quando o arquivo não é um APK válido', () async {
    final dir = await Directory.systemTemp.createTemp('scan-apk-test-');
    addTearDown(() => dir.delete(recursive: true));
    final falso = File('${dir.path}/falso.apk')..writeAsStringSync('nao zip');
    final r = await Process.run('python3', <String>[script, falso.path]);
    expect(r.exitCode, 2);
  });

  test('release executa o scanner antes de publicar os artefatos', () {
    final release = File('.github/workflows/release.yml').readAsStringSync();
    final scanner = release.indexOf('python3 tool/scan_apk_secrets.py');
    expect(scanner, greaterThan(-1));
    expect(scanner, lessThan(release.indexOf('gh release upload')));
  });
}
