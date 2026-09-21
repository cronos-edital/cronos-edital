import '../domain/models/questao.dart';
import '../domain/models/sessao.dart';
import '../domain/repositories/domain_repository.dart';

class EditalProcessadoData {
  final List<Map<String, dynamic>> materiasDesteConcurso;
  final int totalSegundosConcurso;
  final int totalResolvidasConcurso;
  final int totalAcertosConcurso;
  final int totalTopicosConcurso;
  final int totalTopicosConcluidosConcurso;
  final int segundosNaoAtribuidos;
  final List<dynamic> todosTopicos;
  final List<dynamic> todosSubtopicos;
  final List<dynamic> todasQuestoes;

  EditalProcessadoData({
    required this.materiasDesteConcurso,
    required this.totalSegundosConcurso,
    required this.totalResolvidasConcurso,
    required this.totalAcertosConcurso,
    required this.totalTopicosConcurso,
    required this.totalTopicosConcluidosConcurso,
    required this.segundosNaoAtribuidos,
    required this.todosTopicos,
    required this.todosSubtopicos,
    required this.todasQuestoes,
  });
}

class EditalController {
  static Future<void> atualizarConfiguracoesData({
    required Map<String, dynamic> concurso,
    required bool preEdital,
    required DateTime? dataProva,
  }) async {
    final concursoId = (concurso['id'] ?? '').toString();
    if (concursoId.isEmpty) return;

    final repository = await DomainRepository.create();
    final atualizado = await repository.atualizarConfiguracoesConcurso(
      concursoId: concursoId,
      preEdital: preEdital,
      dataProva: dataProva,
    );
    if (atualizado == null) return;

    concurso['preEdital'] = atualizado.preEdital;
    concurso['data_prova'] = atualizado.dataProva?.toIso8601String();
  }

  static Future<EditalProcessadoData> processarEdital(String concursoId) async {
    final repository = await DomainRepository.create();
    final todasMaterias = await repository.listarMaterias();
    final todosTopicos = await repository.listarTopicos();
    final todosSubtopicos = await repository.listarSubtopicos();
    final todasSessoes = await repository.listarSessoes();
    final todasQuestoes = await repository.listarQuestoes();

    final materiasDoConcurso = todasMaterias
        .where((materia) => materia.concursoId == concursoId)
        .toList()
      ..sort((a, b) => (a.ordem ?? 0).compareTo(b.ordem ?? 0));

    var totalSegundosConcurso = 0;
    var totalResolvidasConcurso = 0;
    var totalAcertosConcurso = 0;
    var totalTopicosConcurso = 0;
    var totalTopicosConcluidosConcurso = 0;

    String normalizar(String value) => value.trim().toLowerCase();

    final sessoesAindaNaoAtribuidas = todasSessoes
        .where((sessao) => sessao.concursoId == concursoId)
        .toList();

    final questoesAindaNaoAtribuidas = todasQuestoes
        .where((questao) => questao.concursoId == concursoId)
        .toList();

    final materiasParaUi = <Map<String, dynamic>>[];

    for (final materia in materiasDoConcurso) {
      final topicosDaMateria = todosTopicos
          .where((topico) => topico.materiaId == materia.id)
          .toList();
      final nomeMateria = normalizar(materia.nome);

      bool sessaoDestaMateria(Sessao sessao) {
        if (sessao.materiaId == materia.id) return true;
        final nomeSessao = sessao.materiaNome;
        return nomeSessao != null &&
            nomeMateria.isNotEmpty &&
            normalizar(nomeSessao) == nomeMateria;
      }

      bool questaoDestaMateria(Questao questao) {
        if (questao.materiaId == materia.id) return true;
        final nomeQuestao = questao.materiaNome;
        return nomeQuestao != null &&
            nomeMateria.isNotEmpty &&
            normalizar(nomeQuestao) == nomeMateria;
      }

      final sessoesDaMateria = sessoesAindaNaoAtribuidas
          .where(sessaoDestaMateria)
          .toList();
      final segundos = sessoesDaMateria.fold<int>(
        0,
        (total, sessao) => total + sessao.duracaoSegundos,
      );
      sessoesAindaNaoAtribuidas.removeWhere(sessaoDestaMateria);

      final questoesDaMateria = questoesAindaNaoAtribuidas
          .where(questaoDestaMateria)
          .toList();
      final resolvidas = questoesDaMateria.fold<int>(
        0,
        (total, questao) => total + questao.resolvidas,
      );
      final acertos = questoesDaMateria.fold<int>(
        0,
        (total, questao) => total + questao.acertos,
      );
      questoesAindaNaoAtribuidas.removeWhere(questaoDestaMateria);

      final topicosConcluidos = topicosDaMateria
          .where((topico) => topico.estudado == true)
          .length;

      final materiaUi = materia.toJson();
      materiaUi['_segundos'] = segundos;
      materiaUi['_resolvidas'] = resolvidas;
      materiaUi['_acertos'] = acertos;
      materiaUi['_topicosTotal'] = topicosDaMateria.length;
      materiaUi['_topicosConcluidos'] = topicosConcluidos;
      materiasParaUi.add(materiaUi);

      totalSegundosConcurso += segundos;
      totalResolvidasConcurso += resolvidas;
      totalAcertosConcurso += acertos;
      totalTopicosConcurso += topicosDaMateria.length;
      totalTopicosConcluidosConcurso += topicosConcluidos;
    }

    final segundosNaoAtribuidos = sessoesAindaNaoAtribuidas.fold<int>(
      0,
      (total, sessao) => total + sessao.duracaoSegundos,
    );
    totalSegundosConcurso += segundosNaoAtribuidos;

    for (final questao in questoesAindaNaoAtribuidas) {
      totalResolvidasConcurso += questao.resolvidas;
      totalAcertosConcurso += questao.acertos;
    }

    return EditalProcessadoData(
      materiasDesteConcurso: materiasParaUi,
      totalSegundosConcurso: totalSegundosConcurso,
      totalResolvidasConcurso: totalResolvidasConcurso,
      totalAcertosConcurso: totalAcertosConcurso,
      totalTopicosConcurso: totalTopicosConcurso,
      totalTopicosConcluidosConcurso: totalTopicosConcluidosConcurso,
      segundosNaoAtribuidos: segundosNaoAtribuidos,
      todosTopicos: todosTopicos.map((topico) => topico.toJson()).toList(),
      todosSubtopicos: todosSubtopicos
          .map((subtopico) => subtopico.toJson())
          .toList(),
      todasQuestoes: todasQuestoes.map((questao) => questao.toJson()).toList(),
    );
  }
}
