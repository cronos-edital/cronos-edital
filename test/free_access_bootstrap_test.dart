import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app inicia no plano Free sem portao de licenca', () {
    final source = File('lib/main.dart').readAsStringSync();

    // Celular abre a tela de toque e computador a casca de desktop, sem portão.
    expect(source, contains('home: usarLayoutDesktop()'));
    expect(source, contains('? const CascaDesktop()'));
    expect(source, contains(': const TelaInicialMobile()'));
    expect(source, isNot(contains('TelaLicenca')));
    expect(source, isNot(contains('LicencaService')));
    expect(source, isNot(contains('_PortaoDeLicenca')));
  });
}
