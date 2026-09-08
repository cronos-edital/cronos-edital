import 'dart:convert';
import '../db/app_storage.dart';
import '../log_utils.dart';

/// Um destaque pessoal pronto para exibir — recorde batido ou padrão
/// recorrente detectado nas próprias sessões de estudo.
class RecordePessoal {
  final String emoji;
  final String titulo;
  final String subtitulo;

  RecordePessoal({required this.emoji, required this.titulo, required this.subtitulo});
}

/// Sugestão PREDITIVA: com base no padrão dos últimos dias-da-semana iguais
/// a hoje, "aposta" em qual matéria você tende a estudar — mostrada ANTES
/// de você estudar, como convite, não como comemoração.
class SugestaoPreditiva {
  final String materiaId;
  final String materiaNome;
  final int semanasSeguidas;
  final String nomeDiaSemana;
  final String unidade; // 'dias' | 'semanas' — o período configurado que gerou esta sugestão
  final int quantidade; // tamanho do período (ex: 7 dias, ou 2 semanas)

  SugestaoPreditiva({
    required this.materiaId,
    required this.materiaNome,
    required this.semanasSeguidas,
    required this.nomeDiaSemana,
    required this.unidade,
    required this.quantidade,
  });

  /// Mensagem já formatada de acordo com a unidade configurada.
  String get mensagem {
    if (unidade == 'semanas') {
      final rotuloSemana = quantidade == 1 ? 'semana' : '$quantidade semanas';
      return quantidade == 1
          ? 'Você estuda $materiaNome às $nomeDiaSemana há $semanasSeguidas semanas seguidas.'
          : 'Você estuda $materiaNome a cada $rotuloSemana — já são $semanasSeguidas vezes seguidas.';
    }
    final rotuloDias = quantidade == 1 ? 'dia' : '$quantidade dias';
    return 'Você estuda $materiaNome a cada $rotuloDias — já são $semanasSeguidas vezes seguidas.';
  }
}

/// Detecta recordes e padrões pessoais nas sessões de estudo — comparação
/// consigo mesmo, sem nenhum componente social/multiplayer. Inspirado nos
/// "recordes pessoais" do Strava: "melhor semana", "melhor dia", e padrões
/// tipo "3ª terça-feira seguida estudando Direito Constitucional".
class RecordesPessoaisService {
  static const String _kUnidade = 'ct_sugestao_periodo_unidade'; // 'dias' | 'semanas'
  static const String _kQuantidade = 'ct_sugestao_periodo_quantidade';

  static const _nomesDiaSemana = {
    1: 'segundas-feiras',
    2: 'terças-feiras',
    3: 'quartas-feiras',
    4: 'quintas-feiras',
    5: 'sextas-feiras',
    6: 'sábados',
    7: 'domingos',
  };

  static String _key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime _inicioDaSemana(DateTime d) {
    final diaLimpo = DateTime(d.year, d.month, d.day);
    return diaLimpo.subtract(Duration(days: diaLimpo.weekday - 1));
  }

  static String _formatarTempo(int segundos) {
    if (segundos <= 0) return '0min';
    final minutos = segundos ~/ 60;
    if (minutos < 60) return '${minutos}min';
    final h = minutos ~/ 60;
    final m = minutos % 60;
    return m == 0 ? '${h}h' : '${h}h${m}min';
  }

  /// Lê a preferência de período configurada (padrão: 1 semana, se nunca
  /// configurado). Retorna (unidade, quantidade).
  static Future<({String unidade, int quantidade})> obterPeriodoConfigurado() async {
    final prefs = await AppStorage.getInstance();
    final unidade = prefs.getString(_kUnidade) ?? 'semanas';
    final quantidade = prefs.getInt(_kQuantidade) ?? 1;
    return (unidade: unidade, quantidade: quantidade);
  }

  /// Salva a preferência de período para a sugestão preditiva.
  /// [unidade] deve ser 'dias' ou 'semanas'; [quantidade] deve ser >= 1.
  static Future<void> salvarPeriodoConfigurado({required String unidade, required int quantidade}) async {
    final prefs = await AppStorage.getInstance();
    await prefs.setString(_kUnidade, unidade);
    await prefs.setInt(_kQuantidade, quantidade.clamp(1, 30));
  }

