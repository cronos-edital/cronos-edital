import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release valida a senha da chave antes do build Android', () {
    final pipeline = File('.gitlab/ci/release.yml').readAsStringSync();

    final validation = pipeline.indexOf('-importkeystore');
    final build = pipeline.indexOf('flutter build apk --release');

    expect(validation, greaterThanOrEqualTo(0));
    expect(validation, lessThan(build));
    expect(pipeline, contains('-srckeypass "\$ANDROID_KEY_PASSWORD"'));
    expect(pipeline, contains('release-signing-validation.p12'));
  });
}
