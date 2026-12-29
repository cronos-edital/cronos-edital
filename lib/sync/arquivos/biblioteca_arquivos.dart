import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../servicos/fonte_documentos.dart';
import 'codec_arquivo.dart';

/// Tipos de recurso da biblioteca cujo arquivo vai para a nuvem. Vídeos do
/// aparelho ficam de fora (grandes demais); links não têm arquivo.
const tiposComArquivoSincronizado = {'pdf', 'epub', 'nota'};

/// Arquivos da biblioteca guardados neste aparelho (cópias baixadas da nuvem).
class BibliotecaArquivos {
  BibliotecaArquivos({Future<Directory> Function()? pasta, this.fonte})
    : _pasta = pasta ?? _pastaPadrao;

  /// Lê documentos apontados (`content://`). Nulo fora do Android.
  final FonteDocumentos? fonte;

  /// Acima disso o arquivo não é enviado (a memória do celular é limitada).
  static const limiteBytes = 50 * 1024 * 1024;

  final Future<Directory> Function() _pasta;

  static Future<Directory> _pastaPadrao() async {
    final base = await getApplicationSupportDirectory();
    return Directory(p.join(base.path, 'biblioteca'));
  }

  /// Extensão segura (só as que a biblioteca aceita) para o nome do cache.
  static String extensaoSegura(String nome) {
    final e = p.extension(nome).toLowerCase().replaceFirst('.', '');
    return const {'pdf', 'epub', 'txt', 'md'}.contains(e) ? e : 'bin';
  }

  /// Indica se o recurso é um arquivo que acompanha a sincronização.
  static bool ehArquivoSincronizavel(Map<String, dynamic> r) {
    if (!tiposComArquivoSincronizado.contains(r['tipo'])) return false;
    if (r['origem'] == 'youtube') return false;
    final b64 = r['conteudoBase64'];
    if (b64 is String && b64.isNotEmpty) return false; // versão web
    final c = r['caminhoLocal'];
    return c is String && c.isNotEmpty;
  }

  static String? hashDe(Map<String, dynamic> r) {
    final h = r['arquivoHash'];
    return h is String && CodecArquivo.hashValido(h) ? h : null;
  }

  Future<File> _arquivoDoCache(String hash, String nome) async {
    final dir = await _pasta();
    return File(p.join(dir.path, '$hash.${extensaoSegura(nome)}'));
  }

  /// Arquivo disponível neste aparelho: o original (se ainda existir) ou a
  /// cópia baixada. Nulo se só existe na nuvem.
  Future<File?> arquivoLocal(Map<String, dynamic> r) async {
    final caminho = r['caminhoLocal'];
    // Documento apontado não é um File: quem precisa dele lê pela fonte.
    if (caminho is String &&
        caminho.isNotEmpty &&
        !FonteDocumentos.ehUri(caminho)) {
      final f = File(caminho);
      if (await f.exists()) {
        // Em outro aparelho o mesmo caminho pode ser um arquivo diferente.
        final esperado = r['arquivoTamanho'];
        if (esperado is! int || await f.length() == esperado) return f;
      }
    }
    final h = hashDe(r);
    if (h == null) return null;
    final c = await _arquivoDoCache(h, (r['nome'] ?? '').toString());
    return await c.exists() ? c : null;
  }

  /// Grava os bytes baixados (já conferidos) no cache e devolve o arquivo.
  Future<File> guardarNoCache(String hash, String nome, Uint8List bytes) async {
    final f = await _arquivoDoCache(hash, nome);
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.parte');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
    return f;
  }

  /// Há uma versão do arquivo utilizável neste aparelho (original, apontado
  /// ou baixado)?
  Future<bool> temLocal(Map<String, dynamic> r) async {
    final caminho = r['caminhoLocal'];
    if (FonteDocumentos.ehUri(caminho as String?)) {
      if (await fonte?.metadados(caminho!) != null) return true;
    }
    return await arquivoLocal(r) != null;
  }

  /// Bytes do arquivo neste aparelho, ou `null` se só existe na nuvem.
  Future<Uint8List?> bytesLocais(Map<String, dynamic> r) async {
    final caminho = r['caminhoLocal'];
    if (FonteDocumentos.ehUri(caminho as String?)) {
      final b = await fonte?.ler(caminho!);
      if (b != null) return b;
    }
    final f = await arquivoLocal(r);
    return f?.readAsBytes();
  }
}
