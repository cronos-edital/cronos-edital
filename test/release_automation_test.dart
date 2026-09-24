import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release roda apenas apos CI verde da main ou disparo manual', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();

    expect(workflow, contains('workflow_run:'));
    expect(workflow, contains('- Flutter CI'));
    expect(workflow, contains("head_branch == 'main'"));
    expect(workflow, contains("workflow_run.conclusion == 'success'"));
    expect(workflow, contains('workflow_dispatch:'));
  });

  test('release compila antes de publicar e nao depende de outro workflow', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();

    final buildIndex = workflow.indexOf('- name: Build signed APK and AAB');
    final publishIndex = workflow.indexOf('- name: Publish GitHub Release');

    expect(buildIndex, greaterThanOrEqualTo(0));
    expect(publishIndex, greaterThan(buildIndex));
    expect(workflow, isNot(contains('gh workflow run')));
    expect(workflow, isNot(contains("push:\n    tags:")));
  });

  test('workflows de release duplicados foram removidos', () {
    expect(File('.github/workflows/auto-release.yml').existsSync(), isFalse);
    expect(File('.github/workflows/android-release.yml').existsSync(), isFalse);
    expect(File('.github/workflows/release.yml').existsSync(), isTrue);
  });
}
