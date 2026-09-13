import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('assinatura Android de producao', () {
    test('release usa signingConfig propria e nunca a debug', () {
      final gradle = File('android/app/build.gradle.kts');
      expect(gradle.existsSync(), isTrue);

      final content = gradle.readAsStringSync();
      expect(content.contains('signingConfigs.getByName("release")'), isTrue);
      expect(content.contains('signingConfigs.getByName("debug")'), isFalse);
      expect(content.contains('project.file(configuredPath)'), isTrue);
      expect(content.contains('rootProject.file(configuredPath)'), isFalse);
    });

    test('workflow exige keystore e valida o certificado de release', () {
      final workflow = File('.github/workflows/android-release.yml');
      expect(workflow.existsSync(), isTrue);

      final content = workflow.readAsStringSync();
      expect(content.contains('ANDROID_KEYSTORE_BASE64'), isTrue);
      expect(content.contains('ANDROID_KEYSTORE_PASSWORD'), isTrue);
      expect(content.contains('ANDROID_KEY_ALIAS'), isTrue);
      expect(content.contains('ANDROID_KEY_PASSWORD'), isTrue);
      expect(content.contains('ANDROID_RELEASE_CERT_SHA256'), isTrue);
      expect(content.contains('apksigner'), isTrue);
      expect(content.contains('flutter build appbundle --release'), isTrue);
    });
  });
}
