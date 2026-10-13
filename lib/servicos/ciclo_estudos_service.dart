import '../domain/models/materia.dart';
import '../domain/models/questao.dart';

/// Um bloco do ciclo de estudos: quanto tempo dedicar a uma matéria.
class BlocoCiclo {
  final String materiaId;
  final String nomeMateria;
  final int minutos;

  const BlocoCiclo({
    required this.materiaId,
    required this.nomeMateria,
    required this.minutos,
  });
}

/// Gera automaticamente um ciclo de estudos a partir das matérias já
/// cadastradas, distribuindo o tempo diário disponível com peso maior
/// para matérias com desempenho pior em questões/simulados — inspirado
/// na metodologia de Ciclo de Estudos popular entre concurseiros
/// (Estudaqui, EstudosAPP — análise de mercado, issue #29).
class CicloEstudosService {
  const CicloEstudosService._();

  /// Peso mínimo garantido a qualquer matéria, mesmo a com melhor
  /// desempenho: nenhuma matéria cadastrada fica de fora do ciclo.
  static const double _pesoMinimo = 0.15;

  /// Peso aplicado a matérias sem nenhuma questão resolvida ainda: nem o
  /// mínimo (que penalizaria matéria nova por falta de dado), nem o máximo
  /// (que a colocaria acima de matérias com desempenho realmente fraco).
  /// É a média entre o peso mínimo e o peso de 0% de acerto (peso 1.0).
  static const double _pesoSemDados = (_pesoMinimo + 1.0) / 2;

  /// Gera o ciclo de estudos do dia.
  ///
  /// [materias] vem do edital já cadastrado. [questoes] é usado só para
  /// calcular a taxa de acerto por matéria (quanto menor a taxa, maior o
  /// peso/tempo no ciclo); matérias sem nenhuma questão resolvida recebem
  /// peso neutro, nem penalizado nem priorizado.
  ///
  /// Retorna lista vazia se não houver matérias ou se
  /// [minutosDisponiveisPorDia] não for positivo — estado vazio, não erro.
  /// Determinístico: a mesma entrada sempre produz a mesma distribuição.
  static List<BlocoCiclo> gerar({
    required List<Materia> materias,
    required List<Questao> questoes,
    required int minutosDisponiveisPorDia,
  }) {
    if (materias.isEmpty || minutosDisponiveisPorDia <= 0) return [];

    final resolvidasPorMateria = <String, int>{};
    final acertosPorMateria = <String, int>{};
    for (final questao in questoes) {
      final materiaId = questao.materiaId;
      if (materiaId == null) continue;
      resolvidasPorMateria.update(
        materiaId,
        (total) => total + questao.resolvidas,
        ifAbsent: () => questao.resolvidas,
      );
      acertosPorMateria.update(
        materiaId,
        (total) => total + questao.acertos,
        ifAbsent: () => questao.acertos,
      );
    }

    final pesos = <String, double>{};
    for (final materia in materias) {
      final resolvidas = resolvidasPorMateria[materia.id] ?? 0;
      if (resolvidas <= 0) {
        pesos[materia.id] = _pesoSemDados;
        continue;
      }
      final acertos = acertosPorMateria[materia.id] ?? 0;
      final taxaAcerto = (acertos / resolvidas).clamp(0.0, 1.0);
      // Quanto menor a taxa de acerto, maior o peso (1 - taxa), com um
      // piso para a matéria nunca ficar com tempo zero no ciclo.
      pesos[materia.id] = (1 - taxaAcerto).clamp(_pesoMinimo, 1.0);
    }

    final somaPesos = pesos.values.fold<double>(0, (total, p) => total + p);
    if (somaPesos <= 0) return [];

    // Distribui por maior resto (Hamilton/largest remainder): soma exata
    // de minutos sem perder nem sobrar minuto por arredondamento simples.
    final minutosBase = <String, int>{};
    final restos = <String, double>{};
    var minutosAlocados = 0;
    for (final materia in materias) {
      final peso = pesos[materia.id] ?? 0;
      final minutosExatos = minutosDisponiveisPorDia * peso / somaPesos;
      final base = minutosExatos.floor();
      minutosBase[materia.id] = base;
      restos[materia.id] = minutosExatos - base;
      minutosAlocados += base;
    }

    var minutosRestantes = minutosDisponiveisPorDia - minutosAlocados;
    final ordemPorResto = materias.map((m) => m.id).toList()
      ..sort((a, b) => (restos[b] ?? 0).compareTo(restos[a] ?? 0));
    for (final materiaId in ordemPorResto) {
      if (minutosRestantes <= 0) break;
      minutosBase[materiaId] = (minutosBase[materiaId] ?? 0) + 1;
      minutosRestantes--;
    }

    final blocos = materias
        .map(
          (materia) => BlocoCiclo(
            materiaId: materia.id,
            nomeMateria: materia.nome,
            minutos: minutosBase[materia.id] ?? 0,
          ),
        )
        .where((bloco) => bloco.minutos > 0)
        .toList();

    // Ordem determinística: maior prioridade (mais minutos) primeiro.
    blocos.sort((a, b) => b.minutos.compareTo(a.minutos));
    return blocos;
  }
}
