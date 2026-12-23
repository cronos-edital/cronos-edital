import 'dart:typed_data';

/// Implementação usada em plataformas não-web (Android/desktop), onde
/// visualizar bytes como blob do navegador não se aplica. Nunca deve ser
/// chamada nessas plataformas (a tela de Biblioteca usa [caminhoLocal] via
/// `dart:io` ali); existe só para satisfazer o import condicional.
bool abrirBytesComoBlob(Uint8List bytes, String mimeType, String nomeArquivo) {
  throw UnsupportedError(
    'abrirBytesComoBlob só está disponível na versão web.',
  );
}
