import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app inicia no plano Free sem portao de licenca', () {
    final source = File('lib/main.dart').readAsStringSync();

    expect(source, contains('home: const TelaInicialMobile()'));
    expect(source, isNot(contains('TelaLicenca')));
    expect(source, isNot(contains('LicencaService')));
    expect(source, isNot(contains('_PortaoDeLicenca')));
  });
}
