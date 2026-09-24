import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('workflow publica assets mesmo quando a GitHub Release ja existe', () {
    final workflow = File('.github/workflows/release.yml');

    expect(workflow.existsSync(), isTrue);

    final content = workflow.readAsStringSync();
    expect(content, contains(r'gh release view "$RELEASE_TAG"'));
    expect(content, contains(r'gh release edit "$RELEASE_TAG"'));
    expect(content, contains(r'gh release upload "$RELEASE_TAG"'));
    expect(content, contains('--clobber'));
    expect(content, contains(r'gh release create "$RELEASE_TAG"'));
    expect(content, contains('app-release.apk'));
    expect(content, contains('app-release.aab'));
    expect(content, contains('SHA256SUMS.txt'));
    expect(content, contains('provenance.json'));
  });

  test('auto release repara tag existente sem APK e dispara publicacao', () {
    final autoReleaseWorkflow = File('.github/workflows/auto-release.yml');

    expect(autoReleaseWorkflow.existsSync(), isTrue);

    final content = autoReleaseWorkflow.readAsStringSync();
    expect(content, contains('workflow_run:'));
    expect(content, contains('- Flutter CI'));
    expect(content, contains("head_branch == 'main'"));
    expect(content, contains("grep -Fxq 'app-release.apk'"));
    expect(content, contains('gh workflow run release.yml'));
    expect(content, contains(r'-f tag="$latest_tag"'));
  });
}
