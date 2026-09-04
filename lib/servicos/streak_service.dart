import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Resultado do cálculo/atualização do streak, pronto para exibir na tela.
class StreakInfo {
  final int diasSeguidos;
  final int recorde; // maior sequência já alcançada (inclui a atual, se for a maior)
  final int congelamentosDisponiveis;
  final bool congelamentoUsadoAgora; // true só na chamada em que um congelamento acabou de ser consumido
  final bool estudouHoje;
  final int? marcoBatidoAgora; // ex: 7, 30, 100 — só preenchido na chamada em que o marco foi atingido pela primeira vez

  StreakInfo({
    required this.diasSeguidos,
    required this.recorde,
    required this.congelamentosDisponiveis,
    required this.congelamentoUsadoAgora,
    required this.estudouHoje,
    this.marcoBatidoAgora,
  });
}

/// Streak GLOBAL (soma de sessões de todos os concursos) de dias com pelo
/// menos um estudo registrado — inspirado no streak do Duolingo, incluindo
/// "congelamento": 1 crédito de congelamento é concedido por semana
/// (até um limite de 2 acumulados). Se um dia passar em branco, o app
/// consome automaticamente 1 congelamento (se houver) na próxima abertura,
/// preservando a sequência — sem exigir nenhuma ação manual do usuário.
class StreakService {
  static const String _kFreezesDisponiveis = 'ct_streak_freezes_disponiveis';
  static const String _kFreezesUsados = 'ct_streak_freezes_usados'; // lista de datas (yyyy-MM-dd) protegidas por congelamento
  static const String _kUltimaVerificacao = 'ct_streak_ultima_verificacao'; // yyyy-MM-dd da última vez que rodamos a checagem diária
  static const String _kUltimaSemanaCredito = 'ct_streak_ultima_semana_credito'; // yyyy-Www da última semana em que demos crédito
  static const String _kRecorde = 'ct_streak_recorde';
  static const String _kUltimoMarco = 'ct_streak_ultimo_marco_atingido';

  static const int _maxFreezesAcumulados = 2;

  /// Marcos de conquista, inspirados nos badges de sequência do Strava/Duolingo.
  static const List<int> marcos = [7, 15, 30, 60, 100, 200, 365];

  static String _key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _chaveSemana(DateTime d) {
    // Semana ISO simplificada: ano + número da semana (baseado em dias desde 1º de janeiro).
    final inicioAno = DateTime(d.year, 1, 1);
    final diasDesdeInicio = d.difference(inicioAno).inDays;
    final semana = (diasDesdeInicio / 7).floor();
    return '${d.year}-W$semana';
  }

  static Future<Set<String>> _diasEstudados(SharedPreferences prefs) async {
    final json = prefs.getString('ct_sessoes');
    if (json == null || json.isEmpty) return {};
    List<dynamic> sessoes = [];
    try {
      final d = jsonDecode(json);
      if (d is List) sessoes = d;
    } catch (_) {
      return {};
    }

    final dias = <String>{};
    for (final s in sessoes.whereType<Map>()) {
      final segundos = int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
      if (segundos <= 0) continue;
      final data = (s['data'] ?? '').toString();
      if (data.length < 10) continue;
      dias.add(data.substring(0, 10));
    }
    return dias;
  }

