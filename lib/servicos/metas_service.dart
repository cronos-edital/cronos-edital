import 'dart:convert';

import '../agenda/evento_concurso.dart' show chaveDia, parseDia;
import '../db/app_storage.dart';
import '../log_utils.dart';

enum PeriodoMeta {
  diaria('diaria', 'por dia'),
  semanal('semanal', 'por semana');

  const PeriodoMeta(this.id, this.rotulo);
  final String id;
  final String rotulo;

  static PeriodoMeta fromId(Object? id) =>
      id == 'semanal' ? PeriodoMeta.semanal : PeriodoMeta.diaria;
}

enum TipoMeta {
  horas('horas', 'Horas de estudo', 'h'),
  questoes('questoes', 'Questões resolvidas', 'questões'),
  cards('cards', 'Flashcards revisados', 'cards');

  const TipoMeta(this.id, this.rotulo, this.unidade);
  final String id;
  final String rotulo;
  final String unidade;

  static TipoMeta fromId(Object? id) => TipoMeta.values.firstWhere(
    (t) => t.id == id,
    orElse: () => TipoMeta.horas,
  );
}

/// Meta de estudo (issue #78): global ou de um concurso.
class MetaEstudo {
  const MetaEstudo({
    required this.id,
    required this.tipo,
    required this.periodo,
    required this.alvo,
    this.concursoId,
  });

  static const colecao = 'ct_metas';

  final String id;
  final TipoMeta tipo;
  final PeriodoMeta periodo;

  /// Horas (pode ser fracionário) ou quantidade.
  final double alvo;

  /// `null` = todos os concursos.
  final String? concursoId;

  String get descricao {
    final valor = tipo == TipoMeta.horas
        ? formatarHoras(alvo)
        : '${alvo.round()} ${tipo.unidade}';
    return '$valor ${periodo.rotulo}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'tipo': tipo.id,
    'periodo': periodo.id,
    'alvo': alvo,
    'concursoId': ?concursoId,
  };

  static MetaEstudo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    final alvo = raw['alvo'];
    if (id == null || alvo is! num || alvo <= 0) return null;
    final cid = raw['concursoId']?.toString();
    return MetaEstudo(
      id: id,
      tipo: TipoMeta.fromId(raw['tipo']),
      periodo: PeriodoMeta.fromId(raw['periodo']),
      alvo: alvo.toDouble(),
      concursoId: cid == null || cid.isEmpty ? null : cid,
    );
  }
}

String formatarHoras(double horas) {
  final min = (horas * 60).round();
  if (min < 60) return '${min}min';
  final h = min ~/ 60;
  final m = min % 60;
  return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
}

class ProgressoMeta {
  const ProgressoMeta(this.meta, this.feito);
  final MetaEstudo meta;

  /// Mesma unidade de `meta.alvo`.
  final double feito;

  double get fracao => (feito / meta.alvo).clamp(0, 1).toDouble();
  bool get cumprida => feito >= meta.alvo;

  String get texto {
    final f = meta.tipo == TipoMeta.horas
        ? formatarHoras(feito)
        : feito.round().toString();
    final a = meta.tipo == TipoMeta.horas
        ? formatarHoras(meta.alvo)
        : '${meta.alvo.round()} ${meta.tipo.unidade}';
    return '$f / $a';
  }
}

/// Dados de atividade usados para medir as metas.
class AtividadeEstudo {
  const AtividadeEstudo({
    this.sessoes = const [],
    this.questoes = const [],
    this.simulados = const [],
    this.flashcardLog = const [],
  });

  final List<Map<String, dynamic>> sessoes;
  final List<Map<String, dynamic>> questoes;
  final List<Map<String, dynamic>> simulados;
  final List<Map<String, dynamic>> flashcardLog;
}

/// Início (segunda-feira) da semana de [d].
DateTime inicioSemana(DateTime d) {
  final dia = DateTime(d.year, d.month, d.day);
  return DateTime(dia.year, dia.month, dia.day - (dia.weekday - 1));
}

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

