import '../domain/models/sessao.dart';

/// Período do dia usado para agregar sessões de estudo, inspirado no
/// indicador "em qual horário você rende mais" do Gran Gerenciador de
/// Estudos (issue #30). Faixas fixas, simples de explicar ao usuário:
///
/// - manhã: 05:00–11:59
/// - tarde: 12:00–17:59
/// - noite: 18:00–04:59 (cruza a meia-noite)
enum PeriodoDia { manha, tarde, noite }

extension PeriodoDiaLabel on PeriodoDia {
  String get rotulo => switch (this) {
    PeriodoDia.manha => 'Manhã',
    PeriodoDia.tarde => 'Tarde',
    PeriodoDia.noite => 'Noite',
  };
}

/// Resultado do cálculo de produtividade por período do dia.
class IndicadorProdutividade {
  final PeriodoDia periodo;
  final int totalSegundos;
  final int totalSessoes;

  const IndicadorProdutividade({
    required this.periodo,
    required this.totalSegundos,
    required this.totalSessoes,
  });
}

/// Deriva, 100% local a partir do histórico de sessões já persistido, em
/// qual período do dia o usuário mais estuda (issue #30). Não depende de
/// rede nem de conteúdo externo: é só uma agregação sobre dados que já
/// existem no SQLite do aparelho.
class IndicadorProdutividadeService {
  const IndicadorProdutividadeService._();

  static PeriodoDia _periodoDaHora(int hora) {
    if (hora >= 5 && hora < 12) return PeriodoDia.manha;
    if (hora >= 12 && hora < 18) return PeriodoDia.tarde;
    return PeriodoDia.noite;
  }

  /// Calcula o período do dia com maior tempo total de estudo.
  ///
  /// Sessões sem `horaInicio` válido (nulo ou não parseável) são ignoradas
  /// no cálculo — não entram em nenhum bucket, mas também não derrubam o
  /// cálculo das demais.
  ///
  /// Retorna `null` quando não há nenhuma sessão com `horaInicio` válido e
  /// duração maior que zero: estado vazio, não erro.
  static IndicadorProdutividade? calcular(List<Sessao> sessoes) {
    final segundosPorPeriodo = <PeriodoDia, int>{};
    final sessoesPorPeriodo = <PeriodoDia, int>{};

    for (final sessao in sessoes) {
      if (sessao.duracaoSegundos <= 0) continue;
      final horaInicio = sessao.horaInicio;
      if (horaInicio == null || horaInicio.isEmpty) continue;

      final inicio = DateTime.tryParse(horaInicio);
      if (inicio == null) continue;

      final periodo = _periodoDaHora(inicio.hour);
      segundosPorPeriodo.update(
        periodo,
        (total) => total + sessao.duracaoSegundos,
        ifAbsent: () => sessao.duracaoSegundos,
      );
      sessoesPorPeriodo.update(
        periodo,
        (total) => total + 1,
        ifAbsent: () => 1,
      );
    }

    if (segundosPorPeriodo.isEmpty) return null;

    PeriodoDia? melhorPeriodo;
    var maiorTotal = -1;
    // Ordem fixa garante resultado determinístico em caso de empate exato.
    for (final periodo in PeriodoDia.values) {
      final total = segundosPorPeriodo[periodo] ?? 0;
      if (total > maiorTotal) {
        maiorTotal = total;
        melhorPeriodo = periodo;
      }
    }

    if (melhorPeriodo == null) return null;

    return IndicadorProdutividade(
      periodo: melhorPeriodo,
      totalSegundos: segundosPorPeriodo[melhorPeriodo] ?? 0,
      totalSessoes: sessoesPorPeriodo[melhorPeriodo] ?? 0,
    );
  }
}
