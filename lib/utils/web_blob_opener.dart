import 'dart:typed_data';

import 'web_blob_opener_stub.dart'
    if (dart.library.js_interop) 'web_blob_opener_web.dart'
    as impl;

/// Abre [bytes] como um blob no navegador (só funciona com `kIsWeb == true`;
/// chamar em Android/desktop lança [UnsupportedError]). Ver
/// `web_blob_opener_web.dart` para o comportamento real.
bool abrirBytesComoBlob(Uint8List bytes, String mimeType, String nomeArquivo) {
  return impl.abrirBytesComoBlob(bytes, mimeType, nomeArquivo);
}
