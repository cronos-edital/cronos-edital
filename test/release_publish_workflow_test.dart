import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('workflow publica assets mesmo quando a GitHub Release ja existe', () {
    final workflow = File('.github/workflows/release.yml');

    expect(workflow.existsSync(), isTrue);

    final content = workflow.readAsStringSync();
    expect(content, contains('gh release view "$RELEASE_TAG"'));
    expect(content, contains('gh release edit "$RELEASE_TAG"'));
    expect(content, contains('gh release upload "$RELEASE_TAG"'));
    expect(content, contains('--clobber'));
    expect(content, contains('gh release create "$RELEASE_TAG"'));
    expect(content, contains('app-release.apk'));
    expect(content, contains('app-release.aab'));
    expect(content, contains('SHA256SUMS.txt'));
    expect(content, contains('provenance.json'));
  });

  test('retry da v1.0.3 dispara o workflow de publicacao apos merge', () {
    final retryWorkflow = File(
      '.github/workflows/retry-release-v1.0.3.yml',
    );

    expect(retryWorkflow.existsSync(), isTrue);

    final content = retryWorkflow.readAsStringSync();
    expect(content, contains('branches:'));
    expect(content, contains('- main'));
    expect(content, contains('gh workflow run release.yml'));
    expect(content, contains('-f tag="$RELEASE_TAG"'));
  });
}
