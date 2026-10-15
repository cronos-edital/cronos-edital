// Parsers leves para o buscador de editais: HTTP simples + parse de HTML,
// sem navegador headless. Separado do bin/ para poder testar com fixtures
// de HTML reais, sem bater na rede durante `dart test`.
library;

import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

const userAgentBuscador =
    'Mozilla/5.0 (compatible; CronosEditaisBot/1.0; '
    '+https://cronos-edital.vercel.app)';

/// Um edital candidato encontrado numa fonte pública, ainda não revisado.
class CandidatoEdital {
  const CandidatoEdital({
    required this.titulo,
    required this.link,
    this.resumo = '',
    this.publicadoEm = '',
  });

  final String titulo;
  final String link;
  final String resumo;
  final String publicadoEm;
}

Future<Document> buscarHtml(
  http.Client client,
  String url, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  // Uma tentativa extra e barata: "Connection closed" costuma ser blip de
  // rede/keep-alive, não motivo pra descartar a fonte inteira do dia.
  for (var tentativa = 1; tentativa <= 2; tentativa++) {
    try {
      final resposta = await client
          .get(Uri.parse(url), headers: {'User-Agent': userAgentBuscador})
          .timeout(timeout);
      if (resposta.statusCode != 200) {
        throw HttpException('status ${resposta.statusCode} em $url');
      }
      return html_parser.parse(resposta.body);
    } on Object {
      if (tentativa == 2) rethrow;
    }
  }
  throw StateError('inalcançável');
}

String textoLimpo(Element? el) =>
    (el?.text ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

String resolverLink(String base, String href) {
  if (href.startsWith('http')) return href;
  return Uri.parse(base).resolve(href).toString();
}

/// PCI Concursos: listagem estática, um `.ca` por concurso aberto. Título
/// e link vêm do `<a>`, cargo/salário de `.cd`, data de abertura de `.ce`.
List<CandidatoEdital> extrairPciConcursos(Document doc, {String base = ''}) {
  final itens = doc.querySelectorAll('.ca');
  final candidatos = <CandidatoEdital>[];
  for (final item in itens) {
    final link = item.querySelector('a');
    if (link == null) continue;
    final href = link.attributes['href'];
    if (href == null || href.isEmpty) continue;
    candidatos.add(
      CandidatoEdital(
        titulo: textoLimpo(link),
        link: resolverLink(base, href),
        resumo: textoLimpo(item.querySelector('.cd')),
        publicadoEm: textoLimpo(item.querySelector('.ce span')),
      ),
    );
  }
  return candidatos;
}

/// Folha Dirigida (hoje hospedada em folha.qconcursos.com): página de
/// notícias "Concursos Abertos" renderizada no servidor. Links de artigo
/// seguem o padrão `/n/<slug>`.
List<CandidatoEdital> extrairFolhaDirigida(
  Document doc, {
  String base = 'https://folha.qconcursos.com',
}) {
  final links = doc.querySelectorAll('article a[href^="/n/"]');
  final vistos = <String>{};
  final candidatos = <CandidatoEdital>[];
  for (final link in links) {
    final href = link.attributes['href'];
    final titulo = textoLimpo(link);
    if (href == null || titulo.isEmpty) continue;
    final urlCompleta = resolverLink(base, href);
    if (!vistos.add(urlCompleta)) continue;
    candidatos.add(CandidatoEdital(titulo: titulo, link: urlCompleta));
  }
  return candidatos;
}

/// Blog do Gran Cursos: notícias de editais ("SAIU!", "retificado",
/// "inscrições abertas"), mais estruturado que a página de cursos deles.
List<CandidatoEdital> extrairGranCursos(
  Document doc, {
  String base = 'https://blog.grancursosonline.com.br/',
}) {
  final links = doc.querySelectorAll('article a, h2 a, h3 a');
  final vistos = <String>{};
  final candidatos = <CandidatoEdital>[];
  for (final link in links) {
    final href = link.attributes['href'];
    final titulo = textoLimpo(link);
    if (href == null || titulo.isEmpty) continue;
    // Filtra links de menu/categoria sem relação com um edital específico.
    if (!titulo.toLowerCase().contains('concurso')) continue;
    final urlCompleta = resolverLink(base, href);
    if (!vistos.add(urlCompleta)) continue;
    candidatos.add(CandidatoEdital(titulo: titulo, link: urlCompleta));
  }
  return candidatos;
}

/// Diário Oficial da União: a busca oficial (in.gov.br) é uma SPA que só
/// renderiza o primeiro resultado no HTML estático sem JavaScript; o
/// restante da lista é carregado via chamada que este buscador, de
/// propósito, não replica (manter leve, sem headless browser).
List<CandidatoEdital> extrairDiarioOficial(
  Document doc, {
  String base = 'https://www.in.gov.br',
}) {
  final resultado = doc.querySelector('.resultado');
  if (resultado == null) return const [];
  final link = resultado.querySelector('.title-marker a');
  final href = link?.attributes['href'];
  if (link == null || href == null) return const [];
  return [
    CandidatoEdital(
      titulo: textoLimpo(link),
      link: resolverLink(base, href),
      resumo: textoLimpo(resultado.querySelector('.abstract-marker')),
      publicadoEm: textoLimpo(
        resultado.querySelector('.publication-info-marker'),
      ),
    ),
  ];
}

/// Termos de busca rotativos para a seção do Diário Oficial: variar o
/// termo a cada execução é a forma leve (sem navegador) de cobrir mais
/// editais ao longo do dia, já que só o primeiro resultado vem no HTML
/// estático.
const termosDiarioOficial = <String>[
  'edital de abertura concurso público',
  'concurso público retificação edital',
  'concurso público edital de abertura vagas',
  'edital concurso público nível superior',
];

String urlBuscaDiarioOficial(String termo) =>
    'https://www.in.gov.br/consulta/-/buscar/dou'
    '?q=${Uri.encodeQueryComponent(termo)}'
    '&s=todos&exactDate=personalizado&sortType=0';

/// Extrai cargo e salário do `resumo` bruto do PCI Concursos, que vem com
/// vagas+salário+cargo+escolaridade concatenados sem espaço (ex.: "15 vagas
/// até R$ 35.874,14Juiz SubstitutoSuperior"). Sem isso, o catálogo Premium
/// não tinha cargo/salário nenhum -- o repositório antigo de terceiros
/// tinha esses campos prontos, o nosso buscador não.
///
/// Retorna campos vazios quando o formato não casa (outras fontes não têm
/// esse padrão, ou o HTML mudou).
({String cargo, String salario}) extrairCargoSalario(String resumo) {
  final match = RegExp(
    r'R\$\s*([\d.,]+)(.*?)'
    r'((?:Fundamental|Médio|Técnico|Superior)'
    r'(?:\s*/\s*(?:Fundamental|Médio|Técnico|Superior))*)\s*$',
  ).firstMatch(resumo);
  if (match == null) return (cargo: '', salario: '');
  return (cargo: match.group(2)!.trim(), salario: match.group(1)!.trim());
}
