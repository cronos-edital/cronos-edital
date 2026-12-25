import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const appId = 'com.cronosedital.app';
  const binario = 'cronos_edital';

  test('Linux usa o binario e o application id do Cronos Edital', () {
    final cmake = File('linux/CMakeLists.txt').readAsStringSync();

    expect(cmake, contains('set(BINARY_NAME "$binario")'));
    expect(cmake, contains('set(APPLICATION_ID "$appId")'));
    expect(cmake, isNot(contains('tracker_editais')));
    expect(cmake, isNot(contains('com.example.')));
  });

  test('janela do Linux mostra o nome Cronos Edital', () {
    final app = File('linux/runner/my_application.cc').readAsStringSync();

    expect(app, contains('"Cronos Edital"'));
    expect(app, isNot(contains('"tracker_editais"')));
  });
}
