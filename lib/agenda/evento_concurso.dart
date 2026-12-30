/// Eventos do calendário de um concurso (issue #62): inscrição, isenção,
/// pagamento, prova, gabarito, resultado ou personalizado.
///
/// Persistidos na coleção de domínio `ct_eventos` (SQLite `domain_records`)
/// — entram na exclusão em cascata do concurso, no sync e no backup do
/// banco local como as demais coleções.
library;

enum TipoEvento {
  inscricaoInicio('inscricao_inicio', 'Início das inscrições'),
  inscricaoFim('inscricao_fim', 'Fim das inscrições'),
  isencao('isencao', 'Pedido de isenção'),
  pagamento('pagamento', 'Pagamento da taxa'),
  prova('prova', 'Prova'),
  gabarito('gabarito', 'Gabarito'),
  recurso('recurso', 'Prazo de recurso'),
  resultado('resultado', 'Resultado'),
  personalizado('personalizado', 'Evento');

  const TipoEvento(this.id, this.rotulo);
  final String id;
  final String rotulo;

  static TipoEvento fromId(Object? id) {
    final s = id?.toString().trim().toLowerCase() ?? '';
    for (final t in TipoEvento.values) {
      if (t.id == s) return t;
    }
    // Sinônimos comuns devolvidos por IAs.
    if (s.contains('inscri') &&
        (s.contains('fim') ||
            s.contains('term') ||
            s.contains('térm') ||
            s.contains('encerr'))) {
      return TipoEvento.inscricaoFim;
    }
    if (s.contains('inscri')) return TipoEvento.inscricaoInicio;
    if (s.contains('isen')) return TipoEvento.isencao;
    if (s.contains('pag') || s.contains('boleto') || s.contains('taxa')) {
      return TipoEvento.pagamento;
    }
    if (s.contains('gabar')) return TipoEvento.gabarito;
    if (s.contains('recurso')) return TipoEvento.recurso;
    if (s.contains('result') || s.contains('homolog')) {
      return TipoEvento.resultado;
    }
    if (s.contains('prova')) return TipoEvento.prova;
    return TipoEvento.personalizado;
  }
}

class EventoConcurso {
  const EventoConcurso({
    required this.id,
    required this.concursoId,
    required this.tipo,
    required this.titulo,
    required this.data,
    this.hora,
    this.nota,
    this.concluido = false,
  });

  static const colecao = 'ct_eventos';

  final String id;
  final String concursoId;
  final TipoEvento tipo;
  final String titulo;

  /// Dia do evento (sem hora).
  final DateTime data;

  /// `HH:mm` opcional; sem hora o evento é de dia inteiro.
  final String? hora;
  final String? nota;
  final bool concluido;

  /// Data e hora locais (meia-noite quando não há hora).
  DateTime get inicio {
    final h = hora;
    if (h != null && RegExp(r'^\d{2}:\d{2}$').hasMatch(h)) {
      final p = h.split(':');
      return DateTime(
        data.year,
        data.month,
        data.day,
        int.parse(p[0]).clamp(0, 23),
        int.parse(p[1]).clamp(0, 59),
      );
    }
    return DateTime(data.year, data.month, data.day);
  }

  EventoConcurso copyWith({
    TipoEvento? tipo,
    String? titulo,
    DateTime? data,
    String? hora,
    bool limparHora = false,
    String? nota,
    bool? concluido,
  }) => EventoConcurso(
    id: id,
    concursoId: concursoId,
    tipo: tipo ?? this.tipo,
    titulo: titulo ?? this.titulo,
    data: data ?? this.data,
    hora: limparHora ? null : (hora ?? this.hora),
    nota: nota ?? this.nota,
    concluido: concluido ?? this.concluido,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'concursoId': concursoId,
    'tipo': tipo.id,
    'titulo': titulo,
    'data': chaveDia(data),
    'hora': ?hora,
    if (nota != null && nota!.isNotEmpty) 'nota': nota,
    'concluido': concluido,
  };

