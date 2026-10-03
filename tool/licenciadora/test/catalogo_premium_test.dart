import 'package:test/test.dart';
import 'package:ferramenta_gerar_licenca/catalogo_premium.dart';

void main() {
  test('extrai o payload do envelope assinado', () {
    final payload = catalogoPremiumPayload({
      'version': 1,
      'payload': {
        'version': 1,
        'editais': [
          {'id': 'a', 'arquivo': 'x/y.json'},
        ],
      },
      'signature': 'abc',
    });
    expect(payload['version'], 1);
    expect(payload['editais'], hasLength(1));
  });

  test('recusa catálogo sem editais', () {
    expect(
      () => catalogoPremiumPayload({'editais': <dynamic>[]}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => catalogoPremiumPayload({'editais': 'não lista'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('recusa travessia de diretório e origem externa', () {
    expect(
      () => catalogoPremiumCaminhoSeguro('../../etc/passwd'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => catalogoPremiumCaminhoSeguro(
        'https://raw.githubusercontent.com/outra-org/repo/main/x.json',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => catalogoPremiumCaminhoSeguro('/Pasta/edital.json'),
      throwsA(isA<FormatException>()),
    );
  });

  test('recusa extensão não permitida', () {
    expect(
      () => catalogoPremiumCaminhoSeguro('Pasta/edital.exe'),
      throwsA(isA<FormatException>()),
    );
  });

  test('converte caminho com percent-encoding e monta a origem', () {
    final seguro = catalogoPremiumCaminhoSeguro(
      'Pasta%20X/Edital%20Premium.json',
    );
    expect(seguro.caminho, 'Pasta X/Edital Premium.json');
    expect(seguro.extensao, '.json');
    expect(
      catalogoPremiumUriOrigem('Pasta%20X/Edital.json').toString(),
      'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/Pasta%20X/Edital.json',
    );
  });

  test('limpa resíduos do catálogo legado no resumo', () {
    final resumo = catalogoPremiumResumo({
      'id': 'tjpi-01',
      'titulo': '',
      'orgao': '',
      'banca': '==============',
      'cargo': 'FICHA INFORMATIVA - EDITAL PREMIUM TRACK',
      'ano': 2026,
    });
    expect(resumo['titulo'], 'tjpi-01');
    expect(resumo['banca'], '');
    expect(resumo['cargo'], '');
  });
}
