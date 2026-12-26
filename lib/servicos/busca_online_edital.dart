import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Candidato a ícone do órgão (logo ou brasão).
class LogoCandidato {
  final String titulo;
  final Uri url;

  /// "Wikidata" (logo/brasão cadastrado) ou "Wikipédia" (imagem da página).
  final String fonte;
  const LogoCandidato(this.titulo, this.url, {this.fonte = 'Wikipédia'});
}

/// Valor em reais encontrado em um resultado de busca.
class SalarioCandidato {
  final String valor; // ex.: "R$ 16.040,88"
  final String contexto;
  final String titulo;

  /// Domínio do resultado (ex.: "ww2.trt2.jus.br").
  final String fonte;

  /// Domínio governamental/oficial (.gov.br, .jus.br, .leg.br, .mp.br...).
  final bool oficial;
  const SalarioCandidato(
    this.valor,
    this.contexto, {
    this.titulo = '',
    this.fonte = '',
    this.oficial = false,
  });
}

/// Busca ícone do órgão e valor do cargo na Internet. É o ÚNICO ponto do app
/// que usa rede: só roda quando o usuário toca em "Buscar", e envia apenas o
/// texto do nome do órgão/cargo. O resultado é sempre sugestão: o usuário
/// escolhe e pode editar antes de salvar.
class BuscaOnlineEdital {
  static const tamanhoMaximoLogo = 300 * 1024;
  static const maxLogos = 8;
  static const maxSalarios = 8;
  static const salarioMinimo = 1500.0;
  static const salarioMaximo = 80000.0;
  static const _agente =
      'CronosEdital/1.0 (app de estudos para concursos; busca de icone sob demanda)';
  static const _timeout = Duration(seconds: 15);

  final http.Client _cliente;
  BuscaOnlineEdital({http.Client? cliente})
    : _cliente = cliente ?? http.Client();

  /// Cabeçalhos também usados ao exibir as miniaturas (a Wikimedia exige User-Agent).
  static const cabecalhosImagem = {'User-Agent': _agente};

  Map<String, String> get _cabecalhos => cabecalhosImagem;

  Future<String> _texto(Uri uri) async {
    final resp = await _cliente
        .get(uri, headers: _cabecalhos)
        .timeout(_timeout);
    if (resp.statusCode == 429) {
      throw http.ClientException(
        'Muitas consultas seguidas. Tente de novo em instantes.',
        uri,
      );
    }
    if (resp.statusCode != 200) {
      throw http.ClientException(
        '${uri.host} respondeu ${resp.statusCode}',
        uri,
      );
    }
    return utf8.decode(resp.bodyBytes, allowMalformed: true);
  }

  // ---------------------------------------------------------------- ícones

  /// Logos do Wikidata primeiro (são logos/brasões de verdade) e imagens de
  /// páginas da Wikipédia como reserva. Se uma fonte falha, usa a outra.
  Future<List<LogoCandidato>> buscarLogos(String orgao) async {
    final termo = orgao.trim();
    if (termo.length < 3) return const [];
    final todos = <LogoCandidato>[];
    Object? erro;
    for (final busca in <Future<List<LogoCandidato>> Function(String)>[
      _logosWikidata,
      _logosWikipedia,
    ]) {
      try {
        todos.addAll(await busca(termo));
      } catch (e) {
        erro = e;
      }
    }
    final vistos = <String>{};
    final unicos = [
      for (final c in todos)
        if (vistos.add(c.url.toString())) c,
    ];
    if (unicos.isEmpty && erro != null) throw erro;
    return unicos.take(maxLogos).toList();
  }

