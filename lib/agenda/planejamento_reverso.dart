import 'agenda_service.dart';
import 'evento_concurso.dart';

enum StatusRitmo {
  semDados,
  semProva,
  provaPassou,
  concluido,
  folgado,
  noRitmo,
  atrasado,
}

/// Planejamento reverso a partir da data da prova (issue #64).
class PlanejamentoReverso {
  const PlanejamentoReverso({
    required this.status,
    required this.topicosTotal,
    required this.topicosRestantes,
    required this.horasPorTopico,
    required this.horasRestantes,
    required this.diasAteProva,
    required this.horasSemanaNecessarias,
    required this.horasSemanaReais,
    this.dataProva,
  });

  final StatusRitmo status;
  final int topicosTotal;
  final int topicosRestantes;

  /// Estimativa de horas por tópico (média real ou padrão).
  final double horasPorTopico;
  final double horasRestantes;
  final int diasAteProva;
  final double horasSemanaNecessarias;

  /// Média das últimas 4 semanas.
  final double horasSemanaReais;
  final DateTime? dataProva;

  /// Minutos por dia sugeridos para o ciclo de estudos.
  int get minutosDiaSugeridos => (horasSemanaNecessarias * 60 / 7).ceil();

  /// Diferença semanal (positivo = precisa aumentar).
  double get deficitSemanal => horasSemanaNecessarias - horasSemanaReais;

  String get resumo {
    switch (status) {
      case StatusRitmo.semDados:
        return 'Cadastre matérias e tópicos para calcular o planejamento.';
      case StatusRitmo.semProva:
        return 'Defina a data da prova para calcular o ritmo necessário.';
      case StatusRitmo.provaPassou:
        return 'A data da prova já passou.';
      case StatusRitmo.concluido:
        return 'Todos os tópicos foram estudados. Foque em revisões e questões.';
      case StatusRitmo.folgado:
        return 'Ritmo folgado: você estuda mais do que o necessário.';
      case StatusRitmo.noRitmo:
        return 'No ritmo para cobrir o edital até a prova.';
      case StatusRitmo.atrasado:
        return 'Atrasado: faltam ${deficitSemanal.toStringAsFixed(1)} h/semana '
            'para cobrir o edital a tempo.';
    }
  }
}

/// Horas por tópico quando ainda não há histórico.
const double horasPorTopicoPadrao = 2.0;

PlanejamentoReverso calcularPlanejamentoReverso({
  required Map<String, dynamic> concurso,
  required List<Map<String, dynamic>> materias,
  required List<Map<String, dynamic>> topicos,
  required List<Map<String, dynamic>> sessoes,
  DateTime? hoje,
}) {
  final h = hoje ?? DateTime.now();
  final dia = DateTime(h.year, h.month, h.day);
  final concursoId = concurso['id']?.toString() ?? '';
  final materiaIds = materias
      .where((m) => m['concursoId']?.toString() == concursoId)
      .map((m) => m['id']?.toString())
      .toSet();
  final doConcurso = topicos
      .where((t) => materiaIds.contains(t['materiaId']?.toString()))
      .toList();
  final total = doConcurso.length;
  final estudados = doConcurso.where((t) => t['estudado'] == true).toList();
  final restantes = total - estudados.length;

  final sessoesConcurso = sessoes
      .where((s) => s['concursoId']?.toString() == concursoId)
      .toList();
  int segundos(Map s) {
    final v = s['duracaoSegundos'] ?? s['duracao'];
    return v is num ? v.toInt() : int.tryParse('$v') ?? 0;
  }

  // Horas médias por tópico estudado (sessões com tópico informado).
  final idsEstudados = estudados.map((t) => t['id']?.toString()).toSet();
  var segTopicos = 0;
  final topicosComSessao = <String>{};
  for (final s in sessoesConcurso) {
    final tid = s['topicoId']?.toString();
    if (tid != null && idsEstudados.contains(tid)) {
      segTopicos += segundos(s);
      topicosComSessao.add(tid);
    }
  }
  final horasPorTopico = topicosComSessao.length >= 3
      ? (segTopicos / 3600) / topicosComSessao.length
      : horasPorTopicoPadrao;

  // Ritmo real: últimas 4 semanas.
  final inicioJanela = dia.subtract(const Duration(days: 28));
  var segJanela = 0;
  for (final s in sessoesConcurso) {
    final d = parseDia(s['data']);
    if (d == null || d.isBefore(inicioJanela) || d.isAfter(dia)) continue;
    segJanela += segundos(s);
  }
  final horasSemanaReais = segJanela / 3600 / 4;

  final prova = dataProvaDe(concurso);
  final diasAteProva = prova == null ? 0 : prova.difference(dia).inDays;
  final horasRestantes = restantes * horasPorTopico;

  StatusRitmo status;
  double necessarias = 0;
  if (total == 0) {
    status = StatusRitmo.semDados;
  } else if (restantes == 0) {
    status = StatusRitmo.concluido;
  } else if (prova == null) {
    status = StatusRitmo.semProva;
  } else if (diasAteProva <= 0) {
    status = StatusRitmo.provaPassou;
  } else {
    final semanas = diasAteProva / 7;
    necessarias = horasRestantes / semanas;
    if (horasSemanaReais >= necessarias * 1.25) {
      status = StatusRitmo.folgado;
    } else if (horasSemanaReais >= necessarias * 0.95) {
      status = StatusRitmo.noRitmo;
    } else {
      status = StatusRitmo.atrasado;
    }
  }

  return PlanejamentoReverso(
    status: status,
    topicosTotal: total,
    topicosRestantes: restantes,
    horasPorTopico: horasPorTopico,
    horasRestantes: horasRestantes,
    diasAteProva: diasAteProva,
    horasSemanaNecessarias: necessarias,
    horasSemanaReais: horasSemanaReais,
    dataProva: prova,
  );
}
