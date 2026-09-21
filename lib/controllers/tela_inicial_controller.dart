import '../domain/models/concurso.dart';
import '../domain/models/concurso_resumo.dart';
import '../domain/models/simulado.dart';
import '../domain/repositories/domain_repository.dart';
import 'package:tracker_editais/servicos/streak_service.dart';
import 'package:tracker_editais/servicos/recordes_pessoais_service.dart';
import 'package:tracker_editais/servicos/ranking_materias_service.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';

class TelaInicialData {
  final List<ConcursoResumo> concursos;
  final int totalSegundosGerais;
  final int totalQuestoesGerais;
  final int totalAcertosGerais;
  final StreakInfo? streak;
  final List<RecordePessoal> destaques;
  final SugestaoPreditiva? sugestao;
  final List<RankingMateria> rankingMaterias;
  final InfoLicenca? infoLicenca;

  const TelaInicialData({
    required this.concursos,
    required this.totalSegundosGerais,
    required this.totalQuestoesGerais,
    required this.totalAcertosGerais,
    required this.streak,
    required this.destaques,
    required this.sugestao,
    required this.rankingMaterias,
    required this.infoLicenca,
  });
}

class SimuladosAgrupadosData {
  final Map<String, Concurso> concursosPorId;
  final Map<String, List<Simulado>> simuladosPorConcurso;
  final List<String> concursoIdsOrdenados;

  const SimuladosAgrupadosData({
    required this.concursosPorId,
    required this.simuladosPorConcurso,
    required this.concursoIdsOrdenados,
  });
}

class TelaInicialController {
  static Future<TelaInicialData> carregarDadosCompletos() async {
    final repository = await DomainRepository.create();
    final concursos = await repository.listarConcursos();
    final materias = await repository.listarMaterias();
    final sessoes = await repository.listarSessoes();
    final questoes = await repository.listarQuestoes();
    final topicos = await repository.listarTopicos();

    final resumos = <ConcursoResumo>[];
    var totalSegundosGerais = 0;
    var totalQuestoesGerais = 0;
    var totalAcertosGerais = 0;

    for (final sessao in sessoes) {
      totalSegundosGerais += sessao.duracaoSegundos;
    }

    for (final questao in questoes) {
      totalQuestoesGerais += questao.resolvidas;
      totalAcertosGerais += questao.acertos;
    }

    for (final concurso in concursos) {
      final materiasDoConcurso = materias
          .where((materia) => materia.concursoId == concurso.id)
          .toList();
      final materiaIds = materiasDoConcurso
          .map((materia) => materia.id)
          .toSet();
      final topicosDoConcurso = topicos
          .where((topico) => materiaIds.contains(topico.materiaId))
          .toList();
      final segundosDoConcurso = sessoes
          .where((sessao) => sessao.concursoId == concurso.id)
          .fold<int>(0, (total, sessao) => total + sessao.duracaoSegundos);
      final questoesDoConcurso = questoes
          .where((questao) => questao.concursoId == concurso.id)
          .toList();

      resumos.add(
        ConcursoResumo(
          concurso: concurso,
          totalMaterias: materiasDoConcurso.length,
          totalTopicos: topicosDoConcurso.length,
          topicosConcluidos: topicosDoConcurso
              .where((topico) => topico.estudado == true)
              .length,
          segundosCalculados: segundosDoConcurso,
          questoesCalculadas: questoesDoConcurso.fold<int>(
            0,
            (total, questao) => total + questao.resolvidas,
          ),
          acertosCalculados: questoesDoConcurso.fold<int>(
            0,
            (total, questao) => total + questao.acertos,
          ),
        ),
      );
    }

    final streak = await StreakService.obterEAtualizar();
    final destaques = await RecordesPessoaisService.obterDestaques();
    final sugestao = await RecordesPessoaisService.obterSugestaoHoje();
    final ranking = await RankingMateriasService.obterTop(limite: 5);
    final infoLicenca = await LicencaService.obterInfoLicenca();

    return TelaInicialData(
      concursos: List<ConcursoResumo>.unmodifiable(resumos),
      totalSegundosGerais: totalSegundosGerais,
      totalQuestoesGerais: totalQuestoesGerais,
      totalAcertosGerais: totalAcertosGerais,
      streak: streak,
      destaques: destaques,
      sugestao: sugestao,
      rankingMaterias: ranking,
      infoLicenca: infoLicenca,
    );
  }

  static Future<SimuladosAgrupadosData> carregarSimuladosAgrupados(
    List<ConcursoResumo> concursos,
  ) async {
    final repository = await DomainRepository.create();
    final simulados = await repository.listarSimulados();
    final concursosPorId = <String, Concurso>{
      for (final resumo in concursos) resumo.id: resumo.concurso,
    };
    final simuladosPorConcurso = <String, List<Simulado>>{};

    for (final simulado in simulados) {
      simuladosPorConcurso
          .putIfAbsent(simulado.concursoId, () => <Simulado>[])
          .add(simulado);
    }

    for (final lista in simuladosPorConcurso.values) {
      lista.sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
    }

    final concursoIdsOrdenados = simuladosPorConcurso.keys.toList()
      ..sort((a, b) {
        final nomeA = concursosPorId[a]?.nome ?? 'Edital';
        final nomeB = concursosPorId[b]?.nome ?? 'Edital';
        return nomeA.toLowerCase().compareTo(nomeB.toLowerCase());
      });

    return SimuladosAgrupadosData(
      concursosPorId: Map.unmodifiable(concursosPorId),
      simuladosPorConcurso: Map.unmodifiable({
        for (final entry in simuladosPorConcurso.entries)
          entry.key: List<Simulado>.unmodifiable(entry.value),
      }),
      concursoIdsOrdenados: List<String>.unmodifiable(concursoIdsOrdenados),
    );
  }

  static Future<bool> alterarContarEstatisticas(
    String concursoId,
    bool valor,
  ) async {
    final repository = await DomainRepository.create();
    final atualizado = await repository.atualizarContarEstatisticas(
      concursoId: concursoId,
      valor: valor,
    );
    return atualizado != null;
  }
}
