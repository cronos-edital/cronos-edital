import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android define política explícita de backup sem restauração', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml');
    final legacyRules = File('android/app/src/main/res/xml/backup_rules.xml');
    final extractionRules = File(
      'android/app/src/main/res/xml/data_extraction_rules.xml',
    );

    expect(manifest.existsSync(), isTrue);
    expect(legacyRules.existsSync(), isTrue);
    expect(extractionRules.existsSync(), isTrue);

    final manifestContent = manifest.readAsStringSync();
    expect(manifestContent, contains('android:allowBackup="false"'));
    expect(
      manifestContent,
      contains('android:fullBackupContent="@xml/backup_rules"'),
    );
    expect(
      manifestContent,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );

    expect(legacyRules.readAsStringSync(), contains('domain="sharedpref"'));
    expect(extractionRules.readAsStringSync(), contains('<device-transfer>'));
  });

  test('release Android mantém R8 e shrinking habilitados', () {
    final buildScript = File('android/app/build.gradle.kts');
    final proguard = File('android/app/proguard-rules.pro');

    expect(buildScript.existsSync(), isTrue);
    expect(proguard.existsSync(), isTrue);

    final content = buildScript.readAsStringSync();
    expect(content, contains('isMinifyEnabled = true'));
    expect(content, contains('isShrinkResources = true'));
    expect(content, contains('proguard-rules.pro'));
  });

  test('R8 ignora apenas referências opcionais do Play Core do Flutter', () {
    final proguard = File('android/app/proguard-rules.pro');

    expect(proguard.existsSync(), isTrue);

    final content = proguard.readAsStringSync();
    expect(
      content,
      contains('-dontwarn com.google.android.play.core.splitcompat.**'),
    );
    expect(
      content,
      contains('-dontwarn com.google.android.play.core.splitinstall.**'),
    );
    expect(
      content,
      contains('-dontwarn com.google.android.play.core.tasks.**'),
    );
    expect(
      content,
      isNot(contains('-dontwarn com.google.android.play.core.**')),
    );
  });
}