  static EventoConcurso? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    final concursoId = raw['concursoId']?.toString();
    final data = parseDia(raw['data']);
    if (id == null || id.isEmpty || concursoId == null || data == null) {
      return null;
    }
    final tipo = TipoEvento.fromId(raw['tipo']);
    final titulo = (raw['titulo'] ?? '').toString().trim();
    final hora = raw['hora']?.toString();
    return EventoConcurso(
      id: id,
      concursoId: concursoId,
      tipo: tipo,
      titulo: titulo.isEmpty ? tipo.rotulo : titulo,
      data: data,
      hora: hora != null && RegExp(r'^\d{2}:\d{2}$').hasMatch(hora)
          ? hora
          : null,
      nota: raw['nota']?.toString(),
      concluido: raw['concluido'] == true,
    );
  }

  /// Deduz o modo do cadastro a partir dos eventos importados.
  ///
  /// - há prova de hoje em diante: pós-edital com a data da primeira delas;
  /// - só há prova passada, ou não há prova e todos os eventos já passaram:
  ///   Pré-Edital (edital antigo, sem data de prova a acompanhar);
  /// - caso contrário (sem eventos, ou sem prova e com evento futuro): `null`,
  ///   e o usuário escolhe.
  static SugestaoModo? sugerirModo(
    List<EventoConcurso> eventos, {
    DateTime? hoje,
  }) {
    if (eventos.isEmpty) return null;
    final agora = hoje ?? DateTime.now();
    final dia = DateTime(agora.year, agora.month, agora.day);
    bool passou(DateTime d) => DateTime(d.year, d.month, d.day).isBefore(dia);

    final provas = eventos.where((e) => e.tipo == TipoEvento.prova).toList()
      ..sort((a, b) => a.data.compareTo(b.data));
    final futura = provas.where((e) => !passou(e.data));
    if (futura.isNotEmpty) {
      final d = futura.first.data;
      return SugestaoModo(
        preEdital: false,
        dataProva: DateTime(d.year, d.month, d.day),
      );
    }
    if (provas.isNotEmpty) return const SugestaoModo(preEdital: true);
    if (eventos.every((e) => passou(e.data))) {
      return const SugestaoModo(preEdital: true);
    }
    return null;
  }

  /// Converte o campo opcional `eventos` do JSON de edital gerado por IA.
  ///
  /// Aceita `[{tipo, titulo?, data: "AAAA-MM-DD" | "DD/MM/AAAA", hora?}]`;
  /// itens inválidos são ignorados (o JSON antigo, sem `eventos`, continua
  /// válido).
  static List<EventoConcurso> doJsonIa(
    Object? lista, {
    required String concursoId,
    DateTime? agora,
  }) {
    if (lista is! List) return const [];
    final base = (agora ?? DateTime.now()).microsecondsSinceEpoch;
    final saida = <EventoConcurso>[];
    var i = 0;
    for (final item in lista.take(100)) {
      if (item is! Map) continue;
      final data = parseDia(item['data'] ?? item['date']);
      if (data == null) continue;
      final tipo = TipoEvento.fromId(item['tipo'] ?? item['type']);
      final titulo = (item['titulo'] ?? item['nome'] ?? item['title'] ?? '')
          .toString()
          .trim();
      final hora = item['hora']?.toString();
      saida.add(
        EventoConcurso(
          id: 'evento_${base}_${i++}',
          concursoId: concursoId,
          tipo: tipo,
          titulo: titulo.isEmpty
              ? tipo.rotulo
              : titulo.substring(0, titulo.length.clamp(0, 200)),
          data: data,
          hora: hora != null && RegExp(r'^\d{2}:\d{2}$').hasMatch(hora)
              ? hora
              : null,
        ),
      );
    }
    return saida;
  }
}

/// Modo de cadastro deduzido das datas dos eventos de um JSON importado.
class SugestaoModo {
  const SugestaoModo({required this.preEdital, this.dataProva});

  /// `true` quando as datas já passaram: o edital entra como Pré-Edital.
  final bool preEdital;

  /// Data da prova (hoje ou futura) para preencher o cadastro; `null` no
  /// Pré-Edital.
  final DateTime? dataProva;
}

String chaveDia(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Lê `AAAA-MM-DD`, ISO completo ou `DD/MM/AAAA` como dia local.
DateTime? parseDia(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  final br = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(s);
  if (br != null) {
    final d = int.parse(br.group(1)!);
    final m = int.parse(br.group(2)!);
    final y = int.parse(br.group(3)!);
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    return dt.month == m ? dt : null;
  }
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (iso == null) return null;
  final y = int.parse(iso.group(1)!);
  final m = int.parse(iso.group(2)!);
  final d = int.parse(iso.group(3)!);
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  final dt = DateTime(y, m, d);
  return dt.month == m ? dt : null;
}
