import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android app não declara permissão de INTERNET -- app 100% offline', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml');
    expect(manifest.existsSync(), isTrue);

    final content = manifest.readAsStringSync();
    expect(content, isNot(contains('android.permission.INTERNET')));
  });
}
