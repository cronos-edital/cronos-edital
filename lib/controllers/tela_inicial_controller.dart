import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../db/database_helper.dart';
import 'package:tracker_editais/servicos/streak_service.dart';
import 'package:tracker_editais/servicos/recordes_pessoais_service.dart';
import 'package:tracker_editais/servicos/ranking_materias_service.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';
import 'package:tracker_editais/servicos/estatisticas_concursos_service.dart';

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

    String? questoesJson = prefs.getString('ct_questoes');
    List<dynamic> questoesDecodificadas = questoesJson != null
        ? jsonDecode(questoesJson)
        : [];

    String? topicosJson = prefs.getString('ct_topicos');
    List<dynamic> topicosDecodificados = topicosJson != null
        ? jsonDecode(topicosJson)
        : [];

    int totalSegundosGerais = 0;
    int totalQuestoesGerais = 0;
    int totalAcertosGerais = 0;

    if (concursosDecodificados.isNotEmpty) {
      for (var s in sessoesDecodificadas) {
        totalSegundosGerais +=
            (int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0);
      }

      for (var q in questoesDecodificadas) {
        totalQuestoesGerais +=
            (int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0);
        totalAcertosGerais +=
            (int.tryParse(q['acertos']?.toString() ?? '0') ?? 0);
      }

      for (var c in concursosDecodificados) {
        String cId = c['id'].toString();

        var matsConcurso = materiasDecodificadas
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

        int topicosTotal = 0;
        int topicosConc = 0;
        Set<String> matsIds = matsConcurso
            .map((m) => m['id'].toString())
            .toSet();

        for (var t in topicosDecodificados) {
          if (t is Map && matsIds.contains((t['materiaId'] ?? '').toString())) {
            topicosTotal++;
            if (t['estudado'] == true) topicosConc++;
          }
        }
        c['total_topicos'] = topicosTotal;
        c['topicos_concluidos'] = topicosConc;

        int cSegundos = 0;
        for (var s in sessoesDecodificadas) {
          if ((s['concursoId'] ?? '').toString() == cId) {
            cSegundos +=
                (int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0);
          }
        }
        c['_segundosCalculados'] = cSegundos;

        int cRes = 0;
        int cAcertos = 0;
        for (var q in questoesDecodificadas) {
          if ((q['concursoId'] ?? '').toString() == cId) {
            cRes += (int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0);
            cAcertos += (int.tryParse(q['acertos']?.toString() ?? '0') ?? 0);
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
}
