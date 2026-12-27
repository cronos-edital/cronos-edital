import '../app_theme.dart';
import 'package:flutter/material.dart';

import '../agenda/agenda_service.dart';
import '../agenda/ics_export.dart';
import '../log_utils.dart';
import '../servicos/compartilhar_arquivo.dart';
import 'tela_caderno_erros.dart';
import 'tela_eventos_concurso.dart';
import 'tela_flashcards.dart';
import 'tela_metas.dart';
import 'tela_preferencias_notificacoes.dart';
import 'tela_revisoes.dart';
import 'tela_cronograma.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

part 'tela_agenda_desktop.dart';

enum VisaoAgenda { dia, semana, mes }

/// Agenda integrada (issue #61): revisões, flashcards, cronograma, prova,
/// eventos do concurso e pessoais em visões de dia, semana e mês.
class TelaAgenda extends StatefulWidget {
  const TelaAgenda({super.key, this.hoje});

  /// Injeção para testes.
  final DateTime? hoje;

  @override
  State<TelaAgenda> createState() => _TelaAgendaState();
}

class _TelaAgendaState extends State<TelaAgenda> {
  VisaoAgenda _visao = VisaoAgenda.semana;
  late DateTime _hoje;
  late DateTime _foco;
  AgendaFontes? _fontes;
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    final h = widget.hoje ?? DateTime.now();
    _hoje = DateTime(h.year, h.month, h.day);
    _foco = _hoje;
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final fontes = await AgendaService.carregarFontes();
      if (!mounted) return;
      setState(() {
        _fontes = fontes;
        _carregando = false;
      });
    } catch (e) {
      logErroTratado('TelaAgenda._carregar', e);
      if (mounted) setState(() => _carregando = false);
    }
  }

  (DateTime, DateTime) get _intervalo {
    switch (_visao) {
      case VisaoAgenda.dia:
        return (_foco, _foco);
      case VisaoAgenda.semana:
        final ini = _foco.subtract(Duration(days: _foco.weekday - 1));
        return (ini, DateTime(ini.year, ini.month, ini.day + 6));
      case VisaoAgenda.mes:
        final ini = DateTime(_foco.year, _foco.month, 1);
        return (ini, DateTime(_foco.year, _foco.month + 1, 0));
    }
  }

  void _mover(int delta) {
    setState(() {
      switch (_visao) {
        case VisaoAgenda.dia:
          _foco = DateTime(_foco.year, _foco.month, _foco.day + delta);
        case VisaoAgenda.semana:
          _foco = DateTime(_foco.year, _foco.month, _foco.day + 7 * delta);
        case VisaoAgenda.mes:
          _foco = DateTime(_foco.year, _foco.month + delta, 1);
      }
    });
  }

  String get _tituloPeriodo {
    const meses = [
      'janeiro',
      'fevereiro',
      'março',
      'abril',
      'maio',
      'junho',
      'julho',
      'agosto',
      'setembro',
      'outubro',
      'novembro',
      'dezembro',
    ];
    final (ini, fim) = _intervalo;
    switch (_visao) {
      case VisaoAgenda.dia:
        return '${_dd(ini)} de ${meses[ini.month - 1]}';
      case VisaoAgenda.semana:
        return '${_dd(ini)}/${_mm(ini)} – ${_dd(fim)}/${_mm(fim)}';
      case VisaoAgenda.mes:
        return '${meses[ini.month - 1]} de ${ini.year}';
    }
  }

  Future<void> _exportarIcs() async {
    final f = _fontes;
    if (f == null) return;
    final blocos = montarAgenda(
      AgendaFontes(
        concursos: f.concursos,
        cronogramaHorasPorConcurso: f.cronogramaHorasPorConcurso,
      ),
      inicio: _hoje,
      fim: DateTime(_hoje.year, _hoje.month, _hoje.day + 90),
      hoje: _hoje,
    );
    final incluirBlocos = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Exportar para calendário (.ics)'),
        content: const Text(
          'Provas e eventos dos concursos serão exportados com lembretes. '
          'Incluir também os blocos de estudo do cronograma dos próximos '
          '90 dias?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Só eventos'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Incluir estudo'),
          ),
        ],
      ),
    );
    if (incluirBlocos == null) return;
    final ics = const IcsExporter().exportar(
      concursos: f.concursos,
      eventos: f.eventos,
      blocosEstudo: incluirBlocos ? blocos : const [],
    );
    try {
      await entregarArquivoGerado(
        nome: 'cronos-edital-agenda.ics',
        conteudo: ics,
        mimeType: 'text/calendar',
        assunto: 'Agenda Cronos Edital',
      );
    } catch (e) {
      logErroTratado('TelaAgenda._exportarIcs', e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível exportar: $e')),
        );
      }
    }
  }

  Map<String, dynamic>? _concurso(String? id) {
    if (id == null) return null;
    for (final c in _fontes?.concursos ?? const <Map<String, dynamic>>[]) {
      if (c['id']?.toString() == id) return c;
    }
    return null;
  }

  Future<void> _abrir(AgendaItem item) async {
    final concurso = _concurso(item.concursoId);
    Widget? destino;
    switch (item.tipo) {
      case TipoItemAgenda.revisao:
        if (concurso != null) destino = TelaRevisoes(concurso: concurso);
      case TipoItemAgenda.flashcards:
        if (concurso != null) {
          destino = TelaFlashcardsMobile(concurso: concurso);
        }
      case TipoItemAgenda.estudo:
        if (concurso != null) destino = TelaCronograma(concurso: concurso);
      case TipoItemAgenda.prova:
      case TipoItemAgenda.evento:
        destino = TelaEventosConcurso(
          concursoId: item.concursoId ?? '',
          nomeConcurso: concurso == null ? '' : nomeConcurso(concurso),
        );
      case TipoItemAgenda.cadernoErros:
        destino = TelaCadernoErros(
          concursoId: item.concursoId ?? '',
          nomeConcurso: concurso == null ? '' : nomeConcurso(concurso),
        );
      case TipoItemAgenda.meta:
        destino = const TelaMetas();
    }
    if (destino == null) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => destino!));
    await _carregar();
  }

  void _atualizar(VoidCallback mudanca) => setState(mudanca);

  Future<void> _abrirEventosPessoais() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const TelaEventosConcurso(concursoId: '', nomeConcurso: ''),
      ),
    );
    await _carregar();
  }

  @override
  Widget build(BuildContext context) {
    if (usarLayoutDesktop()) return _construirDesktop(context);

    final f = _fontes;
    final (ini, fim) = _intervalo;
    final itens = f == null
        ? const <AgendaItem>[]
        : montarAgenda(f, inicio: ini, fim: fim, hoje: _hoje);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda'),
        actions: [
          IconButton(
            icon: const Icon(Icons.today),
            tooltip: 'Hoje',
            onPressed: () => setState(() => _foco = _hoje),
          ),
          IconButton(
            icon: const Icon(Icons.notifications_none),
            tooltip: 'Notificações',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const TelaPreferenciasNotificacoes(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.ios_share),
            tooltip: 'Exportar .ics',
            onPressed: _exportarIcs,
          ),
          IconButton(
            icon: const Icon(Icons.person_outline),
            tooltip: 'Eventos pessoais',
            onPressed: _abrirEventosPessoais,
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregar,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: SegmentedButton<VisaoAgenda>(
                      segments: const [
                        ButtonSegment(
                          value: VisaoAgenda.dia,
                          label: Text('Dia'),
                        ),
                        ButtonSegment(
                          value: VisaoAgenda.semana,
                          label: Text('Semana'),
                        ),
                        ButtonSegment(
                          value: VisaoAgenda.mes,
                          label: Text('Mês'),
                        ),
                      ],
                      selected: {_visao},
                      onSelectionChanged: (s) =>
                          setState(() => _visao = s.first),
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        tooltip: 'Anterior',
                        onPressed: () => _mover(-1),
                      ),
                      Expanded(
                        child: Text(
                          _tituloPeriodo,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right),
                        tooltip: 'Próximo',
                        onPressed: () => _mover(1),
                      ),
                    ],
                  ),
                  if (_visao == VisaoAgenda.mes)
                    _GradeMes(
                      mes: ini,
                      hoje: _hoje,
                      selecionado: _foco,
                      itens: itens,
                      onSelecionar: (d) => setState(() => _foco = d),
                    ),
                  ..._listaPorDia(
                    _visao == VisaoAgenda.mes
                        ? itens.where((i) => i.dia == _foco).toList()
                        : itens,
                    vazio: _visao == VisaoAgenda.mes
                        ? 'Nada agendado para ${_dd(_foco)}/${_mm(_foco)}.'
                        : 'Nada agendado neste período.',
                  ),
                ],
              ),
            ),
    );
  }

  List<Widget> _listaPorDia(List<AgendaItem> itens, {required String vazio}) {
    if (itens.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(vazio, textAlign: TextAlign.center),
        ),
      ];
    }
    const dias = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
    final widgets = <Widget>[];
    DateTime? atual;
    for (final item in itens) {
      if (item.dia != atual) {
        atual = item.dia;
        final ehHoje = atual == _hoje;
        widgets.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              '${dias[atual.weekday - 1]} ${_dd(atual)}/${_mm(atual)}'
              '${ehHoje ? ' · hoje' : ''}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: ehHoje ? Theme.of(context).colorScheme.primary : null,
              ),
            ),
          ),
        );
      }
      widgets.add(_tile(item));
    }
    return widgets;
  }

  Widget _tile(AgendaItem item) {
    final (icone, cor) = estiloItemAgenda(context, item.tipo);
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: cor.withValues(alpha: 0.15),
        child: Icon(icone, size: 18, color: cor),
      ),
      title: Text(
        item.hora == null ? item.titulo : '${item.hora} · ${item.titulo}',
        style: TextStyle(
          decoration: item.concluido ? TextDecoration.lineThrough : null,
          color: item.atrasado ? context.cores.erro : null,
        ),
      ),
      subtitle: item.subtitulo == null || item.subtitulo!.isEmpty
          ? null
          : Text(item.subtitulo!),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: () => _abrir(item),
    );
  }
}

