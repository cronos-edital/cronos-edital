import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guarda de segurança do catálogo premium.
///
/// Os editais premium só podem ser carregados com Premium verificado por
/// assinatura Ed25519. Este teste protege a ordem das condições na tela: o
/// bloqueio precisa vir antes de qualquer carregamento de catálogo.
void main() {
  const fonte = 'lib/telas/tela_editais_premium.dart';
  final texto = File(fonte).readAsStringSync();

  test('a tela exige Premium antes de listar os editais', () {
    final bloqueio = texto.indexOf('!PremiumGate.instance.currentValue');
    final carregamento = texto.indexOf('Future<void> _carregarCatalogo()');

    expect(bloqueio, greaterThanOrEqualTo(0));
    expect(carregamento, greaterThanOrEqualTo(0));
    expect(
      bloqueio,
      lessThan(texto.indexOf('body:')),
      reason: 'o portão precisa abrir o corpo da tela',
    );
    expect(
      texto.contains('_buildAvisoAssinante'),
      isTrue,
      reason: 'usuário sem Premium precisa de uma saída, não de uma tela vazia',
    );
    expect(texto.contains('TelaLoginAssinante.show(context)'), isTrue);
  });

  test('o catálogo não é carregado enquanto não há Premium', () {
    expect(
      texto.contains('if (!PremiumGate.instance.currentValue) return;'),
      isTrue,
      reason: 'a carga do catálogo precisa ser abortada para usuário Free',
    );
  });
}
