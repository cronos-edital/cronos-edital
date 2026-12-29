import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Dados de um documento apontado (sem copiá-lo).
class DocumentoApontado {
  const DocumentoApontado({
    required this.uri,
    required this.nome,
    required this.tamanho,
    this.mime,
  });

  final String uri;
  final String nome;
  final int tamanho;
  final String? mime;
}

/// Erro ao escolher documentos (ex.: limite de permissões do Android).
class ErroDocumentos implements Exception {
  const ErroDocumentos(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Acesso a documentos que ficam FORA do app, apontados por endereço
/// (`content://…` no Android), sem criar cópia.
abstract class FonteDocumentos {
  /// Verdadeiro para endereços de documento do Android.
  static bool ehUri(String? caminho) =>
      caminho != null && caminho.startsWith('content://');

  /// Abre o seletor do sistema e mantém a permissão de leitura. Lista vazia
  /// se o usuário cancelar.
  Future<List<DocumentoApontado>> escolher({
    required List<String> extensoes,
    bool multiplo = false,
  });

  /// Dados atuais do documento, ou `null` se sumiu / sem permissão.
  Future<DocumentoApontado?> metadados(String uri);

  Future<Uint8List?> ler(String uri);

  Future<String?> sha256(String uri);

  /// Abre no app padrão do sistema. `false` se não houver app para o tipo.
  Future<bool> abrir(String uri, {String? mime});

  /// Devolve a permissão ao sistema (não apaga o arquivo original).
  Future<void> liberar(String uri);
}

/// Implementação Android: canal `cronos/documentos` (Storage Access
/// Framework). Nenhuma permissão de armazenamento é necessária.
class FonteDocumentosAndroid implements FonteDocumentos {
  FonteDocumentosAndroid([MethodChannel? canal])
    : _canal = canal ?? const MethodChannel(nomeCanal);

  static const nomeCanal = 'cronos/documentos';
  final MethodChannel _canal;

  static DocumentoApontado? _doMapa(Object? m) {
    if (m is! Map) return null;
    final uri = m['uri']?.toString();
    if (uri == null || uri.isEmpty) return null;
    return DocumentoApontado(
      uri: uri,
      nome: (m['nome'] ?? '').toString(),
      tamanho: (m['tamanho'] as num?)?.toInt() ?? 0,
      mime: m['mime']?.toString(),
    );
  }

  @override
  Future<List<DocumentoApontado>> escolher({
    required List<String> extensoes,
    bool multiplo = false,
  }) async {
    try {
      final r = await _canal.invokeMethod<List<Object?>>('escolher', {
        'extensoes': extensoes,
        'multiplo': multiplo,
      });
      return [for (final m in r ?? const []) ?_doMapa(m)];
    } on PlatformException catch (e) {
      throw ErroDocumentos(e.message ?? 'Não foi possível escolher o arquivo.');
    }
  }

  @override
  Future<DocumentoApontado?> metadados(String uri) async {
    try {
      return _doMapa(await _canal.invokeMethod('metadados', {'uri': uri}));
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<Uint8List?> ler(String uri) async {
    try {
      return await _canal.invokeMethod<Uint8List>('ler', {'uri': uri});
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<String?> sha256(String uri) async {
    try {
      return await _canal.invokeMethod<String>('sha256', {'uri': uri});
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> abrir(String uri, {String? mime}) async {
    try {
      return await _canal.invokeMethod<bool>('abrir', {
            'uri': uri,
            'mime': mime,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> liberar(String uri) async {
    try {
      await _canal.invokeMethod<void>('liberar', {'uri': uri});
    } on PlatformException {
      // Já liberada ou sem permissão: nada a fazer.
    }
  }
}

/// Fonte de documentos da plataforma atual: só o Android aponta para arquivos
/// (`content://`). Nos demais sistemas devolve `null` e vale o caminho do
/// arquivo, como sempre foi.
FonteDocumentos? fonteDocumentosDaPlataforma() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? FonteDocumentosAndroid()
    : null;
