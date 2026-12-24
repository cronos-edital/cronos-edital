import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../db/app_storage.dart';
import '../log_utils.dart';
import '../servicos/metas_service.dart';
import '../srs/revlog.dart';
import 'evento_concurso.dart';

enum TipoItemAgenda {
  prova,
  evento,
  revisao,
  flashcards,
  estudo,
  cadernoErros,
  meta,
}

/// Um compromisso na Agenda (somente leitura: a fonte de verdade continua
/// sendo a tela de origem).
class AgendaItem {
  const AgendaItem({
    required this.id,
    required this.tipo,
    required this.dia,
    required this.titulo,
    this.subtitulo,
    this.concursoId,
    this.hora,
    this.atrasado = false,
    this.concluido = false,
    this.quantidade,
    this.origemId,
  });

  final String id;
  final TipoItemAgenda tipo;

  /// Dia (meia-noite local) em que o item aparece.
  final DateTime dia;
  final String titulo;
  final String? subtitulo;
  final String? concursoId;
  final String? hora;
  final bool atrasado;
  final bool concluido;

  /// Para itens agregados (ex.: número de flashcards).
  final int? quantidade;

  /// Id do registro de origem (revisão, evento…).
  final String? origemId;
}

/// Dados brutos lidos do armazenamento local.
class AgendaFontes {
  const AgendaFontes({
    this.concursos = const [],
    this.materias = const [],
    this.topicos = const [],
    this.revisoes = const [],
    this.flashcards = const [],
    this.eventos = const [],
    this.cronogramaHorasPorConcurso = const {},
    this.cadernoErros = const [],
    this.metasHoje,
  });

  final List<Map<String, dynamic>> concursos;
  final List<Map<String, dynamic>> materias;
  final List<Map<String, dynamic>> topicos;
  final List<Map<String, dynamic>> revisoes;
  final List<Map<String, dynamic>> flashcards;
  final List<EventoConcurso> eventos;

  /// concursoId -> horas por dia da semana (1 = segunda … 7 = domingo).
  final Map<String, Map<int, double>> cronogramaHorasPorConcurso;

  /// Itens do caderno de erros (#76) com `proximaRevisao` (AAAA-MM-DD).
  final List<Map<String, dynamic>> cadernoErros;

  /// Texto das metas diárias pendentes hoje (#78), se houver.
  final String? metasHoje;
}

const _chavesDiasCronograma = {
  'seg': DateTime.monday,
  'ter': DateTime.tuesday,
  'qua': DateTime.wednesday,
  'qui': DateTime.thursday,
  'sex': DateTime.friday,
  'sab': DateTime.saturday,
  'dom': DateTime.sunday,
};

DateTime _diaDe(DateTime d) => DateTime(d.year, d.month, d.day);

String nomeConcurso(Map c) =>
    (c['nome'] ?? c['titulo'] ?? 'Concurso').toString();

DateTime? dataProvaDe(Map c) {
  if (c['preEdital'] == true) return null;
  return parseDia(c['data_prova'] ?? c['dataProva']);
}

