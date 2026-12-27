import '../app_theme.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';

/// Serviço para gerenciar progresso e análises de simulados
/// Fornece métricas de desempenho, tendências e recomendações
class SimuladosProgressoService {
  /// Dados consolidados de um simulado
  static Future<SimuladoCompleto?> obterSimulado(String simuladoId) async {
    final prefs = await AppStorage.getInstance();
    final json = prefs.getString('ct_simulados');
    if (json == null) return null;

    try {
      final lista = jsonDecode(json) as List;
      final sim = lista.firstWhere(
        (s) => (s['id'] ?? '').toString() == simuladoId,
        orElse: () => null,
      );
      if (sim == null) return null;

      return _converterParaSimuladoCompleto(sim);
    } catch (e) {
      // Dado salvo em formato antigo ou corrompido: trata como "simulado
      // não encontrado" em vez de derrubar a tela.
      logErroTratado('SimuladosProgressoService.obterSimulado', e);
      return null;
    }
  }

  /// Obtém todos os simulados de um concurso com análises
  static Future<List<SimuladoCompleto>> obterSimuladosPorConcurso(
    String concursoId,
  ) async {
    final prefs = await AppStorage.getInstance();
    final json = prefs.getString('ct_simulados');
    if (json == null) return [];

    try {
      final lista = jsonDecode(json) as List;
      final resultado = lista
          .where((s) => (s['concursoId'] ?? '').toString() == concursoId)
          .map((s) => _converterParaSimuladoCompleto(s as Map<String, dynamic>))
          .toList();
      resultado.sort((a, b) => b.data.compareTo(a.data));
      return resultado;
    } catch (e) {
      // Lista salva corrompida ou em formato antigo: trata como vazia para
      // não travar as estatísticas do concurso.
      logErroTratado('SimuladosProgressoService.obterSimuladosPorConcurso', e);
      return [];
    }
  }

  /// Calcula estatísticas gerais de simulados de um concurso
  static Future<EstatisticasSimulado> obterEstatisticas(
    String concursoId,
  ) async {
    final simulados = await obterSimuladosPorConcurso(concursoId);
    if (simulados.isEmpty) {
      return EstatisticasSimulado(
        totalSimulados: 0,
        mediaGeral: 0,
        notaMaior: 0,
        notaMenor: 0,
        tendencia: TendenciaProgresso.estavel,
        mediaUltimos3: 0,
      );
    }

    final notas = simulados.map((s) => s.notaGeral).toList();
    final media = notas.reduce((a, b) => a + b) / notas.length;
    final maiorNota = notas.reduce((a, b) => a > b ? a : b);
    final menorNota = notas.reduce((a, b) => a < b ? a : b);

    // Calcular tendência (últimos 3 simulados)
    final ultimos3 = simulados.take(3).toList();
    final tendencia = _calcularTendencia(ultimos3);
    final mediaUltimos3 = ultimos3.isNotEmpty
        ? ultimos3.map((s) => s.notaGeral).reduce((a, b) => a + b) /
              ultimos3.length
        : media;

    return EstatisticasSimulado(
      totalSimulados: simulados.length,
      mediaGeral: media,
      notaMaior: maiorNota,
      notaMenor: menorNota,
      tendencia: tendencia,
      mediaUltimos3: mediaUltimos3,
    );
  }

  /// Análise detalhada por matéria
  static Future<List<AnaliseMateria>> obterAnalisesPorMateria(
    String concursoId,
  ) async {
    final prefs = await AppStorage.getInstance();
    final simuladosJson = prefs.getString('ct_simulados');
    final materiasJson = prefs.getString('ct_materias');

    List<Map<String, dynamic>> simulados = [];
    List<Map<String, dynamic>> materias = [];

    if (simuladosJson != null) {
      try {
        final lista = jsonDecode(simuladosJson) as List;
        simulados = lista
            .whereType<Map>()
            .where((s) => (s['concursoId'] ?? '').toString() == concursoId)
            .cast<Map<String, dynamic>>()
            .toList();
      } catch (e) {
        // Cache local de simulados corrompido: segue com lista vazia — a
        // análise por matéria mostra "sem dados" em vez de travar.
        logErroTratado(
          'SimuladosProgressoService.obterAnalisesPorMateria[simulados]',
          e,
        );
      }
    }

    if (materiasJson != null) {
      try {
        final lista = jsonDecode(materiasJson) as List;
        materias = lista
            .whereType<Map>()
            .where(
              (m) =>
                  (m['concursoId'] ??
                          m['concurso_id'] ??
                          m['id_concurso'] ??
                          '')
                      .toString() ==
                  concursoId,
            )
            .cast<Map<String, dynamic>>()
            .toList();
      } catch (e) {
        // Cache local de matérias corrompido: segue com lista vazia pelo
        // mesmo motivo do bloco de simulados acima.
        logErroTratado(
          'SimuladosProgressoService.obterAnalisesPorMateria[materias]',
          e,
        );
      }
    }

    final analises = <AnaliseMateria>[];

    for (final materia in materias) {
      final materiaId = materia['id'].toString();
      final notasPorMateria = <double>[];

      for (final sim in simulados) {
        final notasMap = (sim['notasMaterias'] is Map)
            ? Map.from(sim['notasMaterias'])
            : {};
        if (notasMap.containsKey(materiaId)) {
          final nota = double.tryParse(notasMap[materiaId].toString());
          if (nota != null) notasPorMateria.add(nota);
        }
      }

      if (notasPorMateria.isNotEmpty) {
        final media =
            notasPorMateria.reduce((a, b) => a + b) / notasPorMateria.length;
        final maior = notasPorMateria.reduce((a, b) => a > b ? a : b);
        final menor = notasPorMateria.reduce((a, b) => a < b ? a : b);
        final variacao = maior - menor;

        analises.add(
          AnaliseMateria(
            materiaId: materiaId,
            materiaNome: materia['nome']?.toString() ?? 'Matéria',
            media: media,
            maiorNota: maior,
            menorNota: menor,
            totalSimulados: notasPorMateria.length,
            variacao: variacao,
            isForta: media >= 70,
            isFraca: media < 50,
          ),
        );
      }
    }

    // Ordenar por média (do menor para maior, para priorizar fraco)
    analises.sort((a, b) => a.media.compareTo(b.media));
    return analises;
  }

