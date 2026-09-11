import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('configuracao de seguranca Android', () {
    test('manifest principal nao permite trafego HTTP cleartext', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml');

      expect(manifest.existsSync(), isTrue);
      final conteudo = manifest.readAsStringSync();
      final cleartextHabilitado = conteudo.contains(
        'android:usesCleartextTraffic="true"',
      );

      expect(cleartextHabilitado, isFalse);
    });

    test('sincronizacao LAN legada nao existe mais no app', () {
      final syncService = File('lib/servicos/sincronizacao_service.dart');
      expect(syncService.existsSync(), isFalse);

      final telaInicial = File('lib/telas/tela_inicial.dart');
      final conteudoTelaInicial = telaInicial.readAsStringSync();
      expect(conteudoTelaInicial.contains('SincronizacaoService'), isFalse);
      expect(conteudoTelaInicial.contains('_iniciarSincronizacao'), isFalse);
    });
  });
}
