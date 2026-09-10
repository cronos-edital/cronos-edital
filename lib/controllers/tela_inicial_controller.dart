import 'dart:convert';
import '../db/app_storage.dart';
import '../db/database_helper.dart';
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
    final prefs = await AppStorage.getInstance();

    final concursosDecodificados = await DatabaseHelper.instance.getConcursos();
    final db = await DatabaseHelper.instance.database;
    final materiasRaw = await db.query('materias');
    final materiasDecodificadas = materiasRaw
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final sessoesDecodificadas = await DatabaseHelper.instance.getSessoes();

    final questoesJson = prefs.getString('ct_questoes');
    final List<dynamic> questoesDecodificadas = questoesJson != null
        ? jsonDecode(questoesJson)
        : [];

    final topicosJson = prefs.getString('ct_topicos');
    final List<dynamic> topicosDecodificados = topicosJson != null
        ? jsonDecode(topicosJson)
        : [];

    var totalSegundosGerais = 0;
    var totalQuestoesGerais = 0;
    var totalAcertosGerais = 0;

    if (concursosDecodificados.isNotEmpty) {
      for (final s in sessoesDecodificadas) {
        totalSegundosGerais +=
            int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
      }

      for (final q in questoesDecodificadas) {
        totalQuestoesGerais +=
            int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
        totalAcertosGerais +=
            int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
      }

      for (final c in concursosDecodificados) {
        final cId = c['id'].toString();

        final matsConcurso = materiasDecodificadas
            .where(
              (m) =>
                  (m['concursoId'] ??
                          m['concurso_id'] ??
                          m['id_concurso'] ??
                          '')
                      .toString() ==
                  cId,
            )
            .toList();
        c['total_materias'] = matsConcurso.length;

        var topicosTotal = 0;
        var topicosConc = 0;
        final matsIds = matsConcurso.map((m) => m['id'].toString()).toSet();

        for (final t in topicosDecodificados) {
          if (t is Map && matsIds.contains((t['materiaId'] ?? '').toString())) {
            topicosTotal++;
            if (t['estudado'] == true) topicosConc++;
          }
        }
        c['total_topicos'] = topicosTotal;
        c['topicos_concluidos'] = topicosConc;

        var cSegundos = 0;
        for (final s in sessoesDecodificadas) {
          if ((s['concursoId'] ?? '').toString() == cId) {
            cSegundos +=
                int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
          }
        }
        c['_segundosCalculados'] = cSegundos;

        var cRes = 0;
        var cAcertos = 0;
        for (final q in questoesDecodificadas) {
          if ((q['concursoId'] ?? '').toString() == cId) {
            cRes += int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
            cAcertos += int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
          }
        }
        c['_questoesCalculadas'] = cRes;
        c['_acertosCalculados'] = cAcertos;
      }
    }

    final streak = await StreakService.obterEAtualizar();
    final destaques = await RecordesPessoaisService.obterDestaques();
    final sugestao = await RecordesPessoaisService.obterSugestaoHoje();
    final ranking = await RankingMateriasService.obterTop(limite: 5);
    final infoLicenca = await LicencaService.obterInfoLicenca();

    return TelaInicialData(
      concursos: concursosDecodificados,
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
