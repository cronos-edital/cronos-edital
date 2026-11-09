import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guarda estrutural para a instrumentação de tempo pedida pelas issues
/// #26 e #27: medir no aparelho real cada etapa do carregamento dos
/// Editais Premium, em vez de assumir os números de host usados na
/// investigação original.
void main() {
  const fonte = 'lib/telas/tela_editais_premium.dart';
  final texto = File(fonte).readAsStringSync();

  group('issues #26 e #27 — instrumentação de tempo no aparelho', () {
    test('_iniciar mede o tempo até a primeira pintura', () {
      expect(
        texto.contains("logTempo(\n      'TelaEditaisPremium._iniciar"),
        isTrue,
      );
    });

    test('_carregarCatalogo mede cache, rede e validação separadamente', () {
      expect(
        texto.contains(
          "'TelaEditaisPremium._carregarCatalogo[cache] (validar+popular)'",
        ),
        isTrue,
      );
      expect(
        texto.contains(
          "'TelaEditaisPremium._carregarCatalogo[rede] (fetch http)'",
        ),
        isTrue,
      );
      expect(
        texto.contains(
          "'TelaEditaisPremium._carregarCatalogo[rede] (validarCatalogoParaListagem)'",
        ),
        isTrue,
        reason:
            'issue #26 pede medir separadamente o tempo da validação (que '
            'inclui a tentativa de assinatura Ed25519), não só o total',
      );
      expect(
        texto.contains(
          "'TelaEditaisPremium._carregarCatalogo[rede] (_popularItens)'",
        ),
        isTrue,
      );
    });
  });

  test('issue #27 — logTempo não emite no APK de release', () {
    final logUtils = File('lib/log_utils.dart').readAsStringSync();
    final inicio = logUtils.indexOf('void logTempo(');
    final guarda = logUtils.indexOf('if (kReleaseMode) return;', inicio);
    final emissao = logUtils.indexOf('debugPrint(', inicio);

    expect(inicio, greaterThanOrEqualTo(0));
    expect(guarda, greaterThan(inicio));
    expect(guarda, lessThan(emissao));
  });

  group('issue #26 — catálogo legado não paga a tentativa de assinatura', () {
    final fonteSeguranca = 'lib/servicos/catalogo_premium_security.dart';
    final textoSeguranca = File(fonteSeguranca).readAsStringSync();

    test('validarCatalogo recusa envelopes sem version/payload/signature '
        'antes de canonicalizar ou verificar assinatura', () {
      final indiceGuarda = textoSeguranca.indexOf(
        "raiz['version'] != versaoSchema",
      );
      final indiceCanonical = textoSeguranca.indexOf('_canonicalJson(');
      final indiceVerify = textoSeguranca.indexOf('_algoritmo.verify(');

      expect(indiceGuarda, greaterThanOrEqualTo(0));
      expect(
        indiceGuarda,
        lessThan(indiceCanonical),
        reason:
            'a guarda de schema precisa vir antes da canonicalização '
            'cara, senão todo catálogo legado paga o custo da tentativa',
      );
      expect(indiceGuarda, lessThan(indiceVerify));
    });
  });
}