(IconData, Color) estiloItemAgenda(BuildContext context, TipoItemAgenda tipo) {
  switch (tipo) {
    case TipoItemAgenda.prova:
      return (Icons.flag, context.cores.erro);
    case TipoItemAgenda.evento:
      return (Icons.event_note, context.cores.alerta);
    case TipoItemAgenda.revisao:
      return (Icons.refresh, context.cores.revisao);
    case TipoItemAgenda.flashcards:
      return (Icons.style, context.cores.flashcard);
    case TipoItemAgenda.estudo:
      return (Icons.timer_outlined, context.cores.sucesso);
    case TipoItemAgenda.cadernoErros:
      return (Icons.error_outline, context.cores.caderno);
    case TipoItemAgenda.meta:
      return (Icons.emoji_events_outlined, context.cores.realce);
  }
}

String _dd(DateTime d) => d.day.toString().padLeft(2, '0');
String _mm(DateTime d) => d.month.toString().padLeft(2, '0');

class _GradeMes extends StatelessWidget {
  const _GradeMes({
    required this.mes,
    required this.hoje,
    required this.selecionado,
    required this.itens,
    required this.onSelecionar,
  });

  final DateTime mes;
  final DateTime hoje;
  final DateTime selecionado;
  final List<AgendaItem> itens;
  final ValueChanged<DateTime> onSelecionar;

