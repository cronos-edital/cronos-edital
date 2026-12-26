import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Candidato a ícone do órgão, vindo da Wikipédia (brasão/logo da página).
class LogoCandidato {
  final String titulo;
  final Uri url;
  const LogoCandidato(this.titulo, this.url);
}

/// Trecho de resultado de busca que cita um valor em reais.
class SalarioCandidato {
  final String valor; // ex.: "R$ 16.040,88"
  final String contexto;
  const SalarioCandidato(this.valor, this.contexto);
}

/// Busca ícone do órgão e valor do cargo na Internet. É o ÚNICO ponto do app
/// que usa rede: só roda quando o usuário toca em "Buscar", e envia apenas o
/// texto do nome do órgão/cargo. O resultado é sempre sugestão: o usuário
/// escolhe e pode editar antes de salvar.
class BuscaOnlineEdital {
  static const tamanhoMaximoLogo = 300 * 1024;
  static const _agente =
      'CronosEdital/1.0 (app de estudos para concursos; busca de icone sob demanda)';
  static const _timeout = Duration(seconds: 15);

  final http.Client _cliente;
  BuscaOnlineEdital({http.Client? cliente})
    : _cliente = cliente ?? http.Client();

  Map<String, String> get _cabecalhos => const {'User-Agent': _agente};

  Future<List<LogoCandidato>> buscarLogos(String orgao) async {
    final termo = orgao.trim();
    if (termo.length < 3) return const [];
    final uri = Uri.https('pt.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': termo,
      'gsrlimit': '8',
      'prop': 'pageimages',
      'piprop': 'thumbnail',
      'pithumbsize': '256',
      'format': 'json',
    });
    final resp = await _cliente
        .get(uri, headers: _cabecalhos)
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw http.ClientException('Wikipédia respondeu ${resp.statusCode}', uri);
    }
    return interpretarLogos(utf8.decode(resp.bodyBytes));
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

  /// Baixa a imagem e devolve como data URI (formato que o app já usa em
  /// `logoBase64`). Recusa o que não for imagem ou for grande demais.
  Future<String> baixarLogoComoDataUri(Uri url) async {
    if (url.scheme != 'https') {
      throw const FormatException('Só https é aceito.');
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

  Future<List<SalarioCandidato>> buscarSalarios(
    String orgao,
    String cargo,
  ) async {
    final consulta = 'salário ${cargo.trim()} ${orgao.trim()} edital'
        .replaceAll(RegExp(r'\s+'), ' ');
    final uri = Uri.https('html.duckduckgo.com', '/html/', {'q': consulta});
    final resp = await _cliente
        .get(uri, headers: _cabecalhos)
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw http.ClientException('Busca respondeu ${resp.statusCode}', uri);
    }
    return interpretarSalarios(
      utf8.decode(resp.bodyBytes, allowMalformed: true),
    );
  }

  static final _valor = RegExp(r'R\$\s?\d{1,3}(?:\.\d{3})*(?:,\d{2})?');

  /// Pega os trechos de resultado que citam valores em reais. Sem duplicar.
  static List<SalarioCandidato> interpretarSalarios(String html) {
    final trechos = RegExp(
      r'class="result__snippet"[^>]*>(.*?)</a>',
      dotAll: true,
    ).allMatches(html).map((m) => _limpar(m.group(1)!)).toList();
    final vistos = <String>{};
    final saida = <SalarioCandidato>[];
    for (final t in trechos) {
      for (final m in _valor.allMatches(t)) {
        final v = m.group(0)!.replaceAll(RegExp(r'\s'), ' ');
        if (!vistos.add(v)) continue;
        saida.add(SalarioCandidato(v, t));
        if (saida.length >= 8) return saida;
      }
    }
    return saida;
  }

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
