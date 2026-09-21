import 'dart:convert';
import '../db/app_storage.dart';
import '../domain/repositories/domain_repository.dart';
import '../log_utils.dart';
import 'package:tracker_editais/servicos/streak_service.dart';
import 'package:tracker_editais/servicos/recordes_pessoais_service.dart';
import 'package:tracker_editais/servicos/ranking_materias_service.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';

class TelaInicialData {
  final List<dynamic> concursos;
  final int totalSegundosGerais;
  final int totalQuestoesGerais;
  final int totalAcertosGerais;
  final StreakInfo? streak;
  final List<RecordePessoal> destaques;
  final SugestaoPreditiva? sugestao;
  final List<RankingMateria> rankingMaterias;
  final InfoLicenca? infoLicenca;

  TelaInicialData({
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
  final Map<String, Map<String, dynamic>> concursosPorId;
  final Map<String, List<Map<String, dynamic>>> simuladosPorConcurso;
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

    final concursosParaUi = concursos.map((concurso) => concurso.toJson()).toList();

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

    for (var index = 0; index < concursos.length; index++) {
      final concurso = concursos[index];
      final concursoUi = concursosParaUi[index];
      final materiasDoConcurso = materias
          .where((materia) => materia.concursoId == concurso.id)
          .toList();

      concursoUi['total_materias'] = materiasDoConcurso.length;

      final materiaIds = materiasDoConcurso.map((materia) => materia.id).toSet();
      final topicosDoConcurso = topicos
          .where((topico) => materiaIds.contains(topico.materiaId))
          .toList();

      concursoUi['total_topicos'] = topicosDoConcurso.length;
      concursoUi['topicos_concluidos'] = topicosDoConcurso
          .where((topico) => topico.estudado == true)
          .length;

      final segundosDoConcurso = sessoes
          .where((sessao) => sessao.concursoId == concurso.id)
          .fold<int>(0, (total, sessao) => total + sessao.duracaoSegundos);
      concursoUi['_segundosCalculados'] = segundosDoConcurso;

      final questoesDoConcurso = questoes.where(
        (questao) => questao.concursoId == concurso.id,
      );
      concursoUi['_questoesCalculadas'] = questoesDoConcurso.fold<int>(
        0,
        (total, questao) => total + questao.resolvidas,
      );
      concursoUi['_acertosCalculados'] = questoesDoConcurso.fold<int>(
        0,
        (total, questao) => total + questao.acertos,
      );
    }

    final streak = await StreakService.obterEAtualizar();
    final destaques = await RecordesPessoaisService.obterDestaques();
    final sugestao = await RecordesPessoaisService.obterSugestaoHoje();
    final ranking = await RankingMateriasService.obterTop(limite: 5);
    final infoLicenca = await LicencaService.obterInfoLicenca();

    return TelaInicialData(
      concursos: concursosParaUi,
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
    List<dynamic> concursos,
  ) async {
    final prefs = await AppStorage.getInstance();
    final simuladosJson = prefs.getString('ct_simulados');
    final simulados = <Map<String, dynamic>>[];

    if (simuladosJson != null && simuladosJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(simuladosJson);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) simulados.add(Map<String, dynamic>.from(item));
          }
        }
      } catch (e) {
        logErroTratado('TelaInicialController.carregarSimuladosAgrupados', e);
      }
    }

    final concursosPorId = <String, Map<String, dynamic>>{};
    for (final concurso in concursos) {
      if (concurso is Map) {
        final mapa = Map<String, dynamic>.from(concurso);
        concursosPorId[(mapa['id'] ?? '').toString()] = mapa;
      }
    }

    final simuladosPorConcurso = <String, List<Map<String, dynamic>>>{};
    for (final simulado in simulados) {
      final concursoId =
          (simulado['concursoId'] ?? simulado['concurso_id'] ?? '').toString();
      if (concursoId.isEmpty) continue;
      simuladosPorConcurso
          .putIfAbsent(concursoId, () => <Map<String, dynamic>>[])
          .add(simulado);
    }

    final concursoIdsOrdenados = simuladosPorConcurso.keys.toList()
      ..sort((a, b) {
        final nomeA =
            (concursosPorId[a]?['titulo'] ?? concursosPorId[a]?['nome'] ?? 'Edital')
                .toString();
        final nomeB =
            (concursosPorId[b]?['titulo'] ?? concursosPorId[b]?['nome'] ?? 'Edital')
                .toString();
        return nomeA.toLowerCase().compareTo(nomeB.toLowerCase());
      });

    return SimuladosAgrupadosData(
      concursosPorId: concursosPorId,
      simuladosPorConcurso: simuladosPorConcurso,
      concursoIdsOrdenados: concursoIdsOrdenados,
    );
  }

  static Future<bool> alterarContarEstatisticas(
    String concursoId,
    bool valor,
  ) async {
    final prefs = await AppStorage.getInstance();
    final json = prefs.getString('ct_concursos');
    if (json == null || json.isEmpty) return false;

    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return false;

      final index = decoded.indexWhere(
        (item) => item is Map && item['id'].toString() == concursoId,
      );
      if (index < 0) return false;

      final atualizado = Map<String, dynamic>.from(decoded[index] as Map);
      atualizado['contarEstatisticas'] = valor;
      decoded[index] = atualizado;

      await prefs.setString('ct_concursos', jsonEncode(decoded));
      return true;
    } catch (e) {
      logErroTratado('TelaInicialController.alterarContarEstatisticas', e);
      return false;
    }
  }
}