  /// Comparação com banco anterior (simulados de outro concurso similar)
  static Future<ComparacaoConcursos?> compararComBanco(
    String concursoAtualId,
    String? concursoBancoId,
  ) async {
    if (concursoBancoId == null) return null;

    final atual = await obterEstatisticas(concursoAtualId);
    final banco = await obterEstatisticas(concursoBancoId);

    final diferencaMedia = atual.mediaGeral - banco.mediaGeral;
    final melhoria = diferencaMedia > 0;

    return ComparacaoConcursos(
      mediaAtual: atual.mediaGeral,
      mediaBanco: banco.mediaGeral,
      diferencaPercentual: diferencaMedia,
      melhoria: melhoria,
      maiorEvoluacao: atual.mediaUltimos3 - banco.mediaUltimos3,
    );
  }

  /// Recomendações baseadas no progresso
  static Future<List<Recomendacao>> obterRecomendacoes(
    String concursoId,
  ) async {
    final recomendacoes = <Recomendacao>[];
    final stats = await obterEstatisticas(concursoId);
    final analises = await obterAnalisesPorMateria(concursoId);

    // Recomendação 1: Foco em matérias fracas
    final fracas = analises.where((a) => a.isFraca).toList();
    if (fracas.isNotEmpty) {
      fracas.sort((a, b) => a.media.compareTo(b.media));
      recomendacoes.add(
        Recomendacao(
          titulo: '🎯 Reforçar matérias fracas',
          descricao:
              '${fracas.first.materiaNome} está com ${fracas.first.media.toStringAsFixed(1)}%. Aumente o tempo de estudo!',
          prioridade: 1,
          tipo: TipoRecomendacao.reforcar,
        ),
      );
    }

    // Recomendação 2: Tendência
    if (stats.tendencia == TendenciaProgresso.decrescente) {
      recomendacoes.add(
        Recomendacao(
          titulo: '⚠️ Desempenho em queda',
          descricao:
              'Suas notas nos últimos simulados diminuíram. Revise sua estratégia de estudo.',
          prioridade: 1,
          tipo: TipoRecomendacao.alertar,
        ),
      );
    } else if (stats.tendencia == TendenciaProgresso.crescente) {
      recomendacoes.add(
        Recomendacao(
          titulo: '✨ Excelente evolução!',
          descricao:
              'Suas notas estão crescendo! Continue assim — você está no caminho certo.',
          prioridade: 2,
          tipo: TipoRecomendacao.motivar,
        ),
      );
    }

    // Recomendação 3: Volume
    if (stats.totalSimulados < 3) {
      recomendacoes.add(
        Recomendacao(
          titulo: '📊 Faça mais simulados',
          descricao:
              'Você tem apenas ${stats.totalSimulados} simulado(s). Realize mais para ter dados confiáveis.',
          prioridade: 2,
          tipo: TipoRecomendacao.sugerir,
        ),
      );
    }

    return recomendacoes;
  }

  static TendenciaProgresso _calcularTendencia(List<SimuladoCompleto> ultimos) {
    if (ultimos.length < 2) return TendenciaProgresso.estavel;

    final notas = ultimos.map((s) => s.notaGeral).toList();
    int crescente = 0;
    int decrescente = 0;

    for (int i = 0; i < notas.length - 1; i++) {
      if (notas[i] > notas[i + 1]) {
        decrescente++;
      } else if (notas[i] < notas[i + 1]) {
        crescente++;
      }
    }

    if (crescente > decrescente) {
      return TendenciaProgresso.crescente;
    } else if (decrescente > crescente) {
      return TendenciaProgresso.decrescente;
    }
    return TendenciaProgresso.estavel;
  }

