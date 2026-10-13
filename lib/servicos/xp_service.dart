import '../domain/models/sessao.dart';
import '../domain/models/simulado.dart';

/// Pontuação simples de gamificação (XP), complementar ao streak já
/// existente em `StreakService` (issue #31). Regra determinística,
/// documentada aqui e coberta por teste — sem loja, sem moeda, sem
/// níveis por enquanto.
///
/// Regra:
/// - 1 XP por minuto completo de estudo registrado (segundos // 60).
/// - 50 XP por simulado concluído.
class XpService {
  const XpService._();

  static const int xpPorMinutoEstudado = 1;
  static const int xpPorSimulado = 50;

  /// Calcula o XP total, 100% local, a partir do histórico já persistido
  /// de sessões de estudo e simulados. Determinístico: a mesma entrada
  /// sempre produz o mesmo resultado, sem estado oculto.
  static int calcular({
    required List<Sessao> sessoes,
    required List<Simulado> simulados,
  }) {
    var xp = 0;

    for (final sessao in sessoes) {
      if (sessao.duracaoSegundos <= 0) continue;
      xp += (sessao.duracaoSegundos ~/ 60) * xpPorMinutoEstudado;
    }

    xp += simulados.length * xpPorSimulado;

    return xp;
  }
}
