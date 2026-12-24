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
      'DeviceAdminReceiver',
      'AccessibilityService',
    ]) {
      expect(androidSources, isNot(contains(forbidden)), reason: forbidden);
    }
    expect(manifest, isNot(contains('<service')));
    expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
  });

  test('boot só reagenda lembretes locais em receiver privado (#65)', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final receiver = File(
      'android/app/src/main/kotlin/com/cronosedital/app/reminders/'
      'ReminderReceiver.kt',
    ).readAsStringSync();
    final scheduler = File(
      'android/app/src/main/kotlin/com/cronosedital/app/reminders/'
      'ReminderScheduler.kt',
    ).readAsStringSync();

    // A permissão de boot existe só para o receiver de lembretes.
    expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    final bloco = RegExp(
      r'<receiver[^>]*\.reminders\.ReminderReceiver[\s\S]*?</receiver>',
    ).firstMatch(manifest)?.group(0);
    expect(bloco, isNotNull);
    expect(bloco, contains('android:exported="false"'));
    expect(bloco, contains('android.intent.action.BOOT_COMPLETED'));
    expect(
      'BOOT_COMPLETED'.allMatches(manifest).length,
      2,
      reason: 'permissão + um único intent-filter',
    );
    expect(receiver, contains('ReminderScheduler(context).restore()'));

    // Alarmes inexatos: sem permissões de alarme exato.
    expect(manifest, isNot(contains('SCHEDULE_EXACT_ALARM')));
    expect(manifest, isNot(contains('USE_EXACT_ALARM')));
    expect(scheduler, contains('setAndAllowWhileIdle'));
    expect(scheduler, isNot(contains('setExact')));
  });
}
