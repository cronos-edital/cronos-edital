import '../db/database_helper.dart';

class EstatisticasConcursos {
  const EstatisticasConcursos({
    required this.segundosGerais,
    required this.questoesGerais,
    required this.acertosGerais,
  });

  final int segundosGerais;
  final int questoesGerais;
  final int acertosGerais;
}

class EstatisticasConcursosService {
  const EstatisticasConcursosService();

  Future<EstatisticasConcursos> calcular({
    required List<Map<String, dynamic>> concursos,
    required List<dynamic> materias,
    required List<dynamic> questoes,
  }) async {
    final segundosPorConcurso = await DatabaseHelper.instance.getSegundosPorConcurso();
    var segundosGerais = 0;
    var questoesGerais = 0;
    var acertosGerais = 0;

    for (final concurso in concursos) {
      final concursoId = concurso['id'].toString();
      final contaNasGerais = concurso['contarEstatisticas'] != false;
      final materiasDoConcurso = materias.where((materia) {
        final materiaConcursoId = materia['concursoId'] ?? materia['concurso_id'] ?? materia['id_concurso'];
        return materiaConcursoId.toString() == concursoId;
      }).toList();
      final materiaIds = materiasDoConcurso.map((materia) => materia['id'].toString()).toSet();

      bool pertenceAoConcurso(dynamic registro) {
        final registroConcursoId = registro['concursoId'] ?? registro['concurso_id'];
        if (registroConcursoId != null && registroConcursoId.toString().isNotEmpty) {
          return registroConcursoId.toString() == concursoId;
        }
        return materiaIds.contains(registro['materiaId']?.toString());
      }

      final segundosConcurso = segundosPorConcurso[concursoId] ?? 0;
      concurso['_segundosCalculados'] = segundosConcurso;
      if (contaNasGerais) segundosGerais += segundosConcurso;

      var questoesResolvidas = 0;
      var questoesAcertadas = 0;
      for (final questao in questoes) {
        if (pertenceAoConcurso(questao)) {
          questoesResolvidas += int.tryParse(questao['resolvidas']?.toString() ?? '0') ?? 0;
          questoesAcertadas += int.tryParse(questao['acertos']?.toString() ?? '0') ?? 0;
        }
      }
      concurso['_questoesCalculadas'] = questoesResolvidas;
      concurso['_acertosCalculados'] = questoesAcertadas;

      if (contaNasGerais) {
        questoesGerais += questoesResolvidas;
        acertosGerais += questoesAcertadas;
      }
    }

    return EstatisticasConcursos(
      segundosGerais: segundosGerais,
      questoesGerais: questoesGerais,
      acertosGerais: acertosGerais,
    );
  }
}