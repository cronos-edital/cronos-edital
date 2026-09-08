import 'package:flutter/foundation.dart';

/// Log padronizado para erros capturados e tratados (não propagados).
/// Não é enviado a lugar nenhum fora do dispositivo — serve só para
/// diagnóstico local via `flutter logs`/DevTools quando algo previsto
/// como "silencioso" precisa ser investigado depois.
void logErroTratado(String origem, Object erro, [StackTrace? stackTrace]) {
  debugPrint('[$origem] erro tratado: $erro');
  if (stackTrace != null) debugPrint('$stackTrace');
}
