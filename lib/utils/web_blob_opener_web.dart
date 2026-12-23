import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Abre [bytes] como um blob do navegador numa nova aba, deixando o
/// navegador decidir como renderizar (PDF e imagem abrem direto; vídeo toca
/// com o player nativo do navegador; outros tipos baixam o arquivo). É o
/// mesmo mecanismo usado por qualquer site que oferece "abrir anexo" sem
/// embutir um visualizador próprio — funciona em Chrome, Firefox e Safari
/// (inclusive no Safari do iPhone/iPad quando o app está instalado como
/// PWA).
///
/// Retorna `true` se a aba foi aberta; `false` se o navegador bloqueou o
/// popup (ex: alguns Safari exigem que a abertura aconteça direto do toque
/// do usuário, sem nenhum `await` no meio do caminho).
bool abrirBytesComoBlob(Uint8List bytes, String mimeType, String nomeArquivo) {
  final blobParts = <JSUint8Array>[bytes.toJS].toJS;
  final blob = web.Blob(blobParts, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final janela = web.window.open(url, '_blank');
  return janela != null;
}
