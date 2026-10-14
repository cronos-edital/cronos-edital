import 'package:ferramenta_gerar_licenca/buscador_editais.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:test/test.dart';

void main() {
  group('extrairPciConcursos', () {
    test('lê título, link, cargo/salário e data de cada item', () {
      final doc = html_parser.parse('''
        <div class="ca">
          <a href="https://www.pciconcursos.com.br/noticias/agsus" title="AgSUS">AgSUS - Agência Brasileira</a>
          <div class="cd">Cadastro de reserva até R\$ 8.800,00<br><span>Psicólogo</span></div>
          <div class="ce"><span>16/10/2026</span></div>
        </div>
        <div class="ca">
          <a href="/noticias/sem-protocolo" title="Sem protocolo">Prefeitura X</a>
          <div class="cd">Vagas diversas</div>
          <div class="ce"><span>15/10/2026</span></div>
        </div>
      ''');

      final candidatos = extrairPciConcursos(
        doc,
        base: 'https://www.pciconcursos.com.br/concursos/',
      );

      expect(candidatos, hasLength(2));
      expect(candidatos.first.titulo, 'AgSUS - Agência Brasileira');
      expect(
        candidatos.first.link,
        'https://www.pciconcursos.com.br/noticias/agsus',
      );
      expect(candidatos.first.resumo, contains('Psicólogo'));
      expect(candidatos.first.publicadoEm, '16/10/2026');
      // Link relativo (sem domínio) deve ser resolvido contra a base.
      expect(
        candidatos.last.link,
        'https://www.pciconcursos.com.br/noticias/sem-protocolo',
      );
    });

    test('ignora itens sem link', () {
      final doc = html_parser.parse(
        '<div class="ca"><div class="cd">sem link, sem âncora</div></div>',
      );

      expect(extrairPciConcursos(doc), isEmpty);
    });
  });

  group('extrairFolhaDirigida', () {
    test('lê só links de notícia /n/ dentro de <article>, sem duplicar', () {
      final doc = html_parser.parse('''
        <article>
          <a title="x" href="/n/concurso-trt8">Concurso TRT8: salários</a>
        </article>
        <article>
          <a title="x" href="/n/concurso-trt8">Concurso TRT8: salários</a>
        </article>
        <nav><a href="/n/outra-categoria">Menu lateral</a></nav>
      ''');

      final candidatos = extrairFolhaDirigida(doc);

      expect(candidatos, hasLength(1));
      expect(candidatos.single.titulo, 'Concurso TRT8: salários');
      expect(
        candidatos.single.link,
        'https://folha.qconcursos.com/n/concurso-trt8',
      );
    });
  });

  group('extrairGranCursos', () {
    test('mantém só títulos com "concurso" e deduplica por link', () {
      final doc = html_parser.parse('''
        <article><a href="/concurso-cgu/">Concurso CGU 2026: inscrições abertas!</a></article>
        <h2><a href="/concurso-cgu/">Concurso CGU 2026: inscrições abertas!</a></h2>
        <h3><a href="/sobre-nos/">Sobre a empresa</a></h3>
      ''');

      final candidatos = extrairGranCursos(doc);

      expect(candidatos, hasLength(1));
      expect(
        candidatos.single.link,
        'https://blog.grancursosonline.com.br/concurso-cgu/',
      );
    });
  });

  group('extrairDiarioOficial', () {
    test('lê título, link, resumo e data do único resultado renderizado', () {
      final doc = html_parser.parse('''
        <div class="resultado">
          <ol class="dou-hierarquia breadcrumb">
            <li class="breadcrumb-item publication-info-marker">Edição Nº 193-C de 13/10/2026 - Pág. 5</li>
          </ol>
          <h5 class="title-marker">
            <a href="/web/dou/-/portaria-738043075">Portaria SPU/MGI Nº 6.906</a>
          </h5>
          <p class="abstract-marker">Resumo da portaria publicada.</p>
        </div>
      ''');

      final candidatos = extrairDiarioOficial(doc);

      expect(candidatos, hasLength(1));
      expect(candidatos.single.titulo, 'Portaria SPU/MGI Nº 6.906');
      expect(
        candidatos.single.link,
        'https://www.in.gov.br/web/dou/-/portaria-738043075',
      );
      expect(candidatos.single.resumo, 'Resumo da portaria publicada.');
      expect(candidatos.single.publicadoEm, contains('13/10/2026'));
    });

    test('retorna lista vazia quando a busca não acha nada', () {
      final doc = html_parser.parse('<div class="sem-resultados"></div>');

      expect(extrairDiarioOficial(doc), isEmpty);
    });
  });

  test('termosDiarioOficial não está vazio e gera URLs válidas', () {
    expect(termosDiarioOficial, isNotEmpty);
    for (final termo in termosDiarioOficial) {
      final url = Uri.parse(urlBuscaDiarioOficial(termo));
      expect(url.host, 'www.in.gov.br');
      expect(url.queryParameters['q'], termo);
    }
  });
}
