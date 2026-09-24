import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release usa tag como versao e tolera metadados atrasados', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();

    expect(workflow, contains('--build-name='));
    expect(
      workflow,
      contains('::warning::A tag define a versao de distribuicao'),
    );
    expect(workflow, contains('releases/generate-notes'));
    expect(workflow, contains('Notas preservadas da release existente.'));
    expect(workflow, contains('gh release upload'));
    expect(workflow, contains('--clobber'));
    expect(workflow, isNot(contains('CHANGELOG.md nao possui a secao')));
  });

  test('auto release cria patch depois de CI verde da main', () {
    final workflow = File(
      '.github/workflows/auto-release.yml',
    ).readAsStringSync();

    expect(workflow, contains('workflow_run:'));
    expect(workflow, contains('- Flutter CI'));
    expect(workflow, contains("head_branch == 'main'"));
    expect(workflow, contains('actions: write'));
    expect(workflow, contains('git tag -a'));
    expect(workflow, contains('gh workflow run release.yml'));
    expect(workflow, contains("grep -Fxq 'app-release.apk'"));
    expect(workflow, contains('lib/|android/|assets/|pubspec\\.yaml'));
  });

  test('workflows temporarios de bootstrap e retry foram removidos', () {
    expect(
      File('.github/workflows/bootstrap-release-v1.0.3.yml').existsSync(),
      isFalse,
    );
    expect(
      File('.github/workflows/retry-release-v1.0.3.yml').existsSync(),
      isFalse,
    );
  });
}