  /// Chame isso uma vez ao abrir o app (ex: initState da tela inicial).
  /// Concede crédito semanal, aplica congelamento automático em dias
  /// perdidos (se houver crédito disponível) e devolve o streak atualizado.
  static Future<StreakInfo> obterEAtualizar() async {
    final prefs = await SharedPreferences.getInstance();
    final hoje = DateTime.now();
    final hojeKey = _key(hoje);

    int freezesDisponiveis = prefs.getInt(_kFreezesDisponiveis) ?? 1; // começa com 1 de graça
    final freezesUsados = <String>{
      ...(_decodificarLista(prefs.getString(_kFreezesUsados))),
    };
    final ultimaVerificacao = prefs.getString(_kUltimaVerificacao);
    final ultimaSemanaCredito = prefs.getString(_kUltimaSemanaCredito);

    // ── 1) Crédito semanal de congelamento ──
    final semanaAtual = _chaveSemana(hoje);
    if (ultimaSemanaCredito != semanaAtual) {
      freezesDisponiveis = (freezesDisponiveis + 1).clamp(0, _maxFreezesAcumulados);
      await prefs.setString(_kUltimaSemanaCredito, semanaAtual);
    }

    final diasEstudados = await _diasEstudados(prefs);

    // ── 2) Checagem diária: se ontem passou em branco, tenta congelar ──
    bool congelouAgora = false;
    if (ultimaVerificacao != hojeKey) {
      final ontem = hoje.subtract(const Duration(days: 1));
      final ontemKey = _key(ontem);
      final ontemEstudado = diasEstudados.contains(ontemKey);
      final ontemJaProtegido = freezesUsados.contains(ontemKey);

      if (!ontemEstudado && !ontemJaProtegido && freezesDisponiveis > 0) {
        freezesDisponiveis -= 1;
        freezesUsados.add(ontemKey);
        congelouAgora = true;
      }
      await prefs.setString(_kUltimaVerificacao, hojeKey);
    }

    await prefs.setInt(_kFreezesDisponiveis, freezesDisponiveis);
    await prefs.setString(_kFreezesUsados, jsonEncode(freezesUsados.toList()));

    // ── 3) Calcula o streak andando pra trás a partir de hoje ──
    int streak = 0;
    var dia = hoje;
    bool primeiraIteracao = true;
    while (true) {
      final key = _key(dia);
      final estudado = diasEstudados.contains(key);
      final protegido = freezesUsados.contains(key);

      if (estudado || protegido) {
        streak++;
        dia = dia.subtract(const Duration(days: 1));
      } else if (primeiraIteracao) {
        // Hoje pode estar zerado (dia em andamento) sem quebrar a sequência de ontem pra trás.
        dia = dia.subtract(const Duration(days: 1));
      } else {
        break;
      }
      primeiraIteracao = false;
    }

    // ── 4) Recorde pessoal (maior streak já alcançado) ──
    final recordeSalvo = prefs.getInt(_kRecorde) ?? 0;
    final novoRecorde = streak > recordeSalvo ? streak : recordeSalvo;
    if (novoRecorde != recordeSalvo) {
      await prefs.setInt(_kRecorde, novoRecorde);
    }

    // ── 5) Marco de conquista (7, 15, 30... dias) ──
    // Só sinaliza como "batido agora" na primeira vez que o app percebe
    // que o streak alcançou aquele marco (evita repetir o aviso a cada
    // abertura do app enquanto o streak permanece no mesmo patamar).
    final ultimoMarcoRegistrado = prefs.getInt(_kUltimoMarco) ?? 0;
    int? marcoAtingidoAgora;
    for (final marco in marcos) {
      if (streak >= marco && marco > ultimoMarcoRegistrado) {
        marcoAtingidoAgora = marco;
      }
    }
    if (marcoAtingidoAgora != null) {
      await prefs.setInt(_kUltimoMarco, marcoAtingidoAgora);
    }

    return StreakInfo(
      diasSeguidos: streak,
      recorde: novoRecorde,
      congelamentosDisponiveis: freezesDisponiveis,
      congelamentoUsadoAgora: congelouAgora,
      estudouHoje: diasEstudados.contains(hojeKey),
      marcoBatidoAgora: marcoAtingidoAgora,
    );
  }

  /// Segundos estudados por dia (todos os concursos), para desenhar um
  /// mini-calendário/heatmap tipo o do Strava. [semanas] controla quantas
  /// semanas pra trás retornar (a partir de hoje).
  static Future<Map<String, int>> obterHeatmapGlobal({int semanas = 10}) async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('ct_sessoes');
    if (json == null || json.isEmpty) return {};
    List<dynamic> sessoes = [];
    try {
      final d = jsonDecode(json);
      if (d is List) sessoes = d;
    } catch (_) {
      return {};
    }

    final limite = DateTime.now().subtract(Duration(days: semanas * 7 + 7));
    final segundosPorDia = <String, int>{};
    for (final s in sessoes.whereType<Map>()) {
      final data = (s['data'] ?? '').toString();
      if (data.length < 10) continue;
      final dataObj = DateTime.tryParse(data.substring(0, 10));
      if (dataObj == null || dataObj.isBefore(limite)) continue;
      final segundos = int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
      final dia = data.substring(0, 10);
      segundosPorDia[dia] = (segundosPorDia[dia] ?? 0) + segundos;
    }
    return segundosPorDia;
  }

  static List<String> _decodificarLista(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final d = jsonDecode(json);
      if (d is List) return d.map((e) => e.toString()).toList();
    } catch (_) {}
    return [];
  }
}