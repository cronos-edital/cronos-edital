import '../../agenda/agenda_service.dart';
import '../../agenda/evento_concurso.dart';
import 'lembrete.dart';

/// Limite de lembretes agendados de uma vez (o Android aceita ~500 alarmes
/// por app; ficamos bem abaixo e reagendamos sempre que o app abre).
const int maxLembretesAgendados = 60;

/// Id estável de 30 bits (FNV-1a) para uma chave textual.
int idLembrete(String chave) {
  var h = 0x811c9dc5;
  for (final c in chave.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h & 0x3fffffff;
}

/// Calcula, de forma pura, todos os lembretes dos próximos [horizonteDias].
///
/// [diasEstudados] (AAAA-MM-DD) evita o aviso de sequência em risco num
/// dia que já teve estudo. [textoMetas] devolve o texto da meta do dia
/// (ou `null` para não lembrar).
List<Lembrete> planejarLembretes({
  required AgendaFontes fontes,
  required PreferenciasLembretes prefs,
  required DateTime agora,
  Set<String> diasEstudados = const {},
  String? Function(DateTime dia)? textoMetas,
  int horizonteDias = 14,
  DateTime? desde,
}) {
  // Lembretes anteriores a [desde] são descartados. Na web passamos o
  // início do dia para que o resumo de hoje apareça ao abrir o app.
  final corte = desde ?? agora;
  if (!prefs.ativo) return const [];
  final hoje = DateTime(agora.year, agora.month, agora.day);
  final fim = DateTime(hoje.year, hoje.month, hoje.day + horizonteDias - 1);
  final itens = montarAgenda(fontes, inicio: hoje, fim: fim, hoje: hoje);
  final saida = <Lembrete>[];

  DateTime noHorario(DateTime dia, HoraDoDia h) =>
      DateTime(dia.year, dia.month, dia.day, h.hora, h.minuto);

  void add(
    TipoLembrete tipo,
    String chave,
    DateTime quando,
    String titulo,
    String corpo,
  ) {
    if (!prefs.tipoAtivo(tipo)) return;
    final ajustado = prefs.respeitarSilencio(quando);
    if (!ajustado.isAfter(corte)) return;
    saida.add(
      Lembrete(
        id: idLembrete('${tipo.id}|$chave'),
        tipo: tipo,
        quando: ajustado,
        titulo: titulo,
        corpo: corpo,
      ),
    );
  }

  // Resumo diário.
  for (var i = 0; i < horizonteDias; i++) {
    final dia = DateTime(hoje.year, hoje.month, hoje.day + i);
    final doDia = itens.where((it) => it.dia == dia).toList();
    final revisoes = doDia
        .where((it) => it.tipo == TipoItemAgenda.revisao)
        .length;
    final cards = doDia
        .where((it) => it.tipo == TipoItemAgenda.flashcards)
        .fold<int>(0, (a, it) => a + (it.quantidade ?? 0));
    final erros = doDia
        .where((it) => it.tipo == TipoItemAgenda.cadernoErros)
        .fold<int>(0, (a, it) => a + (it.quantidade ?? 0));
    final eventos = doDia.where(
      (it) => it.tipo == TipoItemAgenda.evento && !it.concluido,
    );
    final partes = <String>[
      if (revisoes > 0) '$revisoes revisão(ões)',
      if (cards > 0) '$cards flashcard(s)',
      if (erros > 0) '$erros questão(ões) do caderno de erros',
      for (final e in eventos.take(2)) e.titulo,
    ];
    final meta = textoMetas?.call(dia);
    if (meta != null && prefs.tipoAtivo(TipoLembrete.metas)) partes.add(meta);
    if (partes.isEmpty) continue;
    add(
      TipoLembrete.resumoDiario,
      chaveDia(dia),
      noHorario(dia, prefs.horaResumo),
      'Hoje no Cronos Edital',
      partes.join(' · '),
    );
  }

  // Revisões atrasadas (só hoje: as atrasadas já foram trazidas para hoje).
  final atrasadas = itens
      .where(
        (it) =>
            it.dia == hoje && it.atrasado && it.tipo == TipoItemAgenda.revisao,
      )
      .length;
  if (atrasadas > 0) {
    final quando = noHorario(
      hoje,
      prefs.horaResumo,
    ).add(const Duration(minutes: 1));
    add(
      TipoLembrete.revisoesAtrasadas,
      'atrasadas|${chaveDia(hoje)}',
      quando.isAfter(agora) ? quando : agora.add(const Duration(minutes: 30)),
      'Revisões atrasadas',
      'Você tem $atrasadas revisão(ões) vencida(s). Que tal colocar em dia?',
    );
  }

  // Prazos do concurso.
  for (final e in fontes.eventos) {
    if (e.concluido || e.tipo == TipoEvento.prova) continue;
    for (final d in prefs.antecedenciaPrazosDias) {
      final dia = DateTime(e.data.year, e.data.month, e.data.day - d);
      if (dia.isBefore(hoje) || dia.isAfter(fim)) continue;
      DateTime quando = noHorario(dia, prefs.horaResumo);
      if (d == 0 && e.hora != null) {
        final inicio = e.inicio.subtract(const Duration(hours: 2));
        if (inicio.isAfter(quando)) quando = inicio;
      }
      add(
        TipoLembrete.prazos,
        '${e.id}|$d',
        quando,
        d == 0 ? 'Hoje: ${e.titulo}' : '${e.titulo} em $d dia(s)',
        [
          e.tipo.rotulo,
          if (e.hora != null) 'às ${e.hora}',
          '${e.data.day.toString().padLeft(2, '0')}/${e.data.month.toString().padLeft(2, '0')}',
        ].join(' · '),
      );
    }
  }

  // Contagem da prova.
  for (final c in fontes.concursos) {
    final prova = dataProvaDe(c);
    if (prova == null) continue;
    for (final d in prefs.antecedenciaProvaDias) {
      final dia = DateTime(prova.year, prova.month, prova.day - d);
      if (dia.isBefore(hoje) || dia.isAfter(fim)) continue;
      add(
        TipoLembrete.prova,
        '${c['id']}|$d',
        noHorario(dia, prefs.horaResumo),
        d == 1 ? 'A prova é amanhã!' : 'Faltam $d dias para a prova',
        nomeConcurso(c),
      );
    }
  }

  // Sequência em risco.
  for (var i = 0; i < horizonteDias; i++) {
    final dia = DateTime(hoje.year, hoje.month, hoje.day + i);
    if (diasEstudados.contains(chaveDia(dia))) continue;
    add(
      TipoLembrete.streak,
      chaveDia(dia),
      noHorario(dia, prefs.horaStreak),
      'Sua sequência está em risco',
      'Ainda não há estudo registrado hoje. Alguns minutos já mantêm a sequência.',
    );
  }

  saida.sort((a, b) => a.quando.compareTo(b.quando));
  final vistos = <int>{};
  final unicos = [
    for (final l in saida)
      if (vistos.add(l.id)) l,
  ];
  return unicos.take(maxLembretesAgendados).toList();
}