  @override
  Widget build(BuildContext context) {
    final primeiro = DateTime(mes.year, mes.month, 1);
    final diasNoMes = DateTime(mes.year, mes.month + 1, 0).day;
    final deslocamento = primeiro.weekday - 1;
    final porDia = <DateTime, List<AgendaItem>>{};
    for (final i in itens) {
      porDia.putIfAbsent(i.dia, () => []).add(i);
    }
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          Row(
            children: [
              for (final d in const ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'])
                Expanded(
                  child: Center(
                    child: Text(d, style: const TextStyle(color: Colors.grey)),
                  ),
                ),
            ],
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: deslocamento + diasNoMes,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1,
            ),
            itemBuilder: (context, index) {
              if (index < deslocamento) return const SizedBox.shrink();
              final dia = DateTime(
                mes.year,
                mes.month,
                index - deslocamento + 1,
              );
              final doDia = porDia[dia] ?? const [];
              final sel = dia == selecionado;
              final ehHoje = dia == hoje;
              final tipos = doDia.map((i) => i.tipo).toSet().take(4);
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onSelecionar(dia),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: sel
                        ? tema.colorScheme.primary.withValues(alpha: 0.15)
                        : null,
                    border: ehHoje
                        ? Border.all(color: tema.colorScheme.primary)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${dia.day}',
                        style: TextStyle(
                          fontWeight: ehHoje ? FontWeight.bold : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final t in tipos)
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                color: estiloItemAgenda(context, t).$2,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Atalho usado em telas de concurso para abrir os eventos.
Future<void> abrirEventosDoConcurso(
  BuildContext context,
  Map<String, dynamic> concurso,
) {
  return Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => TelaEventosConcurso(
        concursoId: concurso['id'].toString(),
        nomeConcurso: nomeConcurso(concurso),
      ),
    ),
  );
}