  Future<List<LogoCandidato>> _logosWikidata(String termo) async {
    final achados = await _texto(
      Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'wbsearchentities',
        'search': termo,
        'language': 'pt',
        'uselang': 'pt',
        'limit': '6',
        'format': 'json',
      }),
    );
    final ids = interpretarBuscaWikidata(achados);
    if (ids.isEmpty) return const [];
    final entidades = await _texto(
      Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'wbgetentities',
        'ids': ids.join('|'),
        'props': 'claims|labels',
        'languages': 'pt',
        'format': 'json',
      }),
    );
    return interpretarLogosWikidata(entidades, ids);
  }

  /// IDs (Q...) dos resultados da busca de entidades, na ordem de relevância.
  static List<String> interpretarBuscaWikidata(String json) {
    final dados = jsonDecode(json);
    if (dados is! Map || dados['search'] is! List) return const [];
    return [
      for (final r in dados['search'] as List)
        if (r is Map && r['id'] is String) r['id'] as String,
    ];
  }

  /// Logo (P154) ou, na falta dele, brasão (P94) de cada entidade, mantendo a
  /// ordem de [ids].
  static List<LogoCandidato> interpretarLogosWikidata(
    String json,
    List<String> ids,
  ) {
    final dados = jsonDecode(json);
    final entidades = dados is Map ? dados['entities'] : null;
    if (entidades is! Map) return const [];
    final saida = <LogoCandidato>[];
    for (final id in ids) {
      final e = entidades[id];
      if (e is! Map) continue;
      final claims = e['claims'];
      if (claims is! Map) continue;
      final rotulos = e['labels'];
      final pt = rotulos is Map ? rotulos['pt'] : null;
      final titulo = pt is Map && pt['value'] is String
          ? pt['value'] as String
          : id;
      String? arquivo;
      for (final prop in const ['P154', 'P94']) {
        final lista = claims[prop];
        if (lista is! List) continue;
        for (final c in lista) {
          arquivo = _valorString(c);
          if (arquivo != null) break;
        }
        if (arquivo != null) break;
      }
      if (arquivo == null) continue;
      saida.add(
        LogoCandidato(
          titulo,
          Uri.https(
            'commons.wikimedia.org',
            '/wiki/Special:FilePath/$arquivo',
            {'width': '256'},
          ),
          fonte: 'Wikidata',
        ),
      );
    }
    return saida;
  }

  static String? _valorString(Object? claim) {
    if (claim is! Map) return null;
    final snak = claim['mainsnak'];
    final dv = snak is Map ? snak['datavalue'] : null;
    final v = dv is Map ? dv['value'] : null;
    return v is String && v.isNotEmpty ? v : null;
  }

  Future<List<LogoCandidato>> _logosWikipedia(String termo) async {
    final corpo = await _texto(
      Uri.https('pt.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'generator': 'search',
        'gsrsearch': termo,
        'gsrlimit': '6',
        'prop': 'pageimages',
        'piprop': 'thumbnail',
        'pithumbsize': '256',
        'format': 'json',
      }),
    );
    return interpretarLogos(corpo);
  }

  /// Extrai candidatos (com imagem) da resposta da API, na ordem de relevância.
  static List<LogoCandidato> interpretarLogos(String json) {
    final dados = jsonDecode(json);
    if (dados is! Map) return const [];
    final consulta = dados['query'];
    final paginas = consulta is Map ? consulta['pages'] : null;
    if (paginas is! Map) return const [];
    final itens = <(int, LogoCandidato)>[];
    for (final p in paginas.values) {
      if (p is! Map) continue;
      final miniatura = p['thumbnail'];
      final src = miniatura is Map ? miniatura['source'] : null;
      final titulo = p['title'];
      if (src is! String || titulo is! String) continue;
      final url = Uri.tryParse(src);
      if (url == null || url.scheme != 'https') continue;
      itens.add((
        p['index'] is int ? p['index'] as int : 999,
        LogoCandidato(titulo, url),
      ));
    }
    itens.sort((a, b) => a.$1.compareTo(b.$1));
    return itens.map((e) => e.$2).toList();
  }

  /// Só imagens hospedadas pela Wikimedia são baixadas.
  static bool hostPermitido(Uri url) =>
      url.scheme == 'https' &&
      (url.host == 'wikimedia.org' || url.host.endsWith('.wikimedia.org'));

  /// Baixa a imagem e devolve como data URI (formato que o app já usa em
  /// `logoBase64`). Recusa o que não for imagem ou for grande demais.
  Future<String> baixarLogoComoDataUri(Uri url) async {
    if (!hostPermitido(url)) {
      throw const FormatException('Origem da imagem não permitida.');
    }
    final resp = await _cliente
        .get(url, headers: _cabecalhos)
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw http.ClientException('Imagem respondeu ${resp.statusCode}', url);
    }
    final Uint8List bytes = resp.bodyBytes;
    if (bytes.length > tamanhoMaximoLogo) {
      throw const FormatException('Imagem grande demais (máx. 300 KB).');
    }
    final tipo = _tipoImagem(bytes);
    if (tipo == null) {
      throw const FormatException('O arquivo não é PNG, JPEG ou WebP.');
    }
    return 'data:$tipo;base64,${base64Encode(bytes)}';
  }

  static String? _tipoImagem(Uint8List b) {
    if (b.length > 8 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47) {
      return 'image/png';
    }
    if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (b.length > 12 &&
        utf8.decode(b.sublist(0, 4), allowMalformed: true) == 'RIFF' &&
        utf8.decode(b.sublist(8, 12), allowMalformed: true) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }

  // ---------------------------------------------------------------- valores

  Future<List<SalarioCandidato>> buscarSalarios(
    String orgao,
    String cargo,
  ) async {
    final consulta = 'salário ${cargo.trim()} ${orgao.trim()} edital'
        .replaceAll(RegExp(r'\s+'), ' ');
    final html = await _texto(
      Uri.https('html.duckduckgo.com', '/html/', {'q': consulta}),
    );
    return interpretarSalarios(html, cargo: cargo);
  }

  static final _valor = RegExp(r'R\$\s?\d{1,3}(?:\.\d{3})*(?:,\d{2})?');
  static final _oficial = RegExp(r'\.(gov|jus|leg|mp|def)\.br$');

  /// "R$ 16.040,88" -> 16040.88; null se não for número válido.
  static double? valorNumerico(String valor) {
    final limpo = valor
        .replaceAll(RegExp(r'[^\d,.]'), '')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    return double.tryParse(limpo);
  }

  static const _palavrasVazias = {
    'de',
    'da',
    'do',
    'das',
    'dos',
    'e',
    'em',
    'para',
  };

  /// Resultados com valor em reais: ignora anúncios, descarta valores fora de
  /// uma faixa plausível de remuneração e ordena por relevância (cita o cargo,
  /// domínio oficial). Sem valores repetidos.
  static List<SalarioCandidato> interpretarSalarios(
    String html, {
    String cargo = '',
  }) {
    final palavras = _normalizar(
      cargo,
    ).split(' ').where((p) => p.length > 2 && !_palavrasVazias.contains(p));
    final blocos = html.split(RegExp(r'<div class="[^"]*result results_links'));
    final pontuados = <(int, int, SalarioCandidato)>[];
    final vistos = <String>{};
    var ordem = 0;
    for (final bloco in blocos.skip(1)) {
      final titulo = RegExp(
        r'class="result__a"[^>]*href="([^"]*)"[^>]*>(.*?)</a>',
        dotAll: true,
      ).firstMatch(bloco);
      final trecho = RegExp(
        r'class="result__snippet"[^>]*>(.*?)</a>',
        dotAll: true,
      ).firstMatch(bloco);
      if (titulo == null || trecho == null) continue;
      final destino = _destino(titulo.group(1)!);
      if (destino == null) continue; // anúncio ou link inválido
      final tituloLimpo = _limpar(titulo.group(2)!);
      final contexto = _limpar(trecho.group(1)!);
      final oficial = _oficial.hasMatch(destino.host);
      final alvo = _normalizar('$tituloLimpo $contexto');
      final acertos = palavras.where(alvo.contains).length;
      for (final m in _valor.allMatches(contexto)) {
        final v = m.group(0)!.replaceAll(RegExp(r'\s+'), ' ');
        final n = valorNumerico(v);
        if (n == null || n < salarioMinimo || n > salarioMaximo) continue;
        if (!vistos.add(v)) continue;
        pontuados.add((
          acertos * 2 + (oficial ? 3 : 0),
          ordem++,
          SalarioCandidato(
            v,
            contexto,
            titulo: tituloLimpo,
            fonte: destino.host,
            oficial: oficial,
          ),
        ));
      }
    }
    pontuados.sort((a, b) {
      final c = b.$1.compareTo(a.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    return pontuados.take(maxSalarios).map((e) => e.$3).toList();
  }

  /// Destino real do link do DuckDuckGo (`uddg=`); null para anúncios.
  static Uri? _destino(String href) {
    final limpo = href.replaceAll('&amp;', '&');
    final uddg = Uri.tryParse(
      limpo.startsWith('//') ? 'https:$limpo' : limpo,
    )?.queryParameters['uddg'];
    final alvo = Uri.tryParse(uddg ?? limpo);
    if (alvo == null || alvo.host.isEmpty) return null;
    if (alvo.host.endsWith('duckduckgo.com')) return null;
    return alvo;
  }

  static String _normalizar(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áàâãä]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[íìîï]'), 'i')
      .replaceAll(RegExp('[óòôõö]'), 'o')
      .replaceAll(RegExp('[úùûü]'), 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _limpar(String s) => s
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  void fechar() => _cliente.close();
}
