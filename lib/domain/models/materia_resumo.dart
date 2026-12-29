import 'materia.dart';

class MateriaResumo {
  final Materia materia;
  final int segundos;
  final int resolvidas;
  final int acertos;
  final int topicosTotal;
  final int topicosConcluidos;

  const MateriaResumo({
    required this.materia,
    required this.segundos,
    required this.resolvidas,
    required this.acertos,
    required this.topicosTotal,
    required this.topicosConcluidos,
  });

  String get id => materia.id;
  String get nome => materia.nome;
  bool get vinculada =>
      (materia.extras['vinculoId']?.toString() ?? '').isNotEmpty;

  double get progressoTopicos =>
      topicosTotal == 0 ? 0 : topicosConcluidos / topicosTotal;
}
