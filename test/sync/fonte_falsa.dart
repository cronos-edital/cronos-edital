import 'dart:typed_data';

import 'package:cronos_edital/servicos/fonte_documentos.dart';
import 'package:cronos_edital/sync/arquivos/codec_arquivo.dart';

/// Fonte de documentos em memória, para testar sem Android.
class FonteDocumentosFalsa implements FonteDocumentos {
  final Map<String, Uint8List> arquivos = {};
  final Map<String, String> nomes = {};
  final List<String> abertos = [];
  final List<String> liberados = [];
  List<DocumentoApontado> proximaEscolha = [];

  void por(String uri, String nome, List<int> bytes) {
    arquivos[uri] = Uint8List.fromList(bytes);
    nomes[uri] = nome;
  }

  @override
  Future<List<DocumentoApontado>> escolher({
    required List<String> extensoes,
    bool multiplo = false,
  }) async => proximaEscolha;

  @override
  Future<DocumentoApontado?> metadados(String uri) async {
    final b = arquivos[uri];
    if (b == null) return null;
    return DocumentoApontado(
      uri: uri,
      nome: nomes[uri] ?? '',
      tamanho: b.length,
    );
  }

  @override
  Future<Uint8List?> ler(String uri) async => arquivos[uri];

  @override
  Future<String?> sha256(String uri) async {
    final b = arquivos[uri];
    return b == null ? null : CodecArquivo.sha256Hex(b);
  }

  @override
  Future<bool> abrir(String uri, {String? mime}) async {
    abertos.add(uri);
    return arquivos.containsKey(uri);
  }

  @override
  Future<void> liberar(String uri) async => liberados.add(uri);
}
