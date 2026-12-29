import 'dart:io';
import 'dart:typed_data';

import '../../servicos/fonte_documentos.dart';
import '../core/sync_transport.dart';
import 'biblioteca_arquivos.dart';
import 'codec_arquivo.dart';

/// Resultado de uma rodada de envio dos arquivos da biblioteca.
class ResultadoArquivos {
  /// Arquivos enviados agora.
  int enviados = 0;

  /// Soma dos tamanhos originais dos arquivos enviados.
  int bytesOriginais = 0;

  /// Soma do que realmente trafegou (comprimido).
  int bytesEnviados = 0;

  /// Arquivos acima do limite, que não acompanham a sincronização.
  int grandes = 0;

  /// Arquivos que não foi possível enviar (sumiram, mudaram, falha).
  int falhas = 0;

  /// Recursos que existem na nuvem mas ainda não foram baixados aqui.
  int aguardandoDownload = 0;

  /// Quanto a compressão economizou (0 a 1).
  double get economia =>
      bytesOriginais == 0 ? 0 : 1 - (bytesEnviados / bytesOriginais);

  bool get vazio => enviados == 0 && grandes == 0 && falhas == 0;
}

class ArquivoIndisponivel implements Exception {
  const ArquivoIndisponivel(this.motivo);
  final String motivo;
  @override
  String toString() => motivo;
}

/// Leva os arquivos da biblioteca (PDF, EPUB, notas) para a nuvem e traz de
/// volta. O envio é automático; o download acontece quando o arquivo é aberto
/// (ou pelo botão "Baixar todos"), para não gastar a internet do celular à
/// toa.
class SincronizadorArquivos {
  SincronizadorArquivos({
    required this.transporte,
    required this.arquivos,
    required this.lerRecursos,
    required this.atualizarRecurso,
    required this.dispositivoId,
    this.fonte,
  });

  /// Lê documentos apontados (`content://`); nulo fora do Android.
  final FonteDocumentos? fonte;

  /// Identifica este aparelho. O arquivo é registrado como "vindo" do aparelho
  /// que o adicionou; só ele sabe se o original foi substituído.
  final String dispositivoId;

  final SyncTransport transporte;
  final BibliotecaArquivos arquivos;
  final Future<List<Map<String, dynamic>>> Function() lerRecursos;

  /// Grava campos de um recurso (sem apagar os demais).
  final Future<void> Function(String id, Map<String, dynamic> campos)
  atualizarRecurso;