  static SimuladoCompleto _converterParaSimuladoCompleto(
    Map<String, dynamic> sim,
  ) {
    final notasMateriasMap = (sim['notasMaterias'] is Map)
        ? Map<String, double>.from(
            (sim['notasMaterias'] as Map).map(
              (k, v) =>
                  MapEntry(k.toString(), double.tryParse(v.toString()) ?? 0),
            ),
          )
        : <String, double>{};

    final dataStr = sim['criadoEm']?.toString() ?? '';
    DateTime data = DateTime.now();
    try {
      if (dataStr.isNotEmpty) {
        data = DateTime.parse(dataStr);
      }
    } catch (e) {
      // Data salva em formato inesperado: mantém `data = DateTime.now()`
      // já atribuído acima como fallback seguro.
      logErroTratado(
        'SimuladosProgressoService._converterParaSimuladoCompleto',
        e,
      );
    }

    return SimuladoCompleto(
      id: sim['id']?.toString() ?? '',
      concursoId: sim['concursoId']?.toString() ?? '',
      nome: sim['nome']?.toString() ?? 'Simulado',
      notaGeral: double.tryParse(sim['pct']?.toString() ?? '0') ?? 0,
      data: data,
      observacoes: sim['obs']?.toString() ?? '',
      notasPorMateria: notasMateriasMap,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELOS
// ─────────────────────────────────────────────────────────────────────────────

enum TendenciaProgresso { crescente, decrescente, estavel }

enum TipoRecomendacao { reforcar, alertar, motivar, sugerir }

/// Dados completos de um simulado
class SimuladoCompleto {
  final String id;
  final String concursoId;
  final String nome;
  final double notaGeral;
  final DateTime data;
  final String observacoes;
  final Map<String, double> notasPorMateria;

  SimuladoCompleto({
    required this.id,
    required this.concursoId,
    required this.nome,
    required this.notaGeral,
    required this.data,
    required this.observacoes,
    required this.notasPorMateria,
  });

  String get dataFormatada {
    return '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year}';
  }

  bool get foiBem => notaGeral >= 70;
}

/// Estatísticas agregadas de simulados
class EstatisticasSimulado {
  final int totalSimulados;
  final double mediaGeral;
  final double notaMaior;
  final double notaMenor;
  final TendenciaProgresso tendencia;
  final double mediaUltimos3;

  EstatisticasSimulado({
    required this.totalSimulados,
    required this.mediaGeral,
    required this.notaMaior,
    required this.notaMenor,
    required this.tendencia,
    required this.mediaUltimos3,
  });

  String get statusEmojis {
    if (mediaGeral >= 80) return '🟢';
    if (mediaGeral >= 60) return '🟡';
    return '🔴';
  }

  bool get temDados => totalSimulados > 0;
}

/// Análise de desempenho por matéria
class AnaliseMateria {
  final String materiaId;
  final String materiaNome;
  final double media;
  final double maiorNota;
  final double menorNota;
  final int totalSimulados;
  final double variacao;
  final bool isForta;
  final bool isFraca;

  AnaliseMateria({
    required this.materiaId,
    required this.materiaNome,
    required this.media,
    required this.maiorNota,
    required this.menorNota,
    required this.totalSimulados,
    required this.variacao,
    required this.isForta,
    required this.isFraca,
  });

  String get status {
    if (isFraca) return '⛔ Fraca';
    if (isForta) return '✅ Forte';
    return '⚡ Normal';
  }

  Color get statusCor {
    if (isFraca) return const Color(0xFFEF5350);
    if (isForta) return const Color(0xFF66BB6A);
    return const Color(0xFFFFA726);
  }
}

/// Comparação com banco de dados de outro concurso
class ComparacaoConcursos {
  final double mediaAtual;
  final double mediaBanco;
  final double diferencaPercentual;
  final bool melhoria;
  final double maiorEvoluacao;

  ComparacaoConcursos({
    required this.mediaAtual,
    required this.mediaBanco,
    required this.diferencaPercentual,
    required this.melhoria,
    required this.maiorEvoluacao,
  });

  String get sinal => melhoria ? '📈' : '📉';
}

/// Recomendação personalizada baseada em progresso
class Recomendacao {
  final String titulo;
  final String descricao;
  final int prioridade;
  final TipoRecomendacao tipo;

  Recomendacao({
    required this.titulo,
    required this.descricao,
    required this.prioridade,
    required this.tipo,
  });

  Color corPrioridade(BuildContext context) {
    return prioridade == 1 ? context.cores.erro : context.cores.alerta;
  }
}
