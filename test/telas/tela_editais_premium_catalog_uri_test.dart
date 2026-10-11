import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/telas/tela_editais_premium.dart';

void main() {
  group('uriCatalogoPremium', () {
    test('não envia parâmetro de cache-busting (issue #25): CDN deve poder '
        'responder do cache em vez de pagar o caminho frio da Vercel a cada '
        'abertura de tela', () {
      final uri = uriCatalogoPremium();

      expect(
        uri.queryParameters,
        isEmpty,
        reason:
            'um ?t=<timestamp> aqui anula o Cache-Control: '
            'public, max-age=300 declarado pelo painel único para '
            'catalog.json',
      );
      expect(uri.toString(), 'https://cronoseditais.vercel.app/catalog.json');
    });

    test('chamadas sucessivas retornam a mesma URI estável', () {
      final primeira = uriCatalogoPremium();
      final segunda = uriCatalogoPremium();

      // Nada de timestamp embutido: duas chamadas devem produzir URIs
      // idênticas, não apenas URIs com o mesmo host/path.
      expect(primeira, segunda);
    });
  });
}
