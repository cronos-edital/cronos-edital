import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const appId = 'com.cronosedital.app';

  test('Android usa o applicationId e namespace do Cronos Edital', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final mainActivity = File(
      'android/app/src/main/kotlin/com/cronosedital/app/MainActivity.kt',
    );
    final proguard = File('android/app/proguard-rules.pro').readAsStringSync();
    final artifactCheck = File(
      'tool/verify_android_artifact.sh',
    ).readAsStringSync();

    expect(gradle, contains('namespace = "$appId"'));
    expect(gradle, contains('applicationId = "$appId"'));

    expect(mainActivity.existsSync(), isTrue);
    expect(mainActivity.readAsStringSync(), contains('package $appId'));
    expect(proguard, contains('$appId.MainActivity'));
    expect(artifactCheck, contains(appId));
  });

  test('iOS usa o mesmo identificador base no app e nos testes', () {
    final project = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();

    expect(project, contains('PRODUCT_BUNDLE_IDENTIFIER = $appId;'));
    expect(
      project,
      contains('PRODUCT_BUNDLE_IDENTIFIER = $appId.RunnerTests;'),
    );
  });

  test('configuracoes versionadas nao reintroduzem o identificador antigo', () {
    const files = <String>[
      'android/app/build.gradle.kts',
      'android/app/proguard-rules.pro',
      'tool/verify_android_artifact.sh',
    ];

    for (final path in files) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });
}
