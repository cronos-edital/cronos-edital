import 'package:flutter/foundation.dart';

/// Log padronizado para erros capturados e tratados (não propagados).
/// Não é enviado a lugar nenhum fora do dispositivo — serve só para
/// diagnóstico local via `flutter logs`/DevTools quando algo previsto
/// como "silencioso" precisa ser investigado depois.
void logErroTratado(String origem, Object erro, [StackTrace? stackTrace]) {
  debugPrint('[$origem] erro tratado: $erro');
  if (stackTrace != null) debugPrint('$stackTrace');
}

/// Log padronizado de tempo decorrido de uma etapa, em milissegundos.
///
/// Usado pra medir no aparelho real (não no host) etapas que historicamente
/// já causaram lentidão percebida -- ex.: carregamento dos Editais Premium
/// (issues #22, #26, #27). Visível via `flutter logs`/DevTools; não é
/// telemetria remota, fica só no dispositivo. Não emite em release: a
/// medição é feita em builds debug/profile e não vai no APK distribuído.
void logTempo(String etapa, Duration decorrido) {
  if (kReleaseMode) return;
  debugPrint('[tempo] $etapa: ${decorrido.inMilliseconds}ms');
}
