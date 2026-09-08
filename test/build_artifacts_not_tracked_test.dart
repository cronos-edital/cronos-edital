import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Regressão: um artefato de build (`android/build/reports/.../*.html`)
/// já foi versionado por engano no passado porque o `.gitignore` de
/// `android/` não cobria a pasta `build/` (só a raiz do repo cobria).
/// Este teste garante que isso não volta a acontecer.
void main() {
  test('nenhum arquivo dentro de android/build está versionado no git', () {
    final resultado = Process.runSync('git', ['ls-files', 'android/build']);
    expect(
      resultado.exitCode,
      0,
      reason: 'git ls-files falhou: ${resultado.stderr}',
    );

    final rastreados = (resultado.stdout as String).trim();
    expect(
      rastreados,
      isEmpty,
      reason:
          'Artefatos de build do Android não devem ser versionados: $rastreados',
    );
  });

  test('android/.gitignore ignora a pasta build/', () {
    final gitignore = File('android/.gitignore');
    expect(gitignore.existsSync(), isTrue);

    final conteudo = gitignore.readAsStringSync();
    final ignoraBuild = conteudo
        .split('\n')
        .map((linha) => linha.trim())
        .any((linha) => linha == '/build/' || linha == 'build/');

    expect(
      ignoraBuild,
      isTrue,
      reason: 'android/.gitignore deve ter uma linha "/build/" ou "build/"',
    );
  });
}
