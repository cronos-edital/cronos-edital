import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';

/// Valida o envelope assinado e os arquivos referenciados pelo catálogo premium.
///
/// O servidor deve publicar:
/// {"version":1,"payload":{"version":1,"editais":[...]},"signature":"..."}
/// A assinatura Ed25519 é calculada sobre o JSON canônico de [payload].
class CatalogoPremiumSecurity {
  static const int versaoSchema = 1;
  static const int tamanhoMaximoCatalogo = 2 * 1024 * 1024;
  static const int tamanhoMaximoArquivo = 100 * 1024 * 1024;
  static const int quantidadeMaximaEditais = 500;
  static const int quantidadeMaximaMateriais = 50;

  /// Materiais de apoio aceitos em um edital (#37) e as extensões de cada um.
  static const Map<String, List<String>> tiposDeMaterial = {
    'mapa_mental': ['.pdf', '.png', '.jpg', '.jpeg'],
    'audio': ['.mp3', '.m4a', '.ogg'],
  };

  /// Origem única do catálogo e dos arquivos Premium.
  static const String _hostPainel = 'api.tapiocageek.com.br';

  // Chave pública de distribuição do catálogo. A chave privada nunca deve
  // entrar no aplicativo ou no repositório.
  static const String chavePublicaBase64Url =
      'q8t-tIwyrORdIrrKbA-HN3rei2J3Bi-D_bCL4G2k7ks=';

  static final _algoritmo = Ed25519();

  static Future<Map<String, dynamic>> validarCatalogo(
    dynamic envelope, {
    int? tamanhoResposta,
    SimplePublicKey? chavePublicaTeste,
  }) async {
    // A chave de teste só pode substituir a chave fixa com asserts ativos.
    // Builds de release rejeitam a substituição mesmo se algum caller a pedir.
    var modoTeste = false;
    assert(() {
      modoTeste = true;
      return true;
    }());
    if (chavePublicaTeste != null && !modoTeste) {
      throw StateError('Chave de teste proibida em release.');
    }
    if (tamanhoResposta != null && tamanhoResposta > tamanhoMaximoCatalogo) {
      throw const FormatException(
        'O catálogo premium excede o limite permitido.',
      );
    }
    if (envelope is! Map) {
      throw const FormatException('Catálogo premium inválido.');
    }
    final raiz = Map<String, dynamic>.from(envelope);
    if (raiz['version'] != versaoSchema ||
        raiz['payload'] is! Map ||
        raiz['signature'] is! String ||
        (raiz['signature'] as String).isEmpty) {
      throw const FormatException(
        'Catálogo premium sem envelope assinado válido.',
      );
    }

    final payload = Map<String, dynamic>.from(raiz['payload'] as Map);
    if (payload['version'] != versaoSchema || payload['editais'] is! List) {
      throw const FormatException('Schema do catálogo premium inválido.');
    }
    final editais = payload['editais'] as List;
    if (editais.length > quantidadeMaximaEditais) {
      throw const FormatException('O catálogo premium contém editais demais.');
    }

    final assinatura = _decodificar(raiz['signature'] as String);
    final chave =
        chavePublicaTeste ??
        SimplePublicKey(
          _decodificar(chavePublicaBase64Url),
          type: KeyPairType.ed25519,
        );
    final valido = await _algoritmo.verify(
      utf8.encode(_canonicalJson(payload)),
      signature: Signature(assinatura, publicKey: chave),
    );
    if (!valido) {
      throw const FormatException('Assinatura do catálogo premium inválida.');
    }

    final ids = <String>{};
    for (final edital in editais) {
      _validarEdital(edital);
      if (!ids.add((edital as Map)['id'] as String)) {
        throw const FormatException('ID duplicado no catálogo premium.');
      }
    }
    return payload;
  }

