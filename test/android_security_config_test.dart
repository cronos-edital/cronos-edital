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

    final legacyContent = legacyRules.readAsStringSync();
    for (final domain in <String>[
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
      'device_file',
      'device_database',
      'device_sharedpref',
    ]) {
      expect(
        legacyContent,
        contains('<exclude domain="$domain" path="." />'),
        reason: 'backup_rules.xml deve excluir todo o domínio $domain',
      );
    }

    final extractionContent = extractionRules.readAsStringSync();
    expect(extractionContent, contains('<cloud-backup'));
    expect(extractionContent, contains('<device-transfer>'));
    for (final domain in <String>[
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
    ]) {
      expect(
        RegExp(
          '<exclude domain="$domain" path="\\." />',
        ).allMatches(extractionContent).length,
        2,
        reason:
            'data_extraction_rules.xml deve excluir $domain no cloud backup e na transferência entre dispositivos',
      );
    }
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

  test(
    'verificador de release aceita referências compiladas sem depender do caminho físico',
    () {
      final verifier = File('tool/verify_android_artifact.sh');

      expect(verifier.existsSync(), isTrue);

      final content = verifier.readAsStringSync();
      expect(content, contains('dataExtractionRules'));
      expect(content, contains('fullBackupContent'));
      expect(content, contains('@ref/0x'));
      expect(content, isNot(contains('files list')));
      expect(content, isNot(contains('res/xml/data_extraction_rules.xml')));
      expect(content, isNot(contains('res/xml/backup_rules.xml')));
    },
  );

  test('release gera e publica relatórios transitivos de dependências', () {
    final generator = File('tool/generate_dependency_reports.sh');
    final workflow = File('.github/workflows/release.yml');

    expect(generator.existsSync(), isTrue);
    expect(workflow.existsSync(), isTrue);

    final generatorContent = generator.readAsStringSync();
    expect(generatorContent, contains('flutter pub deps --json'));
    expect(
      generatorContent,
      contains('android/gradle/wrapper/gradle-wrapper.properties'),
    );
    expect(generatorContent, contains('GRADLE_USER_HOME'));
    expect(generatorContent, contains('wrapper/dists'));
    expect(
      generatorContent,
      contains('--configuration releaseRuntimeClasspath'),
    );
    expect(
      generatorContent,
      contains('android-release-runtime-dependencies.txt'),
    );

    final workflowContent = workflow.readAsStringSync();
    expect(workflowContent, contains('Generate dependency reports'));
    expect(
      workflowContent,
      contains('bash ./tool/generate_dependency_reports.sh'),
    );
    expect(
      workflowContent,
      contains('test -s build/app/outputs/mapping/release/mapping.txt'),
    );
    expect(
      workflowContent,
      contains('release-metadata/flutter-dependencies.json'),
    );
    expect(
      workflowContent,
      contains('release-metadata/android-release-runtime-dependencies.txt'),
    );
    expect(workflowContent, contains('find release-metadata -type f'));

    final buildStep = workflowContent.indexOf(
      '- name: Build signed APK and AAB',
    );
    final reportStep = workflowContent.indexOf(
      '- name: Generate dependency reports',
    );
    expect(buildStep, greaterThanOrEqualTo(0));
    expect(reportStep, greaterThan(buildStep));
  });
}
