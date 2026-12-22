import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('workflow publica APK AAB checksums e provenance', () {
    final workflow = File('.github/workflows/release.yml');

    expect(workflow.existsSync(), isTrue);

    final content = workflow.readAsStringSync();
    expect(content, contains('app-release.apk'));
    expect(content, contains('app-release.aab'));
    expect(content, contains('SHA256SUMS.txt'));
    expect(content, contains('provenance.json'));
    expect(content, contains('gh release create'));
    expect(content, contains('gh release upload'));
    expect(content, contains('--clobber'));
  });

  test('tag so e criada na etapa final de publicacao', () {
    final content = File('.github/workflows/release.yml').readAsStringSync();

    expect(content, isNot(contains('git tag -a')));
    expect(content, contains(r'--target "$SOURCE_SHA"'));
    expect(content, contains('--generate-notes'));
  });

  test('build longo emite heartbeat durante APK e AAB', () {
    final content = File('.github/workflows/release.yml').readAsStringSync();

    expect(content, contains('run_with_heartbeat'));
    expect(content, contains('Build Android ainda em execucao'));
  });

  test(
    'o versionCode do Android vem do build-number do pubspec.yaml, '
    'nunca de github.run_number (causaria downgrade bloqueado em '
    'dispositivos com uma build mais nova ja instalada)',
    () {
      final content = File('.github/workflows/release.yml').readAsStringSync();

      // O build-number precisa ser extraido do pubspec.yaml (ex: 1.1.0+219)
      // e exposto como output da etapa de resolucao de versao.
      expect(content, contains("build_number=\$build_number"));
      expect(
        content,
        contains(r'BUILD_NUMBER: ${{ steps.version.outputs.build_number }}'),
      );

      // github.run_number nunca pode ser usado como --build-number: ele conta
      // execucoes do workflow neste repositorio e pode ser menor que builds
      // antigas ja instaladas em dispositivos reais.
      expect(
        content,
        isNot(contains(r'BUILD_NUMBER: ${{ github.run_number }}')),
      );
    },
  );
}