  /// 1) registra o conteúdo de cada arquivo (SHA-256); 2) envia o que ainda
  /// não está na nuvem.
  Future<ResultadoArquivos> enviarPendentes() async {
    final r = ResultadoArquivos();
    final recursos = [
      for (final x in await lerRecursos())
        if (BibliotecaArquivos.ehArquivoSincronizavel(x)) x,
    ];

    // Passo 1: recursos novos (ou cujo original foi trocado) ganham o hash.
    for (final rec in recursos) {
      final caminho = rec['caminhoLocal'] as String;
      final hashAtual = BibliotecaArquivos.hashDe(rec);
      try {
        final int tamanho;
        if (FonteDocumentos.ehUri(caminho)) {
          final meta = await fonte?.metadados(caminho);
          if (meta == null) continue; // sumiu, sem permissão ou outro aparelho
          tamanho = meta.tamanho;
        } else {
          final f = File(caminho);
          if (!await f.exists()) continue;
          tamanho = await f.length();
        }
        if (hashAtual != null) {
          // Só o aparelho de origem confere se o original mudou.
          final souOrigem = rec['arquivoOrigem'] == dispositivoId;
          if (!souOrigem || rec['arquivoTamanho'] == tamanho) continue;
        }
        if (tamanho > BibliotecaArquivos.limiteBytes) {
          r.grandes++;
          continue;
        }
        final hash = FonteDocumentos.ehUri(caminho)
            ? await fonte?.sha256(caminho)
            : await CodecArquivo.sha256DoArquivo(File(caminho));
        if (hash == null) {
          r.falhas++;
          continue;
        }
        final campos = {
          'arquivoHash': hash,
          'arquivoTamanho': tamanho,
          'arquivoOrigem': dispositivoId,
        };
        await atualizarRecurso(rec['id'].toString(), campos);
        rec.addAll(campos);
      } on FileSystemException {
        r.falhas++;
      }
    }

    final naNuvem = await transporte.listarArquivos();
    final tentados = <String>{};
    for (final rec in recursos) {
      final hash = BibliotecaArquivos.hashDe(rec);
      if (hash == null || naNuvem.contains(hash) || !tentados.add(hash)) {
        continue;
      }
      try {
        final bytes = await arquivos.bytesLocais(rec);
        if (bytes == null) continue; // só existe em outro aparelho
        if (bytes.length > BibliotecaArquivos.limiteBytes) {
          r.grandes++;
          continue;
        }
        if (CodecArquivo.sha256Hex(bytes) != hash) {
          // O arquivo foi trocado depois de registrado: recalcula e tenta de
          // novo na próxima rodada, em vez de publicar conteúdo errado.
          await atualizarRecurso(rec['id'].toString(), {
            'arquivoHash': null,
            'arquivoTamanho': null,
            'arquivoOrigem': null,
          });
          r.falhas++;
          continue;
        }
        final codificado = await CodecArquivo.codificar(bytes);
        await transporte.gravarArquivo(hash, codificado);
        r.enviados++;
        r.bytesOriginais += bytes.length;
        r.bytesEnviados += codificado.length;
      } on FileSystemException {
        r.falhas++;
      }
    }

    for (final rec in recursos) {
      final hash = BibliotecaArquivos.hashDe(rec);
      if (hash != null && !await arquivos.temLocal(rec)) {
        r.aguardandoDownload++;
      }
    }
    return r;
  }

  /// Garante uma cópia local do arquivo do recurso, baixando da nuvem se for
  /// preciso. Lança [ArquivoIndisponivel] com uma mensagem para o usuário.
  Future<File> obter(Map<String, dynamic> recurso) async {
    final local = await arquivos.arquivoLocal(recurso);
    if (local != null) return local;
    final hash = BibliotecaArquivos.hashDe(recurso);
    if (hash == null) {
      throw const ArquivoIndisponivel(
        'O arquivo original não foi encontrado neste aparelho.',
      );
    }
    final bruto = await transporte.lerArquivo(hash);
    if (bruto == null) {
      throw const ArquivoIndisponivel(
        'O arquivo ainda não chegou à nuvem. Abra o app no aparelho onde '
        'ele foi adicionado e sincronize.',
      );
    }
    final Uint8List bytes;
    try {
      bytes = await CodecArquivo.decodificar(bruto);
    } on FormatException {
      throw const ArquivoIndisponivel('O arquivo na nuvem está corrompido.');
    }
    if (CodecArquivo.sha256Hex(bytes) != hash) {
      throw const ArquivoIndisponivel(
        'O arquivo baixado não confere com o original e foi descartado.',
      );
    }
    return arquivos.guardarNoCache(
      hash,
      (recurso['nome'] ?? '').toString(),
      bytes,
    );
  }

  /// Baixa todos os arquivos que faltam aqui. Devolve quantos foram baixados.
  Future<int> baixarTodos({
    void Function(int feitos, int total)? aoAvancar,
  }) async {
    final faltam = <Map<String, dynamic>>[];
    final vistos = <String>{};
    for (final rec in await lerRecursos()) {
      final hash = BibliotecaArquivos.hashDe(rec);
      if (hash == null || !vistos.add(hash)) continue;
      if (!await arquivos.temLocal(rec)) faltam.add(rec);
    }
    var feitos = 0;
    for (final rec in faltam) {
      try {
        await obter(rec);
        feitos++;
      } on ArquivoIndisponivel {
        // segue com os demais
      }
      aoAvancar?.call(feitos, faltam.length);
    }
    return feitos;
  }
}
