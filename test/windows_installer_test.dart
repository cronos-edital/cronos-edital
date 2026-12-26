import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _ler(String caminho) => File(caminho).readAsStringSync();

void main() {
  test('executavel e janela do Windows usam o nome Cronos Edital', () {
    final cmake = _ler('windows/CMakeLists.txt');
    final rc = _ler('windows/runner/Runner.rc');

    expect(cmake, contains('set(BINARY_NAME "cronos_edital")'));
    expect(_ler('windows/runner/main.cpp'), contains('L"Cronos Edital"'));
    // CompanyName e ProductName formam a pasta dos dados no %APPDATA%.
    // Mudar depois faz quem ja instalou abrir um app vazio.
    expect(rc, contains(r'VALUE "CompanyName", "com.cronosedital" "\0"'));
    expect(rc, contains(r'VALUE "ProductName", "Cronos Edital" "\0"'));
    expect(rc, isNot(contains('com.example')));
  });

  test('instalador instala por usuario, sem administrador', () {
    final iss = _ler('windows/installer/cronos-edital.iss');

    expect(iss, contains('PrivilegesRequired=lowest'));
    expect(iss, contains('cronos_edital.exe'));
  });

  test('release publica o instalador do Windows', () {
    final workflow = _ler('.github/workflows/release.yml');

    expect(workflow, contains('windows-x64-setup.exe'));
    expect(workflow, contains('needs: windows-installer'));
  });
}