  static Future<List<Map<String, dynamic>>> _lerLista(AppStorage prefs, String chave) async {
    final json = prefs.getString(chave);
    if (json == null || json.isEmpty) return [];
    try {
      final d = jsonDecode(json);
      if (d is List) return d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — os
      // destaques/sugestões pessoais simplesmente não aparecem, sem travar.
      logErroTratado('RecordesPessoaisService._lerLista', e);
    }
    return [];
  }

  /// Para cada materiaId, o conjunto de dias (yyyy-MM-dd) em que houve
  /// estudo — base para detectar tanto o destaque retrospectivo quanto a
  /// sugestão preditiva.
  static Map<String, Set<String>> _diasPorMateria(List<Map<String, dynamic>> sessoes) {
    final diasPorMateria = <String, Set<String>>{};
    for (final s in sessoes) {
      final materiaId = (s['materiaId'] ?? '').toString();
      if (materiaId.isEmpty) continue;
      final data = (s['data'] ?? '').toString();
      if (data.length < 10) continue;
      diasPorMateria.putIfAbsent(materiaId, () => {}).add(data.substring(0, 10));
    }
    return diasPorMateria;
  }

  /// Sugestão PREDITIVA para hoje: olha o padrão dos períodos anteriores
  /// (SEM contar hoje) e, se alguma matéria foi estudada no mesmo ponto do
  /// ciclo em 2+ períodos seguidos, sugere-a antes de você estudar. Não
  /// sugere uma matéria que você já estudou hoje (nesse caso o destaque
  /// retrospectivo de [obterDestaques] já cobre o reconhecimento).
  ///
  /// O tamanho do período é configurável via [salvarPeriodoConfigurado] —
  /// 'semanas' preserva o dia-da-semana (múltiplo de 7 dias); 'dias' usa
  /// um ciclo fixo em dias corridos, não necessariamente semanal.
  static Future<SugestaoPreditiva?> obterSugestaoHoje() async {
    final prefs = await AppStorage.getInstance();
    final sessoes = await _lerLista(prefs, 'ct_sessoes');
    final materias = await _lerLista(prefs, 'ct_materias');
    if (sessoes.isEmpty) return null;

    final periodo = await obterPeriodoConfigurado();
    final intervaloDias = periodo.unidade == 'semanas' ? 7 * periodo.quantidade : periodo.quantidade;

    final nomeMateriaPorId = {for (final m in materias) m['id'].toString(): (m['nome'] ?? m['titulo'] ?? '').toString()};
    final diasPorMateria = _diasPorMateria(sessoes);

    final hoje = DateTime.now();
    final hojeKey = _key(hoje);

    final materiasJaEstudadasHoje = sessoes
        .where((s) => (s['data'] ?? '').toString().startsWith(hojeKey))
        .map((s) => (s['materiaId'] ?? '').toString())
        .toSet();

    String? melhorMateriaId;
    int melhorSequencia = 0;

    for (final entrada in diasPorMateria.entries) {
      final materiaId = entrada.key;
      if (materiasJaEstudadasHoje.contains(materiaId)) continue; // já estudou hoje — não é mais "previsão"

      final diasEstudo = entrada.value;
      int sequencia = 0;
      // Começa um período atrás — nunca conta hoje, já que ainda não aconteceu.
      var referencia = hoje.subtract(Duration(days: intervaloDias));
      while (diasEstudo.contains(_key(referencia))) {
        sequencia++;
        referencia = referencia.subtract(Duration(days: intervaloDias));
      }
      if (sequencia > melhorSequencia) {
        melhorSequencia = sequencia;
        melhorMateriaId = materiaId;
      }
    }

    if (melhorMateriaId == null || melhorSequencia < 2) return null;

    return SugestaoPreditiva(
      materiaId: melhorMateriaId,
      materiaNome: nomeMateriaPorId[melhorMateriaId] ?? 'essa matéria',
      semanasSeguidas: melhorSequencia,
      nomeDiaSemana: _nomesDiaSemana[hoje.weekday] ?? 'hoje',
      unidade: periodo.unidade,
      quantidade: periodo.quantidade,
    );
  }

