class TempoUtils {
  const TempoUtils._();

  static String formatarDuracao(int segundos) {
    if (segundos <= 0) return '0min';

    final minutos = segundos ~/ 60;
    if (minutos < 60) return '${minutos}min';

    final horas = minutos ~/ 60;
    final minutosRestantes = minutos % 60;
    return minutosRestantes == 0
        ? '${horas}h'
        : '${horas}h${minutosRestantes}min';
  }
}