ProgressoMeta calcularProgresso(
  MetaEstudo meta,
  AtividadeEstudo a, {
  required DateTime hoje,
}) {
  final h = DateTime(hoje.year, hoje.month, hoje.day);
  final ini = meta.periodo == PeriodoMeta.diaria ? h : inicioSemana(h);
  final fim = meta.periodo == PeriodoMeta.diaria
      ? h
      : DateTime(ini.year, ini.month, ini.day + 6);
  bool dentro(Map r, Object? campoData) {
    if (meta.concursoId != null &&
        r['concursoId']?.toString() != meta.concursoId) {
      return false;
    }
    final d = parseDia(campoData);
    return d != null && !d.isBefore(ini) && !d.isAfter(fim);
  }

  double feito = 0;
  switch (meta.tipo) {
    case TipoMeta.horas:
      var seg = 0;
      for (final s in a.sessoes) {
        if (dentro(s, s['data'])) seg += _int(s['duracaoSegundos']);
      }
      feito = seg / 3600;
    case TipoMeta.questoes:
      var n = 0;
      for (final q in a.questoes) {
        if (dentro(q, q['data'] ?? q['createdAt'])) n += _int(q['resolvidas']);
      }
      for (final s in a.simulados) {
        if (dentro(s, s['criadoEm'])) n += _int(s['total']);
      }
      feito = n.toDouble();
    case TipoMeta.cards:
      feito = a.flashcardLog
          .where((l) => dentro(l, l['data'] ?? l['createdAt']))
          .length
          .toDouble();
  }
  return ProgressoMeta(meta, feito);
}

/// Persistência e integração das metas com sequência e lembretes.
class MetasService {
  MetasService({this._storage});

  static const chaveDiasCumpridos = 'ct_metas_dias_cumpridos';
  final AppStorage? _storage;

  Future<AppStorage> get _s async => _storage ?? AppStorage.getInstance();

  Future<List<Map<String, dynamic>>> _lista(String k) async {
    try {
      return (await (await _s).lerListaJsonProtegida(
        k,
        origem: 'metas',
      )).whereType<Map>().map(Map<String, dynamic>.from).toList();
    } catch (e) {
      logErroTratado('MetasService._lista[$k]', e);
      return [];
    }
  }

  Future<List<MetaEstudo>> listar() async => (await _lista(
    MetaEstudo.colecao,
  )).map(MetaEstudo.fromJson).whereType<MetaEstudo>().toList();

  Future<void> salvar(MetaEstudo meta) async {
    final todos = await _lista(MetaEstudo.colecao);
    final i = todos.indexWhere((m) => m['id']?.toString() == meta.id);
    if (i >= 0) {
      todos[i] = meta.toJson();
    } else {
      todos.add(meta.toJson());
    }
    await (await _s).setString(MetaEstudo.colecao, jsonEncode(todos));
  }

  Future<void> remover(String id) async {
    final todos = await _lista(MetaEstudo.colecao)
      ..removeWhere((m) => m['id']?.toString() == id);
    await (await _s).setString(MetaEstudo.colecao, jsonEncode(todos));
  }

  Future<AtividadeEstudo> carregarAtividade() async => AtividadeEstudo(
    sessoes: await _lista('ct_sessoes'),
    questoes: await _lista('ct_questoes'),
    simulados: await _lista('ct_simulados'),
    flashcardLog: await _lista('ct_flashcard_log'),
  );

  /// Progresso de todas as metas e, se todas as metas diárias foram
  /// cumpridas hoje, marca o dia (conta para a sequência).
  Future<List<ProgressoMeta>> progressoAtual({DateTime? hoje}) async {
    final h = hoje ?? DateTime.now();
    final metas = await listar();
    if (metas.isEmpty) return const [];
    final atividade = await carregarAtividade();
    final progresso = [
      for (final m in metas) calcularProgresso(m, atividade, hoje: h),
    ];
    final diarias = progresso.where(
      (p) => p.meta.periodo == PeriodoMeta.diaria,
    );
    if (diarias.isNotEmpty && diarias.every((p) => p.cumprida)) {
      await _marcarDia(h);
    }
    return progresso;
  }

  Future<void> _marcarDia(DateTime dia) async {
    final s = await _s;
    final dias = await diasCumpridos();
    if (dias.add(chaveDia(dia))) {
      final ordenado = dias.toList()..sort();
      final recorte = ordenado.length > 400
          ? ordenado.sublist(ordenado.length - 400)
          : ordenado;
      await s.setString(chaveDiasCumpridos, jsonEncode(recorte));
    }
  }

  /// Dias (AAAA-MM-DD) em que todas as metas diárias foram cumpridas.
  Future<Set<String>> diasCumpridos() async {
    final raw = (await _s).getString(chaveDiasCumpridos);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final d = jsonDecode(raw);
      return d is List ? d.map((e) => e.toString()).toSet() : <String>{};
    } on FormatException {
      return <String>{};
    }
  }

  /// Texto curto das metas diárias ainda não cumpridas, para o resumo das
  /// notificações e a Agenda.
  static String? textoPendentes(List<ProgressoMeta> progresso) {
    final pendentes = progresso
        .where((p) => p.meta.periodo == PeriodoMeta.diaria && !p.cumprida)
        .toList();
    if (pendentes.isEmpty) return null;
    return 'Meta: ${pendentes.map((p) => '${p.meta.tipo.rotulo.toLowerCase()} ${p.texto}').join(', ')}';
  }
}
