import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deeplinks ficam só com o app_links, sem rota extra do Flutter', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    expect(
      manifest,
      matches(
        RegExp(
          r'android:name="flutter_deeplinking_enabled"\s+'
          r'android:value="false"',
        ),
      ),
    );
    expect(manifest, contains('android:scheme="cronoseditais"'));
  });
}
