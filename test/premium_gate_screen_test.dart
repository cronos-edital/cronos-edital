import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guarda de segurança da cota Premium gratuita.
///
/// Desde a introdução do plano Free com 3 editais Premium/mês, o catálogo é
/// visível para todo mundo -- o bloqueio deixou de ser "tudo ou nada" e
/// passou a ser por cota, verificada no servidor antes de cada instalação.
void main() {
  const fonte = 'lib/telas/tela_editais_premium.dart';
  final texto = File(fonte).readAsStringSync();

  test(
    'o catálogo é carregado mesmo sem Premium (cota Free cobre o resto)',
    () {
      expect(
        texto.contains('if (!PremiumGate.instance.currentValue) return;'),
        isFalse,
        reason:
            'listar o catálogo não pode mais ser bloqueado -- é a cota '
            'de instalação que limita o plano Free, não a listagem',
      );
    },
  );

  test('instalar checa a cota gratuita no servidor antes de baixar', () {
    expect(texto.contains('_consumirCotaGratuita'), isTrue);
    expect(texto.contains('/api/premium/cota'), isTrue);
    expect(texto.contains('PaywallSheet.show(context)'), isTrue);
  });

  test('assinante nunca consome cota', () {
    final funcao = texto.substring(
      texto.indexOf('Future<bool> _consumirCotaGratuita'),
      texto.indexOf('Future<void> _instalar'),
    );
    expect(
      funcao.contains('if (PremiumGate.instance.currentValue) return true;'),
      isTrue,
    );
  });
}
