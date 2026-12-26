import 'dart:convert';

import 'package:tracker_editais/servicos/busca_online_edital.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];

void main() {
  test('interpretarLogos ordena por relevância e ignora páginas sem imagem', () {
    const json =
        '{"query":{"pages":{"1":{"title":"B","index":2,"thumbnail":{"source":"https://x/b.png"}},'
        '"2":{"title":"A","index":1,"thumbnail":{"source":"https://x/a.png"}},'
        '"3":{"title":"Sem","index":3},'
        '"4":{"title":"Http","index":4,"thumbnail":{"source":"http://x/h.png"}}}}}';
    final r = BuscaOnlineEdital.interpretarLogos(json);
    expect(r.map((e) => e.titulo), ['A', 'B']);
  });

  test('interpretarLogos tolera resposta sem resultados', () {
    expect(BuscaOnlineEdital.interpretarLogos('{"batchcomplete":""}'), isEmpty);
  });

  test('interpretarSalarios extrai valores em reais sem repetir', () {
    const html =
        '<a class="result__snippet" href="x">Analista começa com <b>R\$ 16.040,88</b> e técnico R\$ 9.776,71.</a>'
        '<a class="result__snippet" href="y">De novo R\$ 16.040,88 e R\$ 8.000,00 &amp; mais</a>';
    final r = BuscaOnlineEdital.interpretarSalarios(html);
    expect(r.map((e) => e.valor), [
      'R\$ 16.040,88',
      'R\$ 9.776,71',
      'R\$ 8.000,00',
    ]);
    expect(r.first.contexto, isNot(contains('<b>')));
  });

  test('baixarLogoComoDataUri devolve data URI de PNG', () async {
    final b = BuscaOnlineEdital(
      cliente: MockClient((_) async => http.Response.bytes(_png, 200)),
    );
    final uri = await b.baixarLogoComoDataUri(Uri.parse('https://x/a.png'));
    expect(uri, startsWith('data:image/png;base64,'));
    expect(base64Decode(uri.split('base64,')[1]), _png);
  });

  test(
    'baixarLogoComoDataUri recusa não-imagem, grande demais e http',
    () async {
      final html = BuscaOnlineEdital(
        cliente: MockClient((_) async => http.Response('<html>', 200)),
      );
      expect(
        () => html.baixarLogoComoDataUri(Uri.parse('https://x/a')),
        throwsFormatException,
      );
      final grande = BuscaOnlineEdital(
        cliente: MockClient(
          (_) async => http.Response.bytes([
            ..._png,
            ...List.filled(400 * 1024, 0),
          ], 200),
        ),
      );
      expect(
        () => grande.baixarLogoComoDataUri(Uri.parse('https://x/a')),
        throwsFormatException,
      );
      expect(
        () => html.baixarLogoComoDataUri(Uri.parse('http://x/a')),
        throwsFormatException,
      );
    },
  );

  test('buscarLogos envia User-Agent e usa só a Wikipédia', () async {
    late http.Request visto;
    final b = BuscaOnlineEdital(
      cliente: MockClient((r) async {
        visto = r;
        return http.Response('{}', 200);
      }),
    );
    await b.buscarLogos('Tribunal Regional do Trabalho');
    expect(visto.url.host, 'pt.wikipedia.org');
    expect(visto.headers['User-Agent'], contains('CronosEdital'));
    expect(await b.buscarLogos('ab'), isEmpty);
  });
}
