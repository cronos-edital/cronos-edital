import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android usa trio compativel AGP, Gradle e Kotlin', () {
    final settings = File('android/settings.gradle.kts').readAsStringSync();
    final wrapper = File(
      'android/gradle/wrapper/gradle-wrapper.properties',
    ).readAsStringSync();
    final appBuild = File('android/app/build.gradle.kts').readAsStringSync();

    expect(
      settings,
      contains('id("com.android.application") version "8.11.1"'),
    );
    expect(
      settings,
      contains('id("org.jetbrains.kotlin.android") version "2.2.20"'),
    );
    expect(wrapper, contains('gradle-8.14.5-all.zip'));
    expect(appBuild, contains('id("org.jetbrains.kotlin.android")'));
  });

  test('watcher VFS do Gradle permanece desabilitado', () {
    final properties = File('android/gradle.properties').readAsStringSync();

    expect(properties, contains('org.gradle.vfs.watch=false'));
  });

  test('Gradle limita memoria para caber no runner de CI', () {
    final properties = File('android/gradle.properties').readAsStringSync();

    expect(properties, contains('-Xmx4G'));
    expect(properties, contains('MaxMetaspaceSize=1G'));
    expect(properties, contains('ReservedCodeCacheSize=256m'));
    expect(properties, isNot(contains('-Xmx8G')));
  });

  test(
    'debug UMP usa identificador separado para validação no dispositivo',
    () {
      final appBuild = File('android/app/build.gradle.kts').readAsStringSync();

      expect(appBuild, contains('applicationIdSuffix = ".umpvalidation"'));
    },
  );

  test(
    'flags de migracao do Flutter, quando presentes, ficam desabilitadas',
    () {
      final properties = File('android/gradle.properties').readAsStringSync();

      final newDsl = RegExp(
        r'^android\.newDsl=(.*)$',
        multiLine: true,
      ).firstMatch(properties)?.group(1)?.trim();
      final builtInKotlin = RegExp(
        r'^android\.builtInKotlin=(.*)$',
        multiLine: true,
      ).firstMatch(properties)?.group(1)?.trim();

      expect(newDsl == null || newDsl == 'false', isTrue);
      expect(builtInKotlin == null || builtInKotlin == 'false', isTrue);
    },
  );
}
