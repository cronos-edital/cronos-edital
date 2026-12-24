import 'dart:convert';

import 'package:file_selector/file_selector.dart' show getSaveLocation;
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

/// Entrega um arquivo gerado em memória ao usuário, em qualquer plataforma:
///
/// - Android/iOS: folha de compartilhamento do sistema;
/// - web/PWA: Web Share API ou download (fallback do share_plus);
/// - desktop (Linux/Windows/macOS): diálogo "Salvar como".
///
/// Retorna `false` quando o usuário cancela.
Future<bool> entregarArquivoGerado({
  required String nome,
  required String conteudo,
  required String mimeType,
  String? assunto,
}) => entregarBytesGerados(
  nome: nome,
  bytes: Uint8List.fromList(utf8.encode(conteudo)),
  mimeType: mimeType,
  assunto: assunto,
);

/// Igual a [entregarArquivoGerado], para conteúdo binário.
Future<bool> entregarBytesGerados({
  required String nome,
  required Uint8List bytes,
  required String mimeType,
  String? assunto,
}) async {
  final arquivo = XFile.fromData(bytes, mimeType: mimeType, name: nome);
  final desktop =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS);
  if (desktop) {
    final local = await getSaveLocation(suggestedName: nome);
    if (local == null) return false;
    await arquivo.saveTo(local.path);
    return true;
  }
  final r = await SharePlus.instance.share(
    ShareParams(files: [arquivo], fileNameOverrides: [nome], subject: assunto),
  );
  return r.status != ShareResultStatus.dismissed;
}
