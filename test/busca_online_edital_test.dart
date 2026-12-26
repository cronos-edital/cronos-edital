import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/servicos/busca_online_edital.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];

const _wikidataBusca =
    '{"search":[{"id":"Q1","label":"Receita Federal"},{"id":"Q2"},{"id":"Q3"}]}';
const _wikidataEntidades =
    '{"entities":{'
    '"Q1":{"labels":{"pt":{"value":"Receita Federal do Brasil"}},"claims":{'
    '"P154":[{"mainsnak":{"datavalue":{"value":"Logo Receita.svg"}}}],'
    '"P94":[{"mainsnak":{"datavalue":{"value":"Brasao.svg"}}}]}},'
    '"Q2":{"labels":{},"claims":{"P94":[{"mainsnak":{"datavalue":{"value":"Brasão de Fortaleza.svg"}}}]}},'
    '"Q3":{"labels":{},"claims":{"P31":[]}}}}';

void main() {
  group('ícones', () {
    test('interpretarLogos ordena por relevância e ignora sem imagem/http', () {
      const json =
          '{"query":{"pages":{"1":{"title":"B","index":2,"thumbnail":{"source":"https://x/b.png"}},'
          '"2":{"title":"A","index":1,"thumbnail":{"source":"https://x/a.png"}},'
          '"3":{"title":"Sem","index":3},'
          '"4":{"title":"Http","index":4,"thumbnail":{"source":"http://x/h.png"}}}}}';
      expect(BuscaOnlineEdital.interpretarLogos(json).map((e) => e.titulo), [
        'A',
        'B',
      ]);
    });

    test('interpretarLogos tolera resposta sem resultados', () {
      expect(
        BuscaOnlineEdital.interpretarLogos('{"batchcomplete":""}'),
        isEmpty,
      );
    });

    test('Wikidata: prefere logo (P154) ao brasão e ignora sem imagem', () {
      final ids = BuscaOnlineEdital.interpretarBuscaWikidata(_wikidataBusca);
      expect(ids, ['Q1', 'Q2', 'Q3']);
      final r = BuscaOnlineEdital.interpretarLogosWikidata(
        _wikidataEntidades,
        ids,
      );
      expect(r.map((e) => e.titulo), ['Receita Federal do Brasil', 'Q2']);
      expect(r.first.url.host, 'commons.wikimedia.org');
      expect(r.first.url.path, contains('Logo%20Receita.svg'));
      expect(r.first.url.queryParameters['width'], '256');
      expect(r.first.fonte, 'Wikidata');
      expect(r[1].url.path, contains('Special:FilePath/Bras'));
    });

    test(
      'buscarLogos junta Wikidata + Wikipédia, Wikidata primeiro, sem repetir',
      () async {
        final b = BuscaOnlineEdital(
          cliente: MockClient((r) async {
            if (r.url.host == 'www.wikidata.org') {
              return http.Response(
                r.url.queryParameters['action'] == 'wbsearchentities'
                    ? _wikidataBusca
                    : _wikidataEntidades,
                200,
              );
            }
            return http.Response(
              '{"query":{"pages":{"9":{"title":"Pag","index":1,"thumbnail":{"source":"https://upload.wikimedia.org/p.png"}}}}}',
              200,
            );
          }),
        );
        final r = await b.buscarLogos('Receita Federal');
        expect(r.map((e) => e.fonte), ['Wikidata', 'Wikidata', 'Wikipédia']);
      },
    );

    test('buscarLogos usa a Wikipédia se o Wikidata falhar (429)', () async {
      final b = BuscaOnlineEdital(
        cliente: MockClient((r) async {
          if (r.url.host == 'www.wikidata.org') return http.Response('', 429);
          return http.Response(
            '{"query":{"pages":{"9":{"title":"Pag","index":1,"thumbnail":{"source":"https://upload.wikimedia.org/p.png"}}}}}',
            200,
          );
        }),
      );
      expect((await b.buscarLogos('INSS')).single.titulo, 'Pag');
    });

    test('buscarLogos propaga o erro quando as duas fontes falham', () async {
      final b = BuscaOnlineEdital(
        cliente: MockClient((_) async => http.Response('', 429)),
      );
      expect(() => b.buscarLogos('INSS'), throwsA(isA<http.ClientException>()));
    });

    test('buscarLogos envia User-Agent e ignora nomes curtos', () async {
      final vistos = <http.Request>[];
      final b = BuscaOnlineEdital(
        cliente: MockClient((r) async {
          vistos.add(r);
          return http.Response('{}', 200);
        }),
      );
      await b.buscarLogos('Tribunal Regional do Trabalho');
      expect(vistos, isNotEmpty);
      expect(vistos.map((r) => r.url.host).toSet(), {
        'www.wikidata.org',
        'pt.wikipedia.org',
      });
      expect(
        vistos.every((r) => r.headers['User-Agent']!.contains('CronosEdital')),
        isTrue,
      );
      expect(await b.buscarLogos('ab'), isEmpty);
    });

    test('baixarLogoComoDataUri devolve data URI de PNG', () async {
      final b = BuscaOnlineEdital(
        cliente: MockClient((_) async => http.Response.bytes(_png, 200)),
      );
      final uri = await b.baixarLogoComoDataUri(
        Uri.parse('https://upload.wikimedia.org/a.png'),
      );
      expect(uri, startsWith('data:image/png;base64,'));
      expect(base64Decode(uri.split('base64,')[1]), _png);
    });

    test(
      'baixarLogoComoDataUri recusa não-imagem, grande, http e outro host',
      () async {
        final html = BuscaOnlineEdital(
          cliente: MockClient((_) async => http.Response('<html>', 200)),
        );
        final grande = BuscaOnlineEdital(
          cliente: MockClient(
            (_) async => http.Response.bytes([
              ..._png,
              ...List.filled(400 * 1024, 0),
            ], 200),
          ),
        );
        const ok = 'https://upload.wikimedia.org/a';
        expect(
          () => html.baixarLogoComoDataUri(Uri.parse(ok)),
          throwsFormatException,
        );
        expect(
          () => grande.baixarLogoComoDataUri(Uri.parse(ok)),
          throwsFormatException,
        );
        expect(
          () => html.baixarLogoComoDataUri(
            Uri.parse('http://upload.wikimedia.org/a'),
          ),
          throwsFormatException,
        );
        expect(
          () => html.baixarLogoComoDataUri(Uri.parse('https://evil.com/a.png')),
          throwsFormatException,
        );
        expect(
          () => html.baixarLogoComoDataUri(
            Uri.parse('https://wikimedia.org.evil.com/a.png'),
          ),
          throwsFormatException,
        );
      },
    );
  });

  group('valor do cargo', () {
    test('valorNumerico converte formato brasileiro', () {
      expect(BuscaOnlineEdital.valorNumerico('R\$ 16.040,88'), 16040.88);
      expect(BuscaOnlineEdital.valorNumerico('R\$ 8.000'), 8000);
      expect(BuscaOnlineEdital.valorNumerico('R\$'), isNull);
    });

    test(
      'página real: ignora anúncio, faixa implausível e valores truncados',
      () {
        final html = File(
          'test/fixtures/duckduckgo_salario_trt2.html',
        ).readAsStringSync();
        final r = BuscaOnlineEdital.interpretarSalarios(
          html,
          cargo: 'Analista Judiciário',
        );
        expect(r, isNotEmpty);
        expect(r.length, lessThanOrEqualTo(BuscaOnlineEdital.maxSalarios));
        for (final c in r) {
          final n = BuscaOnlineEdital.valorNumerico(c.valor)!;
          expect(n, inInclusiveRange(1500, 80000), reason: c.valor);
          expect(c.fonte, isNot(contains('duckduckgo')));
          expect(c.fonte, isNotEmpty);
        }
        expect(r.map((e) => e.valor).toSet().length, r.length);
        expect(r.map((e) => e.valor), isNot(contains('R\$ 1.161,52')));
      },
    );

    test('relevância: cita o cargo e domínio oficial sobem na lista', () {
      const html = '''
<div class="result results_links results_links_deep web-result">
<a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fblog.exemplo.com%2Fx&amp;rut=1">Dicas gerais</a>
<a class="result__snippet" href="x">Concursos pagam até R\$ 9.000,00 em várias carreiras.</a></div>
<div class="result results_links results_links_deep web-result">
<a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fwww.trt2.jus.br%2Ftabela&amp;rut=2">Tabela de remuneração</a>
<a class="result__snippet" href="x">Técnico Judiciário: vencimento R\$ 12.200,00.</a></div>
<div class="result results_links results_links_deep result--ad">
<a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fduckduckgo.com%2Fy.js%3Fad_domain%3Dx&amp;rut=3">Anúncio</a>
<a class="result__snippet" href="x">Cursos com R\$ 5.000,00 de desconto.</a></div>''';
      final r = BuscaOnlineEdital.interpretarSalarios(
        html,
        cargo: 'Técnico Judiciário',
      );
      expect(r.map((e) => e.valor), ['R\$ 12.200,00', 'R\$ 9.000,00']);
      expect(r.first.oficial, isTrue);
      expect(r.first.fonte, 'www.trt2.jus.br');
      expect(r.last.oficial, isFalse);
    });

    test('sem resultados devolve lista vazia', () {
      expect(BuscaOnlineEdital.interpretarSalarios('<html></html>'), isEmpty);
    });
  });
}
