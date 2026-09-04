import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android app declares INTERNET permission for premium downloads', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml');
    expect(manifest.existsSync(), isTrue);

    final content = manifest.readAsStringSync();
    expect(content, contains('android.permission.INTERNET'));
  });
}
