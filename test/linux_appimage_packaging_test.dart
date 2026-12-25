import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final script = File('tool/linux/build_appimage.sh');
  final desktop = File('linux/packaging/cronos-edital.desktop');

  test('script de empacotamento AppImage existe e builda o release Linux', () {
    expect(script.existsSync(), isTrue);
    final content = script.readAsStringSync();

    expect(content, contains('flutter build linux --release'));
    expect(content, contains('build/linux/x64/release/bundle'));
    expect(content, contains('appimagetool'));
    expect(content, contains('--appimage-extract-and-run'));
    expect(content, contains('cronos-edital-v'));
    expect(content, contains('-x86_64.AppImage'));
    expect(content, contains('sha256sum'));
  });

  test('AppDir tem AppRun, desktop e icone coerentes com o binario', () {
    final content = script.readAsStringSync();
    expect(content, contains('AppRun'));
    expect(content, contains('usr/bin/cronos_edital'));
    expect(content, contains('cronos-edital.desktop'));
    expect(content, contains('cronos-edital.png'));

    expect(desktop.existsSync(), isTrue);
    final entrada = desktop.readAsStringSync();
    expect(entrada, contains('Name=Cronos Edital'));
    expect(entrada, contains('Exec=cronos_edital'));
    expect(entrada, contains('Icon=cronos-edital'));
    expect(entrada, contains('Type=Application'));
    expect(entrada, contains('Categories='));
  });

  test('release publica o AppImage junto com o APK e entra no SHA256SUMS', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();

    expect(workflow, contains('tool/linux/build_appimage.sh'));
    expect(workflow, contains('*.AppImage'));
    expect(workflow, contains('build/linux/x64/release/cronos-edital-v'));
    expect(
      workflow,
      contains('build/linux/x64/release/cronos-edital-v*-x86_64.AppImage'),
    );
  });
}
