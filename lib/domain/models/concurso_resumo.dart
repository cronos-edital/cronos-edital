import 'concurso.dart';

/// Dados calculados para exibição de um concurso sem contaminar o modelo persistido.
class ConcursoResumo {
  final Concurso concurso;
  final int totalMaterias;
  final int totalTopicos;
  final int topicosConcluidos;
  final int segundosCalculados;
  final int questoesCalculadas;
  final int acertosCalculados;

  const ConcursoResumo({
    required this.concurso,
    required this.totalMaterias,
    required this.totalTopicos,
    required this.topicosConcluidos,
    required this.segundosCalculados,
    required this.questoesCalculadas,
    required this.acertosCalculados,
  });

  String get id => concurso.id;
  String get nome => concurso.nome;

  double get progressoTopicos =>
      totalTopicos == 0 ? 0 : topicosConcluidos / totalTopicos;
}
