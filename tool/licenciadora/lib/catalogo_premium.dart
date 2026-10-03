import 'dart:convert';
import 'dart:io';

/// Host e caminho oficiais de distribuição dos editais premium.
///
/// O painel não hospeda os editais: ele os repassa do repositório oficial,
/// então a origem continua sendo a única fonte de verdade.
const String kHostOrigemPremium = 'raw.githubusercontent.com';
const String kCaminhoOrigemPremium = '/michel-softwares/Editais-Premium/main/';

/// Extensões servidas pelo proxy de editais.
const Set<String> kExtensoesEditais = {'.json', '.png', '.jpg', '.jpeg'};

/// Converte um caminho pedido ao painel no caminho relativo na origem.
///
/// Aceita somente caminho relativo sem travessia de diretório e sem
/// URL absoluta. Devolve o par (caminho, extensão) para escolha de
/// `Content-Type`.
({String caminho, String extensao}) catalogoPremiumCaminhoSeguro(
  String caminho,
) {
  final valor = Uri.decodeFull(caminho.trim());
  if (valor.isEmpty) {
    throw const FormatException('Caminho de edital vazio.');
  }
  final uri = Uri.tryParse(valor);
  if (uri != null && uri.scheme.isNotEmpty) {
    throw const FormatException('Origem do edital premium não permitida.');
  }
  if (valor.startsWith('/') || valor.startsWith('//')) {
    throw const FormatException('Origem do edital premium não permitida.');
  }
  final segmentos = valor.split('/');
  if (segmentos.any(
    (segmento) => segmento.isEmpty || segmento == '.' || segmento == '..',
  )) {
    throw const FormatException('Caminho de edital premium inválido.');
  }
  final extensao = '.${segmentos.last.split('.').last.toLowerCase()}';
  if (!kExtensoesEditais.contains(extensao)) {
    throw const FormatException('Extensão de edital premium não permitida.');
  }
  return (caminho: segmentos.join('/'), extensao: extensao);
}

/// URL do arquivo no repositório oficial de distribuição.
Uri catalogoPremiumUriOrigem(String caminho) {
  final seguro = catalogoPremiumCaminhoSeguro(caminho);
  return Uri(
    scheme: 'https',
    host: kHostOrigemPremium,
    pathSegments: [
      'michel-softwares',
      'Editais-Premium',
      'main',
      ...seguro.caminho.split('/'),
    ],
  );
}

/// `Content-Type` para um arquivo de edital.
String catalogoPremiumContentType(String extensao) => switch (extensao) {
  '.json' => 'application/json; charset=utf-8',
  '.png' => 'image/png',
  '.jpg' || '.jpeg' => 'image/jpeg',
  _ => 'application/octet-stream',
};

/// Resumo para exibição na interface, sem resíduos do catálogo legado.
Map<String, Object?> catalogoPremiumResumo(Map<String, dynamic> edital) {
  final id = (edital['id'] ?? '').toString().trim();
  final titulo = _campoLimpo(edital, 'titulo');
  final orgao = _campoLimpo(edital, 'orgao');
  final descricao = (edital['descricao'] ?? '').toString().trim();
  final pasta = _nomeDaPasta(edital['arquivo']);

  // O catálogo legado perde `titulo`, `orgao` e `ano` em parte dos itens, mas
  // preserva `descricao` e o nome da pasta. Derivamos o que falta a partir
  // desses dois campos, sem inventar banca.
  final orgaoDerivado = orgao.isNotEmpty ? orgao : _orgaoDaDescricao(descricao);
  final tituloDerivado = titulo.isNotEmpty
      ? titulo
      : (pasta.isNotEmpty
            ? pasta
            : (orgaoDerivado.isNotEmpty ? orgaoDerivado : id));
  final anoDerivado =
      _anoDaDescricao(descricao) ?? (edital['ano'] ?? '').toString().trim();

  return {
    'id': id,
    'titulo': tituloDerivado,
    'cargo': _campoLimpo(edital, 'cargo'),
    'orgao': orgaoDerivado,
    'banca': _campoLimpo(edital, 'banca'),
    'ano': anoDerivado,
    'imagem': _imagemDoEdital(edital['imagem']),
  };
}

/// Caminho da imagem, relativo à raiz do painel, que encaminha para a origem.
String _imagemDoEdital(Object? imagem) {
  final valor = (imagem ?? '').toString().trim();
  if (valor.isEmpty) return '';
  return '/$valor';
}

String _campoLimpo(Map<String, dynamic> edital, String campo) {
  final valor = (edital[campo] ?? '').toString().trim();
  if (valor.contains('FICHA INFORMATIVA')) return '';
  if (valor.contains('====')) return '';
  if (valor.toLowerCase() == 'a definir') return '';
  return valor;
}

