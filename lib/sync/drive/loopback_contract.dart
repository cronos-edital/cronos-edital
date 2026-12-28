/// Servidor local temporário que recebe o redirecionamento do OAuth.
abstract class LoopbackReceiver {
  /// Porta escolhida pelo sistema, em 127.0.0.1.
  int get porta;

  /// Parâmetros da query recebida (code, state, error). Falha por tempo.
  Future<Map<String, String>> aguardar(Duration limite);

  Future<void> fechar();
}
