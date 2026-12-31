part of 'tela_inicial.dart';

/// Início no computador: tabela de concursos ao centro e painel de
/// acompanhamento à direita. Estado e ações são os mesmos da tela de toque.
extension _InicioDesktop on _TelaInicialMobileState {
  Widget _construirDesktop(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meus concursos'),
        actions: [
          TextButton.icon(
            onPressed: _abrirTodosSimulados,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.assignment_outlined),
            label: const Text('Todos os simulados'),
          ),
          IconButton(
            icon: const Icon(Icons.brightness_6_outlined),
            tooltip: 'Tema',
            onPressed: () => _abrirSeletorDeTema(context),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton.icon(
              onPressed: _carregando
                  ? null
                  : () => _abrirCadastroEdital(context),
              icon: const Icon(Icons.add),
              label: const Text('Novo concurso'),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, limites) {
          final principal = [
            EstatisticasGeraisCard(
              totalSegundos: _totalSegundosGerais,
              totalQuestoes: _totalQuestoesGerais,
              totalAcertos: _totalAcertosGerais,
              totalConcursos: _totalConcursos,
            ),
            const SizedBox(height: 16),
            _tabelaConcursos(context),
            const SizedBox(height: 16),
            RankingMateriasCard(ranking: _rankingMaterias),
            IndicadorProdutividadeCard(indicador: _indicadorProdutividade),
            DestaquesCard(destaques: _destaques),
          ];
          final lateral = [
            StreakCard(
              streak: _streak,
              onTap: _abrirMiniCalendarioStreak,
              xpTotal: _xpTotal,
            ),
            MetasCard(versao: _versaoDados),
            SugestaoCard(
              sugestao: _sugestao,
              onConfigurar: _abrirConfiguracaoPeriodoSugestao,
              onEstudar: (materiaId) =>
                  _abrirCronometro(context, materiaIdInicial: materiaId),
            ),
            CicloEstudosCard(
              blocos: _cicloEstudos,
              minutosDisponiveisPorDia: _minutosCicloEstudos,
              onEstudar: (materiaId) =>
                  _abrirCronometro(context, materiaIdInicial: materiaId),
              onAjustarMinutos: (minutos) async {
                await TelaInicialController.atualizarMinutosCicloEstudos(
                  minutos,
                );
                await _carregarDadosLocais();
              },
            ),
          ];

          // Janela estreita: uma coluna só.
          if (limites.maxWidth < 900) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [...principal, ...lateral],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: principal,
                ),
              ),
              SizedBox(
                width: limites.maxWidth >= 1200 ? 400 : 320,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(0, 20, 20, 20),
                  children: lateral,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tabelaConcursos(BuildContext context) {
    if (_carregando || _concursos.isEmpty) return _listaConcursos();

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, limites) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: limites.maxWidth),
            child: DataTable(
              showCheckboxColumn: false,
              columnSpacing: 20,
              columns: const [
                DataColumn(label: Text('Concurso')),
                DataColumn(label: Text('Prova')),
                DataColumn(label: Text('Tópicos'), numeric: true),
                DataColumn(label: Text('Horas'), numeric: true),
                DataColumn(label: Text('Questões'), numeric: true),
                DataColumn(label: Text('Acertos'), numeric: true),
                DataColumn(label: Text('')),
              ],
              rows: [
                for (final concurso in _concursos)
                  _linhaConcurso(context, concurso),
              ],
            ),
          ),
        ),
      ),
    );
  }

  DataRow _linhaConcurso(BuildContext context, ConcursoResumo concurso) {
    final dados = concurso.concurso;
    final data = dados.dataProva;
    final prova = dados.preEdital == true
        ? 'Pré-edital'
        : data == null
        ? '—'
        : '${data.day.toString().padLeft(2, '0')}/'
              '${data.month.toString().padLeft(2, '0')}/${data.year}';
    final questoes = concurso.questoesCalculadas;

    return DataRow(
      onSelectChanged: (_) => _abrirEdital(context, concurso),
      cells: [
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Row(
              children: [
                LogoConcurso(base64Str: dados.logoBase64, tamanho: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    concurso.nome,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
        DataCell(Text(prova)),
        DataCell(Text('${(concurso.progressoTopicos * 100).toInt()}%')),
        DataCell(
          Text(
            concurso.segundosCalculados > 0
                ? TempoUtils.formatarDuracao(concurso.segundosCalculados)
                : '—',
          ),
        ),
        DataCell(Text(questoes > 0 ? '$questoes' : '—')),
        DataCell(
          Text(
            questoes > 0
                ? '${(concurso.acertosCalculados * 100 / questoes).round()}%'
                : '—',
          ),
        ),
        DataCell(
          PopupMenuButton<String>(
            tooltip: 'Ações do concurso',
            onSelected: (acao) {
              if (acao == 'editar') {
                _editarConcurso(context, concurso);
              } else if (acao == 'excluir') {
                _confirmarEExcluirConcurso(context, concurso);
              } else {
                _alternarContarEstatisticas(
                  concurso,
                  dados.contarEstatisticas == false,
                );
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'editar', child: Text('Editar')),
              CheckedPopupMenuItem(
                value: 'estatisticas',
                checked: dados.contarEstatisticas != false,
                child: const Text('Contar nas estatísticas'),
              ),
              const PopupMenuItem(value: 'excluir', child: Text('Excluir')),
            ],
          ),
        ),
      ],
    );
  }
}