/// Agrega todas as fontes no intervalo [inicio, fim] (dias, inclusivo).
///
/// Itens atrasados (revisões e erros vencidos) aparecem no dia [hoje]
/// marcados como `atrasado`, desde que hoje esteja no intervalo.
List<AgendaItem> montarAgenda(
  AgendaFontes f, {
  required DateTime inicio,
  required DateTime fim,
  DateTime? hoje,
}) {
  final h = _diaDe(hoje ?? DateTime.now());
  final ini = _diaDe(inicio);
  final end = _diaDe(fim);
  bool noIntervalo(DateTime d) => !d.isBefore(ini) && !d.isAfter(end);
  final hojeNoIntervalo = noIntervalo(h);
  final itens = <AgendaItem>[];

  final nomes = {
    for (final c in f.concursos) c['id']?.toString() ?? '': nomeConcurso(c),
  };

  // Prova + contagem regressiva.
  for (final c in f.concursos) {
    final prova = dataProvaDe(c);
    if (prova == null || !noIntervalo(prova)) continue;
    final faltam = prova.difference(h).inDays;
    itens.add(
      AgendaItem(
        id: 'prova_${c['id']}',
        tipo: TipoItemAgenda.prova,
        dia: prova,
        titulo: 'Prova: ${nomeConcurso(c)}',
        subtitulo: faltam > 0
            ? 'Faltam $faltam dia(s)'
            : (faltam == 0 ? 'É hoje!' : 'Realizada'),
        concursoId: c['id']?.toString(),
        concluido: faltam < 0,
      ),
    );
  }

  // Eventos do concurso e pessoais.
  for (final e in f.eventos) {
    if (!noIntervalo(e.data)) continue;
    // A prova já aparece pela data do concurso; evita duplicar.
    final concurso = f.concursos.where(
      (c) => c['id']?.toString() == e.concursoId,
    );
    if (e.tipo == TipoEvento.prova &&
        concurso.isNotEmpty &&
        dataProvaDe(concurso.first) == e.data) {
      continue;
    }
    itens.add(
      AgendaItem(
        id: 'evento_${e.id}',
        tipo: TipoItemAgenda.evento,
        dia: e.data,
        hora: e.hora,
        titulo: e.titulo,
        subtitulo: [
          if (nomes[e.concursoId] != null) nomes[e.concursoId]!,
          if (e.titulo != e.tipo.rotulo) e.tipo.rotulo,
        ].join(' · '),
        concursoId: e.concursoId.isEmpty ? null : e.concursoId,
        concluido: e.concluido,
        atrasado: !e.concluido && e.data.isBefore(h),
        origemId: e.id,
      ),
    );
  }

  // Revisões agendadas (concurso via tópico -> matéria).
  final materiaConcurso = {
    for (final m in f.materias)
      m['id']?.toString() ?? '': m['concursoId']?.toString() ?? '',
  };
  final topicoInfo = {
    for (final t in f.topicos)
      t['id']?.toString() ?? '': (
        nome: (t['nome'] ?? 'Tópico').toString(),
        concursoId: materiaConcurso[t['materiaId']?.toString()] ?? '',
      ),
  };
  for (final r in f.revisoes) {
    if (r['concluida'] == true) continue;
    final dia = parseDia(r['data']);
    if (dia == null) continue;
    final atrasada = dia.isBefore(h);
    final alvo = atrasada ? h : dia;
    if (atrasada ? !hojeNoIntervalo : !noIntervalo(dia)) continue;
    final info = topicoInfo[r['topicoId']?.toString()];
    itens.add(
      AgendaItem(
        id: 'revisao_${r['id']}',
        tipo: TipoItemAgenda.revisao,
        dia: alvo,
        titulo: 'Revisar: ${info?.nome ?? 'tópico'}',
        subtitulo: [
          if (info != null && nomes[info.concursoId] != null)
            nomes[info.concursoId]!,
          if (atrasada) 'atrasada desde ${_br(dia)}',
        ].join(' · '),
        concursoId: info?.concursoId,
        atrasado: atrasada,
        origemId: r['id']?.toString(),
      ),
    );
  }

  // Flashcards: projeção por concurso.
  final cardsPorConcurso = <String, List<Map<String, dynamic>>>{};
  for (final c in f.flashcards) {
    cardsPorConcurso
        .putIfAbsent(c['concursoId']?.toString() ?? '', () => [])
        .add(c);
  }
  final diasIntervalo = end.difference(h).inDays + 1;
  if (diasIntervalo > 0) {
    for (final entry in cardsPorConcurso.entries) {
      final carga = projetarCargaFlashcards(
        entry.value,
        dias: diasIntervalo,
        hoje: h,
      );
      carga.forEach((k, qtd) {
        final dia = parseDia(k);
        if (dia == null || qtd == 0 || !noIntervalo(dia)) return;
        itens.add(
          AgendaItem(
            id: 'flash_${entry.key}_$k',
            tipo: TipoItemAgenda.flashcards,
            dia: dia,
            titulo: '$qtd flashcard(s) para revisar',
            subtitulo: nomes[entry.key],
            concursoId: entry.key.isEmpty ? null : entry.key,
            quantidade: qtd,
          ),
        );
      });
    }
  }

  // Caderno de erros (#76).
  final errosPorDia = <String, int>{};
  final errosConcurso = <String, String>{};
  for (final e in f.cadernoErros) {
    if (e['arquivado'] == true) continue;
    final dia = parseDia(e['proximaRevisao']);
    if (dia == null) continue;
    final atrasado = dia.isBefore(h);
    final alvo = atrasado ? h : dia;
    if (!noIntervalo(alvo)) continue;
    final cid = e['concursoId']?.toString() ?? '';
    final k = '${chaveDia(alvo)}|$cid';
    errosPorDia[k] = (errosPorDia[k] ?? 0) + 1;
    errosConcurso[k] = cid;
  }
  errosPorDia.forEach((k, qtd) {
    final dia = parseDia(k.split('|').first)!;
    final cid = errosConcurso[k]!;
    itens.add(
      AgendaItem(
        id: 'erros_$k',
        tipo: TipoItemAgenda.cadernoErros,
        dia: dia,
        titulo: '$qtd questão(ões) do caderno de erros',
        subtitulo: nomes[cid],
        concursoId: cid.isEmpty ? null : cid,
        quantidade: qtd,
      ),
    );
  });

  // Metas do dia (#78).
  if (f.metasHoje != null && hojeNoIntervalo) {
    itens.add(
      AgendaItem(
        id: 'metas_${chaveDia(h)}',
        tipo: TipoItemAgenda.meta,
        dia: h,
        titulo: f.metasHoje!,
      ),
    );
  }

  // Blocos do cronograma (horas planejadas por dia da semana), só de hoje
  // em diante e até a prova.
  for (final entry in f.cronogramaHorasPorConcurso.entries) {
    final concurso = f.concursos.where((c) => c['id']?.toString() == entry.key);
    if (concurso.isEmpty) continue;
    final prova = dataProvaDe(concurso.first);
    for (
      var d = ini.isBefore(h) ? h : ini;
      !d.isAfter(end);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      if (prova != null && d.isAfter(prova)) break;
      final horas = entry.value[d.weekday] ?? 0;
      if (horas <= 0) continue;
      itens.add(
        AgendaItem(
          id: 'estudo_${entry.key}_${chaveDia(d)}',
          tipo: TipoItemAgenda.estudo,
          dia: d,
          titulo: 'Estudar ${_horas(horas)}',
          subtitulo: nomes[entry.key],
          concursoId: entry.key,
        ),
      );
    }
  }

  itens.sort((a, b) {
    final c = a.dia.compareTo(b.dia);
    if (c != 0) return c;
    final o = a.tipo.index.compareTo(b.tipo.index);
    if (o != 0) return o;
    return (a.hora ?? '').compareTo(b.hora ?? '');
  });
  return itens;
}

