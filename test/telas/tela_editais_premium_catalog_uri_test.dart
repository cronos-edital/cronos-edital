import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/telas/tela_editais_premium.dart';

void main() {
  group('uriCatalogoPremium', () {
    test('não envia parâmetro de cache-busting (issue #25): resposta '
        'da HostGator pode ser reutilizada pelo cache HTTP', () {
      final uri = uriCatalogoPremium();

      expect(
        uri.queryParameters,
        isEmpty,
        reason:
            'um ?t=<timestamp> aqui anula o cache HTTP da HostGator '
            'para catalog.json',
      );
      expect(uri.toString(), 'https://api.tapiocageek.com.br/catalog.json');
    });

    test('chamadas sucessivas retornam a mesma URI estável', () {
      final primeira = uriCatalogoPremium();
      final segunda = uriCatalogoPremium();

      // Nada de timestamp embutido: duas chamadas devem produzir URIs
      // idênticas, não apenas URIs com o mesmo host/path.
      expect(primeira, segunda);
    });
  });

  group('uriDownloadPremium', () {
    test('não acrescenta parâmetro de cache-busting ao baixar um arquivo de '
        'edital (issue #25)', () {
      const url = 'https://api.tapiocageek.com.br/editais/edital-1.pdf';

      final uri = uriDownloadPremium(url);

      expect(uri.queryParameters, isEmpty);
      expect(uri.toString(), url);
    });

    test('preserva querystring que já vem do próprio catálogo', () {
      const url =
          'https://api.tapiocageek.com.br/editais/edital-1.pdf'
          '?versao=3';

      final uri = uriDownloadPremium(url);

      // uriDownloadPremium não deve remover nem adicionar parâmetros: só
      // não deve injetar um timestamp de invalidação por conta própria.
      expect(uri.toString(), url);
    });
  });

  test('capa decodifica no tamanho exibido, não na largura da tela', () {
    expect(larguraDecodificacaoCapa(1), 56);
    expect(larguraDecodificacaoCapa(2.75), 154);
  });
}
