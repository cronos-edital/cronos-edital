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
}
