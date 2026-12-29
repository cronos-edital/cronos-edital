import '../log_utils.dart';
import '../servicos/recuperacao_materias_service.dart';
import '../servicos/vinculo_materias_service.dart';
import '../db/app_storage.dart';
import '../domain/models/concurso.dart';
import '../domain/models/concurso_resumo.dart';
import '../domain/models/simulado.dart';
import '../domain/repositories/domain_repository.dart';
import 'package:cronos_edital/servicos/streak_service.dart';
import 'package:cronos_edital/servicos/recordes_pessoais_service.dart';
import 'package:cronos_edital/servicos/ranking_materias_service.dart';
import 'package:cronos_edital/servicos/indicador_produtividade_service.dart';
import 'package:cronos_edital/servicos/xp_service.dart';
import 'package:cronos_edital/servicos/ciclo_estudos_service.dart';

class TelaInicialData {
  final List<ConcursoResumo> concursos;
  final int totalSegundosGerais;
  final int totalQuestoesGerais;
  final int totalAcertosGerais;
  final StreakInfo? streak;
  final List<RecordePessoal> destaques;
  final SugestaoPreditiva? sugestao;
  final List<RankingMateria> rankingMaterias;
  final IndicadorProdutividade? indicadorProdutividade;
  final int xpTotal;
  final List<BlocoCiclo> cicloEstudos;
  final int minutosCicloEstudos;