  /// Valida catálogo para exibição e importação durante transição do publicador.
  static Future<Map<String, dynamic>> validarCatalogoParaListagem(
    dynamic catalogo, {
    int? tamanhoResposta,
  }) async {
    try {
      return await validarCatalogo(catalogo, tamanhoResposta: tamanhoResposta);
    } on FormatException {
      if (catalogo is! Map) rethrow;
      final legado = Map<String, dynamic>.from(catalogo);
      if (legado.containsKey('version') ||
          legado.containsKey('payload') ||
          legado.containsKey('signature')) {
        rethrow;
      }
      final editais = legado['editais'];
      if (editais is! List || editais.length > quantidadeMaximaEditais) {
        rethrow;
      }
      for (final edital in editais) {
        _validarEditalParaListagem(edital);
      }
      return legado;
    }
  }

  static void _validarEditalParaListagem(dynamic valor) {
    if (valor is! Map) {
      throw const FormatException('Schema do edital premium inválido.');
    }
    final item = Map<String, dynamic>.from(valor);
    final id = item['id'];
    final arquivo = item['arquivo'];
    if (id is! String ||
        id.trim().isEmpty ||
        arquivo is! String ||
        arquivo.trim().isEmpty) {
      throw const FormatException('Edital premium fora do schema esperado.');
    }
    if (!_origemPermitida(arquivo)) {
      throw const FormatException('Origem do arquivo premium não permitida.');
    }
  }

