import 'dart:typed_data';

/// Meio de transporte dos lotes (pasta local nos testes, Google Drive no app).
/// Cada aparelho só grava em `lotes/<seuId>/`; ninguém reescreve lote alheio.
abstract class SyncTransport {
  /// Maior `seq` publicado por aparelho.
  Future<Map<String, int>> seqsPorDispositivo();

  Future<Uint8List?> lerLote(String deviceId, int seq);

  Future<void> gravarLote(String deviceId, int seq, Uint8List dados);

  /// Snapshot mais recente (ou nulo).
  Future<Uint8List?> lerSnapshot();

  Future<void> gravarSnapshot(Uint8List dados);

  /// Remove lotes de [deviceId] com `seq <= ate` (já cobertos por snapshot).
  Future<void> removerLotesAte(String deviceId, int ate);

  // Arquivos da biblioteca (PDF, EPUB, notas), endereçados pelo SHA-256 do
  // conteúdo original: o mesmo arquivo nunca é enviado duas vezes.

  /// Hashes (SHA-256 em hexadecimal) dos arquivos já publicados.
  Future<Set<String>> listarArquivos();

  /// Bytes publicados (formato do `CodecArquivo`), ou nulo se não existir.
  Future<Uint8List?> lerArquivo(String hash);

  /// Publica o arquivo. Se já existir, não faz nada.
  Future<void> gravarArquivo(String hash, Uint8List dados);
}
