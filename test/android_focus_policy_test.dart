import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('modo foco declara receiver privado e canal nativo', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final activity = File(
      'android/app/src/main/kotlin/com/cronosedital/app/MainActivity.kt',
    ).readAsStringSync();
    final receiver = File(
      'android/app/src/main/kotlin/com/cronosedital/app/focus/FocusActionReceiver.kt',
    ).readAsStringSync();

    expect(manifest, contains('android:name=".focus.FocusActionReceiver"'));
    expect(manifest, contains('android:exported="false"'));
    expect(activity, contains('com.cronosedital.app/focus'));
    expect(receiver, contains('FOCUS_PAUSE'));
    expect(receiver, contains('FOCUS_RESUME'));
    expect(receiver, contains('FOCUS_FINISH'));
  });

  test('modo foco não adiciona APIs ou permissões sensíveis proibidas', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final androidSources = Directory('android/app/src/main')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (file) =>
              file.path.endsWith('.xml') ||
              file.path.endsWith('.kt') ||
              file.path.endsWith('.java'),
        )
        .map((file) => file.readAsStringSync())
        .join('\n');

    for (final forbidden in const [
      'android.permission.PACKAGE_USAGE_STATS',
      'android.permission.BIND_ACCESSIBILITY_SERVICE',
      'android.permission.SYSTEM_ALERT_WINDOW',
      'android.permission.QUERY_ALL_PACKAGES',
      'android.permission.RECEIVE_BOOT_COMPLETED',
      'DeviceAdminReceiver',
      'AccessibilityService',
    ]) {
      expect(androidSources, isNot(contains(forbidden)), reason: forbidden);
    }
    expect(manifest, isNot(contains('<service')));
    expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
  });
}