  static void _validarEdital(dynamic valor) {
    if (valor is! Map) {
      throw const FormatException('Schema do edital premium inválido.');
    }
    final item = Map<String, dynamic>.from(valor);
    final id = item['id'];
    final estado = item['estado'];
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Edital premium sem ID.');
    }
    if (estado == 'pendente') {
      if (item.containsKey('arquivo') ||
          item.containsKey('sha256') ||
          item.containsKey('tamanhoBytes') ||
          item.containsKey('imagem') ||
          item.containsKey('materiais')) {
        throw const FormatException('Edital pendente contém arquivo.');
      }
      return;
    }
    if (estado != 'disponivel') {
      throw const FormatException('Estado do edital premium inválido.');
    }
    final arquivo = item['arquivo'];
    final hash = item['sha256'];
    final tamanho = item['tamanhoBytes'];
    if (arquivo is! String ||
        arquivo.trim().isEmpty ||
        hash is! String ||
        !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash) ||
        tamanho is! int ||
        tamanho < 1 ||
        tamanho > tamanhoMaximoArquivo) {
      throw const FormatException('Edital premium fora do schema esperado.');
    }
    if (!_origemPermitida(arquivo)) {
      throw const FormatException('Origem do arquivo premium não permitida.');
    }
    if (item.containsKey('materiais')) _validarMateriais(item['materiais']);
  }

  /// Cada material segue as mesmas regras de integridade e origem do arquivo
  /// do edital.
  static void _validarMateriais(dynamic valor) {
    if (valor is! List || valor.length > quantidadeMaximaMateriais) {
      throw const FormatException('Lista de materiais premium inválida.');
    }
    for (final material in valor) {
      if (material is! Map) {
        throw const FormatException('Material premium inválido.');
      }
      final extensoes = tiposDeMaterial[material['tipo']];
      final titulo = material['titulo'];
      final arquivo = material['arquivo'];
      final hash = material['sha256'];
      final tamanho = material['tamanhoBytes'];
      if (extensoes == null ||
          titulo is! String ||
          titulo.trim().isEmpty ||
          arquivo is! String ||
          !extensoes.any(arquivo.trim().toLowerCase().endsWith) ||
          hash is! String ||
          !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash) ||
          tamanho is! int ||
          tamanho < 1 ||
          tamanho > tamanhoMaximoArquivo) {
        throw const FormatException(
          'Material premium fora do schema esperado.',
        );
      }
      if (!_origemPermitida(arquivo)) {
        throw const FormatException(
          'Origem do material premium não permitida.',
        );
      }
    }
  }

  /// A instalação exige envelope assinado; catálogo legado só pode ser listado.
  /// Revalida o envelope inclusive quando ele veio do cache local.
  static Future<Map<String, dynamic>> validarItemParaInstalacao(
    dynamic envelope, {
    required String id,
    SimplePublicKey? chavePublicaTeste,
  }) async {
    final catalogo = await validarCatalogo(
      envelope,
      chavePublicaTeste: chavePublicaTeste,
    );
    final editais = catalogo['editais'] as List;
    final correspondentes = editais.where(
      (edital) => edital is Map && edital['id'] == id,
    );
    if (correspondentes.length != 1) {
      throw const FormatException(
        'Edital não encontrado no catálogo assinado.',
      );
    }
    final item = Map<String, dynamic>.from(correspondentes.single as Map);
    if (item['estado'] != 'disponivel') {
      throw const FormatException('Edital premium ainda não disponível.');
    }
    return item;
  }

  static Future<Map<String, dynamic>> validarArquivoDoCatalogo(
    dynamic envelope, {
    required String id,
    required Uint8List bytes,
    SimplePublicKey? chavePublicaTeste,
  }) async {
    final edital = await validarItemParaInstalacao(
      envelope,
      id: id,
      chavePublicaTeste: chavePublicaTeste,
    );
    await validarArquivo(
      bytes,
      sha256Esperado: edital['sha256'] as String,
      tamanhoEsperado: edital['tamanhoBytes'] as int,
    );
    final dados = jsonDecode(utf8.decode(bytes));
    if (dados is! Map<String, dynamic>) {
      throw const FormatException('Schema do arquivo premium inválido.');
    }
    return dados;
  }

  static Future<void> validarArquivo(
    Uint8List bytes, {
    required String sha256Esperado,
    required int tamanhoEsperado,
  }) async {
    if (bytes.length != tamanhoEsperado ||
        bytes.length > tamanhoMaximoArquivo) {
      throw const FormatException(
        'Tamanho do arquivo premium divergente ou excedido.',
      );
    }
    final hash = sha256.convert(bytes).toString().toLowerCase();
    if (hash != sha256Esperado.toLowerCase()) {
      throw const FormatException(
        'Hash SHA-256 do arquivo premium divergente.',
      );
    }
  }

  /// Limpa os campos residuais que o catálogo legado carrega.
  ///
  /// Dez editais publicados chegam com `titulo` e `orgao` vazios, `banca`
  /// preenchida com a linha decorativa de `=` e `cargo` com o rótulo da ficha
  /// informativa: o publicizador não casou o marcador premium e caiu no ramo
  /// legado do parser. Catálogos já publicados ou em cache podem carregar esse
  /// resíduo, então o app o neutraliza antes de exibir.
  ///
  /// `titulo`, `orgao` e `ano` são derivados de `descricao` e do nome da pasta
  /// quando faltam. `banca` nunca é inventada: sem dado real, fica vazia. Os
  /// campos usados na verificação de integridade (`sha256`, `tamanhoBytes`,
  /// `arquivo`) passam intactos, porque reescrevê-los invalidaria a assinatura.
  static Map<String, dynamic> limparParaExibicao(dynamic edital) {
    if (edital is! Map) {
      throw const FormatException('Edital premium inválido.');
    }
    final limpo = Map<String, dynamic>.from(edital);
    final descricao = _campo(limpo, 'descricao');
    final pasta = _nomeDaPasta(limpo['arquivo']);

    final orgao = _campo(limpo, 'orgao');
    final orgaoDerivado = orgao.isNotEmpty
        ? orgao
        : _orgaoDaDescricao(descricao);

    final titulo = _campo(limpo, 'titulo');
    final tituloDerivado = titulo.isNotEmpty
        ? titulo
        : (pasta.isNotEmpty
              ? pasta
              : (orgaoDerivado.isNotEmpty
                    ? orgaoDerivado
                    : _campo(limpo, 'id')));

    // O ano da descrição vale mais que o do catálogo: quando o publicizador não
    // acha a data, ele grava o ano corrente como default, e o item fica com um
    // ano que não é o do edital.
    final anoDaDescricao = _anoDaDescricao(descricao);
    final ano = anoDaDescricao ?? _campo(limpo, 'ano');

    return {
      ...limpo,
      'titulo': tituloDerivado,
      'orgao': orgaoDerivado,
      'banca': _campo(limpo, 'banca'),
      'cargo': _campo(limpo, 'cargo'),
      'ano': ano,
    };
  }

  /// Aplica [limparParaExibicao] a uma lista de editais.
  static List<Map<String, dynamic>> limparListaParaExibicao(
    Iterable<Map<String, dynamic>> editais,
  ) => editais.map(limparParaExibicao).toList();

  /// Lê um campo de exibição, descartando resíduo de parser.
  ///
  /// Só descarta valores que não são conteúdo: linha decorativa, rótulo da
  /// ficha informativa e o placeholder `A definir`. Um ponto e vírgula ou um
  /// hífen legítimo nunca é removido.
  static String _campo(Map<String, dynamic> edital, String nome) {
    final valor = (edital[nome] ?? '').toString().trim();
    if (valor.isEmpty) return '';
    if (valor.contains('FICHA INFORMATIVA')) return '';
    if (valor.contains('====')) return '';
    if (valor.toLowerCase() == 'a definir') return '';
    return valor;
  }

  /// Nome da pasta que guarda o edital, já decodificado de percent-encoding.
  static String _nomeDaPasta(Object? arquivo) {
    final valor = (arquivo ?? '').toString().trim();
    if (valor.isEmpty) return '';
    final segmentos = _decodificarPercent(valor).split('/');
    if (segmentos.length < 2) return '';
    return _campo({'pasta': segmentos[segmentos.length - 2]}, 'pasta');
  }

  /// Órgão da linha `ÓRGÃO - EDITAL ...` da descrição.
  static String _orgaoDaDescricao(String descricao) {
    if (descricao.isEmpty) return '';
    final separador = RegExp(
      r'\s+-\s+EDITAL',
      caseSensitive: false,
    ).firstMatch(descricao);
    if (separador == null || separador.start == 0) return '';
    return descricao.substring(0, separador.start).trim();
  }

  /// Ano do edital na descrição, quando presente.
  static String? _anoDaDescricao(String descricao) {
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

  /// Decodifica sequências `%XX` sem falhar em acento já literal.
  ///
  /// `Uri.decodeFull` rejeita o caminho inteiro quando encontra um caractere não
  /// ASCII ao lado de sequências válidas, o que acontece com editais escritos à
  /// mão. Decodificar sequência por sequência preserva o resto do texto.
  static String _decodificarPercent(String valor) {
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

  static bool _origemPermitida(String arquivo) {
    final valor = arquivo.trim();
    final uri = Uri.tryParse(valor);
    if (uri == null || valor.startsWith('//')) return false;
    if (uri.scheme.isEmpty) {
      return !valor.startsWith('/') &&
          !valor.split('/').any((segmento) => segmento == '..');
    }
    return destinoDownloadPermitido(uri);
  }

  /// Política de um destino absoluto de download: HTTPS na porta padrão, sem
  /// credenciais na URL e apenas no servidor próprio. Vale para a URL do catálogo e para cada redirecionamento.
  static bool destinoDownloadPermitido(Uri uri) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return false;
    if (uri.port != 443) return false;
    return uri.host.toLowerCase() == _hostPainel;
  }

  static Uint8List _decodificar(String valor) =>
      Uint8List.fromList(base64Url.decode(base64Url.normalize(valor)));

  static String _canonicalJson(dynamic valor) {
    if (valor is Map) {
      final chaves = valor.keys.map((k) => k.toString()).toList()..sort();
      return '{${chaves.map((k) => '${jsonEncode(k)}:${_canonicalJson(valor[k])}').join(',')}}';
    }
    if (valor is List) return '[${valor.map(_canonicalJson).join(',')}]';
    return jsonEncode(valor);
  }
}
