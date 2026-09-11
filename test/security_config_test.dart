import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('configuracao de seguranca Android', () {
    test('manifest principal nao permite trafego HTTP cleartext', () async {
      final manifest = File('android/app/src/main/AndroidManifest.xml');

      expect(await manifest.exists(), isTrue);
      final conteudo = await manifest.readAsString();

      expect(
        conteudo,
        isNot(contains('android:usesCleartextTraffic="true"')),
      );
    });

    test('sincronizacao LAN legada nao existe mais no app', () async {
      final syncService = File('lib/servicos/sincronizacao_service.dart');
      expect(await syncService.exists(), isFalse);

      final telaInicial = File('lib/telas/tela_inicial.dart');
      final conteudo = await telaInicial.readAsString();

      expect(conteudo, isNot(contains('SincronizacaoService')));
      expect(conteudo, isNot(contains('_iniciarSincronizacao')));
    });
  });
}