  const TelaInicialData({
    required this.concursos,
    required this.totalSegundosGerais,
    required this.totalQuestoesGerais,
    required this.totalAcertosGerais,
    required this.streak,
    required this.destaques,
    required this.sugestao,
    required this.rankingMaterias,
    required this.indicadorProdutividade,
    required this.xpTotal,
    required this.cicloEstudos,
    required this.minutosCicloEstudos,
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
    await _recuperarMateriasOrfas();
    await _mesclarCopiasDeVinculoAntigo();
    final repository = await DomainRepository.create();
    final concursos = await repository.listarConcursos();
    final materias = await repository.listarMaterias();
    final sessoes = await repository.listarSessoes();
    final questoes = await repository.listarQuestoes();
    final topicos = await repository.listarTopicos();
    final simulados = await repository.listarSimulados();

    final materiasPorConcurso = <String, int>{};
    final concursoPorMateria = <String, String>{};
    final topicosPorConcurso = <String, int>{};
    final topicosConcluidosPorConcurso = <String, int>{};
    final segundosPorConcurso = <String, int>{};
    final questoesPorConcurso = <String, int>{};
    final acertosPorConcurso = <String, int>{};
    var totalSegundosGerais = 0;
    var totalQuestoesGerais = 0;
    var totalAcertosGerais = 0;

    for (final materia in materias) {
      materiasPorConcurso.update(
        materia.concursoId,
        (total) => total + 1,
        ifAbsent: () => 1,
      );
      concursoPorMateria[materia.id] = materia.concursoId;
    }

    for (final topico in topicos) {
      final concursoId = concursoPorMateria[topico.materiaId];
      if (concursoId == null) continue;
      topicosPorConcurso.update(
        concursoId,
        (total) => total + 1,
        ifAbsent: () => 1,
      );
      if (topico.estudado == true) {
        topicosConcluidosPorConcurso.update(
          concursoId,
          (total) => total + 1,
          ifAbsent: () => 1,
        );
      }
    }

    // Matérias vinculadas entre editais compartilham o tempo estudado: a
    // sessão também conta para os OUTROS editais que têm a matéria equivalente
    // (mas só uma vez no total geral).
    final materiaPorId = {for (final m in materias) m.id: m};
    final concursosPorVinculo = <String, Set<String>>{};
    for (final materia in materias) {
      final vinculoId = materia.extras['vinculoId']?.toString() ?? '';
      if (vinculoId.isEmpty) continue;
      concursosPorVinculo
          .putIfAbsent(vinculoId, () => <String>{})
          .add(materia.concursoId);
    }

    for (final sessao in sessoes) {
      totalSegundosGerais += sessao.duracaoSegundos;
      final concursoId = sessao.concursoId;
      final creditados = <String>{concursoId};
      final vinculoId =
          materiaPorId[sessao.materiaId]?.extras['vinculoId']?.toString() ?? '';
      if (vinculoId.isNotEmpty) {
        creditados.addAll(concursosPorVinculo[vinculoId] ?? const {});
      }
      for (final creditado in creditados) {
        segundosPorConcurso.update(
          creditado,
          (total) => total + sessao.duracaoSegundos,
          ifAbsent: () => sessao.duracaoSegundos,
        );
      }
    }

    for (final questao in questoes) {
      totalQuestoesGerais += questao.resolvidas;
      totalAcertosGerais += questao.acertos;
      final concursoId = questao.concursoId;
      if (concursoId == null) continue;
      questoesPorConcurso.update(
        concursoId,
        (total) => total + questao.resolvidas,
        ifAbsent: () => questao.resolvidas,
      );
      acertosPorConcurso.update(
        concursoId,
        (total) => total + questao.acertos,
        ifAbsent: () => questao.acertos,
      );
    }

    final resumos = List<ConcursoResumo>.unmodifiable(
      concursos.map(
        (concurso) => ConcursoResumo(
          concurso: concurso,
          totalMaterias: materiasPorConcurso[concurso.id] ?? 0,
          totalTopicos: topicosPorConcurso[concurso.id] ?? 0,
          topicosConcluidos: topicosConcluidosPorConcurso[concurso.id] ?? 0,
          segundosCalculados: segundosPorConcurso[concurso.id] ?? 0,
          questoesCalculadas: questoesPorConcurso[concurso.id] ?? 0,
          acertosCalculados: acertosPorConcurso[concurso.id] ?? 0,
        ),
      ),
    );

    final streak = await StreakService.obterEAtualizar();
    final destaques = await RecordesPessoaisService.obterDestaques();
    final sugestao = await RecordesPessoaisService.obterSugestaoHoje();
    final ranking = await RankingMateriasService.obterTop(limite: 5);
    final indicadorProdutividade = IndicadorProdutividadeService.calcular(
      sessoes,
    );
    final xpTotal = XpService.calcular(sessoes: sessoes, simulados: simulados);
    final prefs = await AppStorage.getInstance();
    final minutosCiclo =
        prefs.getInt(_kMinutosCicloEstudos) ?? _minutosCicloPadrao;
    final ciclo = CicloEstudosService.gerar(
      materias: materias,
      questoes: questoes,
      minutosDisponiveisPorDia: minutosCiclo,
    );

    return TelaInicialData(
      concursos: resumos,
      totalSegundosGerais: totalSegundosGerais,
      totalQuestoesGerais: totalQuestoesGerais,
      totalAcertosGerais: totalAcertosGerais,
      streak: streak,
      destaques: destaques,
      sugestao: sugestao,
      rankingMaterias: ranking,
      indicadorProdutividade: indicadorProdutividade,
      xpTotal: xpTotal,
      cicloEstudos: ciclo,
      minutosCicloEstudos: minutosCiclo,
    );
  }

  static const String _kMinutosCicloEstudos = 'ct_ciclo_estudos_minutos_dia';
  static const int _minutosCicloPadrao = 120;

  /// Atualiza o tempo diário disponível para o ciclo de estudos. Chamar de
  /// novo [carregarDadosCompletos] depois regenera o ciclo com o novo
  /// total (issue #32: "usuário pode regenerar o ciclo manualmente").
  /// Une as cópias que o vínculo antigo deixou duplicadas dentro de um edital.
  /// Nunca bloqueia a tela inicial: em caso de erro só registra.
  static Future<void> _recuperarMateriasOrfas() async {
    try {
      await RecuperacaoMateriasService.recuperarOrfas();
    } catch (e, st) {
      logErroTratado('TelaInicialController._recuperarMateriasOrfas', e, st);
    }
  }

  static Future<void> _mesclarCopiasDeVinculoAntigo() async {
    try {
      await VinculoMateriasService.mesclarCopiasDuplicadas();
    } catch (e, st) {
      logErroTratado(
        'TelaInicialController._mesclarCopiasDeVinculoAntigo',
        e,
        st,
      );
    }
  }

  static Future<void> atualizarMinutosCicloEstudos(int minutos) async {
    final prefs = await AppStorage.getInstance();
    await prefs.setInt(_kMinutosCicloEstudos, minutos);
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
