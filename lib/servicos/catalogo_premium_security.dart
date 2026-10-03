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

  /// Painel único do Cronos Edital, que serve o catálogo e encaminha os
  /// arquivos do repositório oficial.
  static const String _hostPainel = 'cronoseditais.vercel.app';

  /// Origem oficial de distribuição, mantida para compatibilidade.
  static const String _hostOrigem = 'raw.githubusercontent.com';
  static const String _caminhoDistribuicao =
      '/michel-softwares/Editais-Premium/';

  // Chave pública de distribuição do catálogo. A chave privada nunca deve
  // entrar no aplicativo ou no repositório.
  static const String chavePublicaBase64Url =
      'sBIHJPgT0mEUgCw-PSzNKexT8Zgq-WaeYVQCPxEq6zs=';

  static final _algoritmo = Ed25519();

  static Future<Map<String, dynamic>> validarCatalogo(
    dynamic envelope, {
    int? tamanhoResposta,
  }) async {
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
    final chave = SimplePublicKey(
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

    for (final edital in editais) {
      _validarEdital(edital);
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
    final arquivo = item['arquivo'];
    final hash = item['sha256'];
    final tamanho = item['tamanhoBytes'];
    if (id is! String ||
        id.trim().isEmpty ||
        arquivo is! String ||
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

  static Future<Map<String, dynamic>> validarArquivoLegado(
    Uint8List bytes, {
    int? tamanhoResposta,
  }) async {
    final tamanho = tamanhoResposta ?? bytes.length;
    if (tamanho > tamanhoMaximoArquivo || bytes.length > tamanhoMaximoArquivo) {
      throw const FormatException('Arquivo premium excede o limite permitido.');
    }

    dynamic decodificado;
    try {
      decodificado = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const FormatException('Arquivo premium não contém JSON válido.');
    }
    if (decodificado is! Map) {
      throw const FormatException('Schema do arquivo premium inválido.');
    }
    final dados = Map<String, dynamic>.from(decodificado);
    const tiposAceitos = {
      'concursotrack_single_export',
      'track_concursos_single_export',
      'track_concursos_template_export',
    };
    final concurso =
        dados['concurso'] ?? dados['edital'] ?? dados['concursoPublico'];
    final materias = dados['materias'] ?? dados['disciplinas'];
    if (!tiposAceitos.contains(dados['type']) ||
        concurso is! Map ||
        materias is! List ||
        materias.isEmpty ||
        materias.any(
          (materia) =>
              materia is! Map ||
              (materia['nome']?.toString().trim().isEmpty ?? true),
        )) {
      throw const FormatException('Schema do arquivo premium inválido.');
    }
    return dados;
  }

  static bool _origemPermitida(String arquivo) {
    final valor = arquivo.trim();
    final uri = Uri.tryParse(valor);
    if (uri == null || valor.startsWith('//')) return false;
    if (uri.scheme.isEmpty) {
      return !valor.startsWith('/') &&
          !valor.split('/').any((segmento) => segmento == '..');
    }
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host == _hostPainel) return true;
    return host == _hostOrigem && uri.path.startsWith(_caminhoDistribuicao);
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