String _br(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

String _horas(double h) {
  final min = (h * 60).round();
  if (min % 60 == 0) return '${min ~/ 60}h';
  if (min < 60) return '${min}min';
  return '${min ~/ 60}h${(min % 60).toString().padLeft(2, '0')}';
}

/// Leitura das fontes no armazenamento local.
class AgendaService {
  /// Incrementado sempre que eventos mudam; lembretes e widgets escutam
  /// para reagendar/atualizar.
  static final ValueNotifier<int> alteracoes = ValueNotifier(0);

  static void notificarAlteracao() => alteracoes.value++;

  static Future<List<Map<String, dynamic>>> _lista(
    AppStorage s,
    String chave,
  ) async {
    try {
      return (await s.lerListaJsonProtegida(
        chave,
        origem: 'agenda',
      )).whereType<Map>().map(Map<String, dynamic>.from).toList();
    } catch (e) {
      logErroTratado('AgendaService._lista[$chave]', e);
      return [];
    }
  }

  static Future<AgendaFontes> carregarFontes([AppStorage? storage]) async {
    final s = storage ?? await AppStorage.getInstance();
    final concursos = await _lista(s, 'ct_concursos');
    final cronograma = <String, Map<int, double>>{};
    for (final c in concursos) {
      final id = c['id']?.toString();
      if (id == null) continue;
      final raw = s.getString('ct_cronograma_config_$id');
      if (raw == null || raw.isEmpty) continue;
      try {
        final cfg = jsonDecode(raw);
        if (cfg is! Map) continue;
        cronograma[id] = {
          for (final e in _chavesDiasCronograma.entries)
            e.value: (num.tryParse('${cfg[e.key] ?? 0}') ?? 0).toDouble(),
        };
      } catch (e) {
        logErroTratado('AgendaService.cronograma[$id]', e);
      }
    }
    return AgendaFontes(
      concursos: concursos,
      materias: await _lista(s, 'ct_materias'),
      topicos: await _lista(s, 'ct_topicos'),
      revisoes: await _lista(s, 'ct_revisoes'),
      flashcards: await _lista(s, 'ct_flashcards'),
      eventos: (await _lista(
        s,
        EventoConcurso.colecao,
      )).map(EventoConcurso.fromJson).whereType<EventoConcurso>().toList(),
      cronogramaHorasPorConcurso: cronograma,
      cadernoErros: await _lista(s, 'ct_caderno_erros'),
      metasHoje: await _textoMetas(s),
    );
  }

  static Future<String?> _textoMetas(AppStorage s) async {
    try {
      return MetasService.textoPendentes(
        await MetasService(storage: s).progressoAtual(),
      );
    } catch (e) {
      logErroTratado('AgendaService._textoMetas', e);
      return null;
    }
  }

  static Future<List<EventoConcurso>> eventos([AppStorage? storage]) async {
    final s = storage ?? await AppStorage.getInstance();
    return (await _lista(
      s,
      EventoConcurso.colecao,
    )).map(EventoConcurso.fromJson).whereType<EventoConcurso>().toList();
  }

  static Future<void> salvarEvento(
    EventoConcurso evento, [
    AppStorage? storage,
  ]) async {
    final s = storage ?? await AppStorage.getInstance();
    final todos = await _lista(s, EventoConcurso.colecao);
    final i = todos.indexWhere((e) => e['id']?.toString() == evento.id);
    if (i >= 0) {
      todos[i] = evento.toJson();
    } else {
      todos.add(evento.toJson());
    }
    await s.setString(EventoConcurso.colecao, jsonEncode(todos));
    notificarAlteracao();
  }

  static Future<void> adicionarEventos(
    List<EventoConcurso> novos, [
    AppStorage? storage,
  ]) async {
    if (novos.isEmpty) return;
    final s = storage ?? await AppStorage.getInstance();
    final todos = await _lista(s, EventoConcurso.colecao);
    todos.addAll(novos.map((e) => e.toJson()));
    await s.setString(EventoConcurso.colecao, jsonEncode(todos));
    notificarAlteracao();
  }

  static Future<void> removerEvento(String id, [AppStorage? storage]) async {
    final s = storage ?? await AppStorage.getInstance();
    final todos = await _lista(s, EventoConcurso.colecao);
    todos.removeWhere((e) => e['id']?.toString() == id);
    await s.setString(EventoConcurso.colecao, jsonEncode(todos));
    notificarAlteracao();
  }
}