  /// Calcula até 2 destaques pessoais para exibir na tela inicial, em ordem
  /// de prioridade: padrão recorrente > melhor semana > melhor dia.
  static Future<List<RecordePessoal>> obterDestaques() async {
    final prefs = await AppStorage.getInstance();
    final sessoes = await _lerLista(prefs, 'ct_sessoes');
    final materias = await _lerLista(prefs, 'ct_materias');

    if (sessoes.isEmpty) return [];

    final nomeMateriaPorId = {for (final m in materias) m['id'].toString(): (m['nome'] ?? m['titulo'] ?? '').toString()};

    final destaques = <RecordePessoal>[];

    // ── Segundos por dia (soma de todas as sessões daquele dia) ──
    final segundosPorDia = <String, int>{};
    for (final s in sessoes) {
      final data = (s['data'] ?? '').toString();
      if (data.length < 10) continue;
      final dia = data.substring(0, 10);
      final segundos = int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
      segundosPorDia[dia] = (segundosPorDia[dia] ?? 0) + segundos;
    }

    final hoje = DateTime.now();
    final hojeKey = _key(hoje);

    // ── 1) Padrão recorrente: mesma matéria, mesmo dia da semana de hoje ──
    // Só faz sentido checar se já estudou hoje (senão não há "hoje" pra
    // ancorar o padrão).
    if (segundosPorDia.containsKey(hojeKey)) {
      final materiaIdsHoje = sessoes
          .where((s) => (s['data'] ?? '').toString().startsWith(hojeKey))
          .map((s) => (s['materiaId'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toSet();

      // Datas (dayKey) com estudo para cada materiaId, pra checar semanas anteriores.
      final diasPorMateria = _diasPorMateria(sessoes);

      String? melhorMateriaId;
      int melhorSequencia = 0;

      for (final materiaId in materiaIdsHoje) {
        final diasEstudo = diasPorMateria[materiaId] ?? {};
        int sequencia = 0;
        var referencia = hoje;
        while (diasEstudo.contains(_key(referencia))) {
          sequencia++;
          referencia = referencia.subtract(const Duration(days: 7));
        }
        if (sequencia > melhorSequencia) {
          melhorSequencia = sequencia;
          melhorMateriaId = materiaId;
        }
      }

      if (melhorMateriaId != null && melhorSequencia >= 3) {
        final nomeMateria = nomeMateriaPorId[melhorMateriaId] ?? 'essa matéria';
        final nomeDia = _nomesDiaSemana[hoje.weekday] ?? 'esse dia';
        destaques.add(RecordePessoal(
          emoji: '🔁',
          titulo: '$melhorSequenciaª vez seguida!',
          subtitulo: 'Você está estudando $nomeMateria às $nomeDia há $melhorSequencia semanas seguidas.',
        ));
      }
    }

    // ── 2) Melhor semana (comparando com todas as outras semanas) ──
    final totalPorSemana = <String, int>{};
    segundosPorDia.forEach((diaKey, segundos) {
      final data = DateTime.tryParse(diaKey);
      if (data == null) return;
      final semanaKey = _key(_inicioDaSemana(data));
      totalPorSemana[semanaKey] = (totalPorSemana[semanaKey] ?? 0) + segundos;
    });

    final semanaAtualKey = _key(_inicioDaSemana(hoje));
    final totalSemanaAtual = totalPorSemana[semanaAtualKey] ?? 0;
    final outrasSemanas = Map<String, int>.from(totalPorSemana)..remove(semanaAtualKey);

    if (outrasSemanas.isNotEmpty && totalSemanaAtual > 0) {
      final maiorSemanaAnterior = outrasSemanas.values.reduce((a, b) => a > b ? a : b);
      if (totalSemanaAtual > maiorSemanaAnterior) {
        destaques.add(RecordePessoal(
          emoji: '🏆',
          titulo: 'Melhor semana até agora!',
          subtitulo: 'Você já estudou ${_formatarTempo(totalSemanaAtual)} essa semana — mais que qualquer outra semana registrada.',
        ));
      }
    }

    // ── 3) Melhor dia (comparando com todos os outros dias) ──
    final totalHoje = segundosPorDia[hojeKey] ?? 0;
    final outrosDias = Map<String, int>.from(segundosPorDia)..remove(hojeKey);

    if (outrosDias.isNotEmpty && totalHoje > 0) {
      final maiorDiaAnterior = outrosDias.values.reduce((a, b) => a > b ? a : b);
      if (totalHoje > maiorDiaAnterior) {
        destaques.add(RecordePessoal(
          emoji: '⭐',
          titulo: 'Melhor dia de estudo até agora!',
          subtitulo: 'Você já estudou ${_formatarTempo(totalHoje)} hoje — seu recorde pessoal em um único dia.',
        ));
      }
    }

    // Mostra no máximo 2, priorizando padrão recorrente e melhor semana
    // sobre melhor dia (evita poluir a tela com destaques demais).
    return destaques.take(2).toList();
  }
}