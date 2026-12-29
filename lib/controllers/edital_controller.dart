import '../domain/models/concurso.dart';
import '../domain/models/materia_resumo.dart';
import '../domain/models/questao.dart';
import '../domain/models/sessao.dart';
import '../domain/models/subtopico.dart';
import '../domain/models/topico.dart';
import '../domain/repositories/domain_repository.dart';

class EditalProcessadoData {
  final List<MateriaResumo> materiasDesteConcurso;
  final int totalSegundosConcurso;
  final int totalResolvidasConcurso;
  final int totalAcertosConcurso;
  final int totalTopicosConcurso;
  final int totalTopicosConcluidosConcurso;
  final int segundosNaoAtribuidos;
  final List<Topico> todosTopicos;
  final List<Subtopico> todosSubtopicos;
  final List<Questao> todasQuestoes;

  const EditalProcessadoData({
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
  static Future<Concurso?> atualizarConfiguracoesData({
    required Concurso concurso,
    required bool preEdital,
    required DateTime? dataProva,
  }) async {
    final repository = await DomainRepository.create();
    return repository.atualizarConfiguracoesConcurso(
      concursoId: concurso.id,
      preEdital: preEdital,
      dataProva: dataProva,
    );
  }

  static Future<EditalProcessadoData> processarEdital(String concursoId) async {
    final repository = await DomainRepository.create();
    final todasMaterias = await repository.listarMaterias();
    final todosTopicos = await repository.listarTopicos();
    final todosSubtopicos = await repository.listarSubtopicos();
    final todasSessoes = await repository.listarSessoes();
    final todasQuestoes = await repository.listarQuestoes();

    final materiasDoConcurso =
        todasMaterias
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
    final materiasComResumo = <MateriaResumo>[];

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
      // Matérias vinculadas entre editais compartilham o tempo estudado: soma
      // também as sessões registradas nas equivalentes de OUTROS editais.
      final vinculoId = materia.extras['vinculoId']?.toString() ?? '';
      final idsEquivalentes = vinculoId.isEmpty
          ? const <String>{}
          : {
              for (final outra in todasMaterias)
                if (outra.id != materia.id &&
                    outra.concursoId != concursoId &&
                    outra.extras['vinculoId']?.toString() == vinculoId)
                  outra.id,
            };
      final segundosVinculados = idsEquivalentes.isEmpty
          ? 0
          : todasSessoes
                .where(
                  (sessao) =>
                      sessao.concursoId != concursoId &&
                      idsEquivalentes.contains(sessao.materiaId),
                )
                .fold<int>(
                  0,
                  (total, sessao) => total + sessao.duracaoSegundos,
                );
      final segundos =
          sessoesDaMateria.fold<int>(
            0,
            (total, sessao) => total + sessao.duracaoSegundos,
          ) +
          segundosVinculados;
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

      materiasComResumo.add(
        MateriaResumo(
          materia: materia,
          segundos: segundos,
          resolvidas: resolvidas,
          acertos: acertos,
          topicosTotal: topicosDaMateria.length,
          topicosConcluidos: topicosConcluidos,
        ),
      );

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
      materiasDesteConcurso: List<MateriaResumo>.unmodifiable(
        materiasComResumo,
      ),
      totalSegundosConcurso: totalSegundosConcurso,
      totalResolvidasConcurso: totalResolvidasConcurso,
      totalAcertosConcurso: totalAcertosConcurso,
      totalTopicosConcurso: totalTopicosConcurso,
      totalTopicosConcluidosConcurso: totalTopicosConcluidosConcurso,
      segundosNaoAtribuidos: segundosNaoAtribuidos,
      todosTopicos: todosTopicos,
      todosSubtopicos: todosSubtopicos,
      todasQuestoes: todasQuestoes,
    );
  }
}
