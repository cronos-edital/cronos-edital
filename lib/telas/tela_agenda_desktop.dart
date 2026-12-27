part of 'tela_agenda.dart';

/// Agenda no computador: calendário e ações à esquerda; o período ao lado,
/// com mês em grade cheia e semana em sete colunas.
extension _AgendaDesktop on _TelaAgendaState {
  Widget _construirDesktop(BuildContext context) {
    final f = _fontes;
    final (ini, fim) = _intervalo;
    final itens = f == null
        ? const <AgendaItem>[]
        : montarAgenda(f, inicio: ini, fim: fim, hoje: _hoje);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda'),
        actions: [
          TextButton.icon(
            onPressed: _exportarIcs,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.ios_share),
            label: const Text('Exportar .ics'),
          ),
          TextButton.icon(
            onPressed: _abrirEventosPessoais,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.person_outline),
            label: const Text('Eventos pessoais'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        tooltip: 'Anterior',
                        onPressed: () => _mover(-1),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right),
                        tooltip: 'Próximo',
                        onPressed: () => _mover(1),
                      ),
                      TextButton(
                        onPressed: () => _atualizar(() => _foco = _hoje),
                        child: const Text('Hoje'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _tituloPeriodo,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      SegmentedButton<VisaoAgenda>(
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
                            _atualizar(() => _visao = s.first),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: switch (_visao) {
                    VisaoAgenda.dia => LarguraMaxima(
                      child: ListView(
                        children: _listaPorDia(
                          itens,
                          vazio: 'Nada agendado neste dia.',
                        ),
                      ),
                    ),
                    VisaoAgenda.semana => _semana(context, ini, itens),
                    VisaoAgenda.mes => _mes(context, ini, itens),
                  },
                ),
              ],
            ),
    );
  }

  Widget _semana(BuildContext context, DateTime ini, List<AgendaItem> itens) {
    const nomes = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
    final borda = Theme.of(context).colorScheme.outlineVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final dia = DateTime(ini.year, ini.month, ini.day + i);
                return Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: borda),
                      right: BorderSide(color: borda),
                    ),
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(6),
                    children: [
                      Text(
                        '${nomes[i]} ${_dd(dia)}/${_mm(dia)}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: dia == _hoje
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final item in itens.where((x) => x.dia == dia))
                        _etiqueta(item),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// Compromisso resumido dentro de uma célula do calendário.
  Widget _etiqueta(AgendaItem item) {
    final (icone, cor) = estiloItemAgenda(context, item.tipo);
    final texto = item.hora == null
        ? item.titulo
        : '${item.hora} ${item.titulo}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Tooltip(
        message: [texto, ?item.subtitulo].join('\n'),
        child: Material(
          color: cor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => _abrir(item),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: [
                  Icon(icone, size: 13, color: cor),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      texto,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        decoration: item.concluido
                            ? TextDecoration.lineThrough
                            : null,
                        color: item.atrasado ? context.cores.erro : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mes(BuildContext context, DateTime mes, List<AgendaItem> itens) {
    final deslocamento = DateTime(mes.year, mes.month, 1).weekday - 1;
    final diasNoMes = DateTime(mes.year, mes.month + 1, 0).day;
    final semanas = ((deslocamento + diasNoMes) / 7).ceil();
    final tema = Theme.of(context);

    Widget celula(int indice) {
      final numero = indice - deslocamento + 1;
      if (numero < 1 || numero > diasNoMes) return const SizedBox.expand();
      final dia = DateTime(mes.year, mes.month, numero);
      final doDia = itens.where((i) => i.dia == dia).toList();
      return Material(
        color: dia == _foco
            ? tema.colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        child: InkWell(
          onTap: () => _atualizar(() => _foco = dia),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$numero',
                  style: TextStyle(
                    fontWeight: dia == _hoje ? FontWeight.bold : null,
                    color: dia == _hoje ? tema.colorScheme.primary : null,
                  ),
                ),
                Expanded(
                  child: ListView(
                    primary: false,
                    children: [for (final item in doDia) _etiqueta(item)],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final borda = BorderSide(color: tema.colorScheme.outlineVariant);
    return DoisPaineis(
      lateralADireita: true,
      larguraLateral: 300,
      principal: Column(
        children: [
          Row(
            children: [
              for (final d in const [
                'seg',
                'ter',
                'qua',
                'qui',
                'sex',
                'sáb',
                'dom',
              ])
                Expanded(child: Center(child: Text(d))),
            ],
          ),
          const SizedBox(height: 4),
          for (var s = 0; s < semanas; s++)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var d = 0; d < 7; d++)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(top: borda, right: borda),
                        ),
                        child: celula(s * 7 + d),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      lateral: ListView(
        children: _listaPorDia(
          itens.where((i) => i.dia == _foco).toList(),
          vazio: 'Nada agendado para ${_dd(_foco)}/${_mm(_foco)}.',
        ),
      ),
    );
  }
}