/// Nome da pasta que guarda o edital, já decodificado.
String _nomeDaPasta(Object? arquivo) {
  final valor = (arquivo ?? '').toString().trim();
  if (valor.isEmpty) return '';
  final segmentos = _decodificarPercent(valor).split('/');
  if (segmentos.length < 2) return '';
  final pasta = segmentos[segmentos.length - 2].trim();
  return _campoLimpo({'pasta': pasta}, 'pasta');
}

/// Decodifica sequências `%XX` sem falhar em acento já literal.
///
/// `Uri.decodeFull` rejeita o caminho inteiro quando encontra um caractere não
/// ASCII ao lado de sequências válidas, o que acontece com editais escritos
/// à mão. Decodificar sequência por sequência preserva o resto do texto.
String _decodificarPercent(String valor) {
  if (!valor.contains('%')) return valor;
  final bytes = <int>[];
  for (var indice = 0; indice < valor.length; indice++) {
    final caractere = valor[indice];
    if (caractere == '%' && indice + 2 < valor.length) {
      final hexadecimal = valor.substring(indice + 1, indice + 3);
      final byte = int.tryParse(hexadecimal, radix: 16);
      if (byte != null) {
        bytes.add(byte);
        indice += 2;
        continue;
      }
    }
    bytes.addAll(utf8.encode(caractere));
  }
  return utf8.decode(bytes);
}

/// Órgão da linha `ÓRGÃO - EDITAL ...` da descrição.
String _orgaoDaDescricao(String descricao) {
  if (descricao.isEmpty) return '';
  final separador = RegExp(
    r'\s+-\s+EDITAL',
    caseSensitive: false,
  ).firstMatch(descricao);
  if (separador == null || separador.start == 0) return '';
  return descricao.substring(0, separador.start).trim();
}

/// Ano do edital na descrição, quando presente.
String? _anoDaDescricao(String descricao) {
  if (descricao.isEmpty) return null;
  final separador = RegExp(
    r'\s+-\s+EDITAL',
    caseSensitive: false,
  ).firstMatch(descricao);
  if (separador == null) return null;
  final ano = RegExp(
    r'(19|20)\d{2}',
  ).firstMatch(descricao.substring(separador.end));
  return ano?.group(0);
}

/// Valida o envelope publicado e devolve o payload de editais.
///
/// Aceita tanto o envelope assinado (`version`/`payload`/`signature`) quanto o
/// formato legado, sem reescrever nenhum campo: reescrever quebraria a
/// assinatura.
Map<String, dynamic> catalogoPremiumPayload(dynamic catalogo) {
  if (catalogo is! Map) {
    throw const FormatException('Catálogo premium inválido.');
  }
  final raiz = Map<String, dynamic>.from(catalogo);
  final payload = raiz['payload'] is Map
      ? Map<String, dynamic>.from(raiz['payload'] as Map)
      : raiz;
  final editais = payload['editais'];
  if (editais is! List || editais.isEmpty) {
    throw const FormatException('Catálogo premium sem editais.');
  }
  if (editais.length > 500) {
    throw const FormatException('Catálogo premium contém editais demais.');
  }
  return payload;
}

/// Catálogo legível para o app, preservando o envelope original.
Map<String, dynamic> catalogoPremiumParaAplicativo(dynamic catalogo) {
  catalogoPremiumPayload(catalogo);
  return catalogo is Map
      ? Map<String, dynamic>.from(catalogo)
      : <String, dynamic>{};
}

/// Lê o catálogo da origem oficial.
Future<Map<String, dynamic>> catalogoPremiumBuscar(
  Uri origem, {
  Future<String> Function(Uri uri)? ler,
}) async {
  final valor = await (ler ?? _httpGet)(origem);
  try {
    final decodificado = jsonDecode(valor);
    if (decodificado is! Map) {
      throw const FormatException('Catálogo premium inválido.');
    }
    return Map<String, dynamic>.from(decodificado);
  } on FormatException {
    rethrow;
  }
}

Future<String> _httpGet(Uri uri) async {
  final cliente = HttpClient();
  try {
    final requisicao = await cliente
        .getUrl(uri)
        .timeout(const Duration(seconds: 15));
    final resposta = await requisicao.close().timeout(
      const Duration(seconds: 15),
    );
    if (resposta.statusCode != 200) {
      throw StateError('Origem do catálogo respondeu ${resposta.statusCode}.');
    }
    return await utf8.decoder.bind(resposta).join();
  } finally {
    cliente.close(force: true);
  }
}
