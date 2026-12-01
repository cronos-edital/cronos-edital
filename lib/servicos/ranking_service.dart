import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/sessao.dart';
import '../domain/models/simulado.dart';

/// Os únicos números que o ranking envia (#38).
class MetricasSemanais {
  const MetricasSemanais({
    required this.minutos,
    required this.acertos,
    required this.questoes,
  });

  final int minutos;
  final int acertos;
  final int questoes;
}

/// Tetos aceitos pelo servidor.
const int _maximoMinutos = 6720;
const int _maximoQuestoes = 2000;

/// Soma o estudo do concurso na semana ISO corrente (segunda a domingo, UTC,
/// como no servidor).
MetricasSemanais calcularMetricasSemanais({
  required String concursoId,
  required Iterable<Sessao> sessoes,
  required Iterable<Simulado> simulados,
  required DateTime agora,
}) {
  final utc = agora.toUtc();
  final inicio = DateTime.utc(utc.year, utc.month, utc.day - (utc.weekday - 1));
  final fim = inicio.add(const Duration(days: 7));
  bool naSemana(DateTime data) {
    final dia = DateTime.utc(data.year, data.month, data.day);
    return !dia.isBefore(inicio) && dia.isBefore(fim);
  }

  var segundos = 0;
  for (final sessao in sessoes) {
    final data = DateTime.tryParse(sessao.data);
    if (sessao.concursoId == concursoId &&
        data != null &&
        naSemana(data) &&
        sessao.duracaoSegundos > 0) {
      segundos += sessao.duracaoSegundos;
    }
  }
  var acertos = 0;
  var questoes = 0;
  for (final simulado in simulados) {
    final certos = simulado.extras['acertos'];
    final total = simulado.extras['total'];
    if (simulado.concursoId == concursoId &&
        naSemana(simulado.criadoEm) &&
        certos is int &&
        total is int &&
        certos >= 0 &&
        certos <= total) {
      acertos += certos;
      questoes += total;
    }
  }
  final totalQuestoes = min(questoes, _maximoQuestoes);
  return MetricasSemanais(
    minutos: min(segundos ~/ 60, _maximoMinutos),
    acertos: min(acertos, totalQuestoes),
    questoes: totalQuestoes,
  );
}

/// Consentimento e identificador próprio do ranking, sem ligação com a licença.
class ParticipacaoRanking {
  const ParticipacaoRanking({required this.id, required this.apelido});

  final String id;
  final String apelido;

  static const _chaveId = 'ct_ranking_participante';
  static const _chaveApelido = 'ct_ranking_apelido';

  static Future<ParticipacaoRanking?> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_chaveId);
    final apelido = prefs.getString(_chaveApelido);
    return id == null || apelido == null
        ? null
        : ParticipacaoRanking(id: id, apelido: apelido);
  }

  static Future<ParticipacaoRanking> entrar(
    String apelido, {
    Random? sorteio,
  }) async {
    final gerador = sorteio ?? Random.secure();
    final id = List.generate(
      16,
      (_) => gerador.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chaveId, id);
    await prefs.setString(_chaveApelido, apelido);
    return ParticipacaoRanking(id: id, apelido: apelido);
  }

  static Future<void> esquecer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chaveId);
    await prefs.remove(_chaveApelido);
  }
}
