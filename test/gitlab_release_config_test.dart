import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('imagem CI contém SDK Android exigido pelo release', () {
    final pipeline = File('.gitlab-ci.yml').readAsStringSync();
    final dockerfile = File('ci/android/Dockerfile').readAsStringSync();

    expect(
      pipeline,
      contains('henrique/flutter-android-ci:3.44.9-android-sdk'),
    );
    expect(dockerfile, contains('"ndk;28.2.13676358"'));
    expect(dockerfile, contains('"build-tools;35.0.0"'));
    expect(dockerfile, contains('"platforms;android-35"'));
    expect(dockerfile, contains('"cmake;3.22.1"'));
  });

  test('release valida a senha da chave antes do build Android', () {
    final pipeline = File('.gitlab/ci/release.yml').readAsStringSync();

    final validation = pipeline.indexOf(
      'java tool/VerifyAndroidKeystoreKey.java',
    );
    final build = pipeline.indexOf('flutter build apk --release');

    expect(validation, greaterThanOrEqualTo(0));
    expect(validation, lessThan(build));
    expect(pipeline, contains('"\$ANDROID_KEY_PASSWORD"'));
    expect(pipeline, isNot(contains('keytool -importkeystore')));
    expect(
      pipeline,
      contains('when: on_success\n    paths:\n      - release-assets/'),
    );
  });
}
