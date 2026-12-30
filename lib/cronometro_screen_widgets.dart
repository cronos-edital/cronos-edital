part of 'cronometro_screen.dart';

extension _CronometroWidgets on _CronometroScreenState {
  /// Computador: o que se escolhe fica à esquerda e o relógio ocupa o resto.
  /// Espaço inicia ou pausa.
  Widget _corpoDesktop(BuildContext context, bool isLivre) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _pausarOuContinuar,
      },
      child: Focus(
        autofocus: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 400,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: _ajustesDaSessao(context, isLivre),
              ),
            ),
            const VerticalDivider(width: 1, color: Color(0xFF2A2E3D)),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      children: [
                        ..._painelDoRelogio(isLivre),
                        Text(
                          'Espaço inicia ou pausa',
                          style: TextStyle(color: textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _ajustesDaSessao(BuildContext context, bool isLivre) => [
    // TABS
    Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2E3D)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTab(
              'Livre',
              Icons.timer,
              isLivre,
              () => _mudarModo(ModoCronometro.livre),
            ),
          ),
          Container(width: 1, height: 24, color: const Color(0xFF2A2E3D)),
          Expanded(
            child: _buildTab(
              'Pomodoro',
              Icons.local_fire_department,
              !isLivre,
              () => _mudarModo(ModoCronometro.pomodoroFoco),
              iconColor: context.cores.erro,
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 24),

    // DROPDOWNS DE SELEÇÃO
    _construirDropdown<String?>(
      hint: 'Concurso',
      valor: _selectedConcursoId,
      itens: _concursos
          .map(
            (c) => DropdownMenuItem<String?>(
              value: c['id'],
              child: Text(c['nome'] ?? ''),
            ),
          )
          .toList(),
      onChanged: !_isPaused
          ? null
          : (novoId) {
              if (novoId != null) {
                _atualizar(() => _selectedConcursoId = novoId);
                _carregarMaterias(novoId);
              }
            },
    ),
    const SizedBox(height: 12),
    _construirDropdown<String?>(
      hint: 'Matéria',
      valor: _selectedMateriaId,
      itens: _materias
          .map(
            (m) => DropdownMenuItem<String?>(
              value: m['id'],
              child: Text(m['nome'] ?? ''),
            ),
          )
          .toList(),
      onChanged: !_isPaused
          ? null
          : (novoId) {
              if (novoId != null) {
                _atualizar(() => _selectedMateriaId = novoId);
                _carregarTopicos(novoId);
              }
            },
    ),
    const SizedBox(height: 12),
    _carregandoTopicos
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(8.0),
              child: CircularProgressIndicator(),
            ),
          )
        : _construirDropdown<String?>(
            hint: 'Tópico (opcional)',
            valor: _selectedTopicoId,
            itens: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Geral (sem tópico)'),
              ),
              ..._topicosDaMateria.map(
                (t) => DropdownMenuItem<String?>(
                  value: t['id'].toString(),
                  child: Text(t['nome'] ?? ''),
                ),
              ),
            ],
            onChanged: !_isPaused
                ? null
                : (novoId) {
                    _atualizar(() => _selectedTopicoId = novoId);
                    _carregarSubtopicos(novoId);
                  },
          ),
    if (_subtopicosDoTopico.isNotEmpty) ...[
      const SizedBox(height: 12),
      _construirDropdown<String?>(
        hint: 'Subtópico (opcional)',
        valor: _selectedSubtopicoId,
        itens: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('Tópico inteiro (sem subtópico)'),
          ),
          ..._subtopicosDoTopico.map(
            (s) => DropdownMenuItem<String?>(
              value: s['id'].toString(),
              child: Text(
                '${SubtopicosService.estaEstudado(s) ? "✓ " : ""}'
                '${s['nome'] ?? ''}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
        onChanged: !_isPaused
            ? null
            : (novoId) => _atualizar(() => _selectedSubtopicoId = novoId),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6, left: 4),
        child: Text(
          '${SubtopicosService.resumo(_subtopicosDoTopico).$1} de '
          '${_subtopicosDoTopico.length} subtópicos estudados',
          key: const Key('resumo-subtopicos'),
          style: TextStyle(color: textMuted, fontSize: 12),
        ),
      ),
    ],

    const SizedBox(height: 20),

    // MODO FOCO ASSISTIDO: espelha a sessão em uma
    // notificação Android persistente (sobrevive ao app
    // fechado) e oferece atalho ao Bem-estar Digital.
    SwitchListTile(
      value: _modoFocoAtivo,
      onChanged: !_isPaused
          ? null
          : (ativo) => _atualizar(() => _modoFocoAtivo = ativo),
      title: Text('Modo foco assistido', style: TextStyle(color: textColor)),
      subtitle: const Text(
        'Mostra uma notificação com pausar/retomar/encerrar '
        'e ajuda a bloquear distrações.',
      ),
      activeThumbColor: context.cores.sucesso,
    ),
    if (_modoFocoAtivo &&
        SessaoFocoHost.controllerOf(context).notificacaoSuportada)
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () =>
              SessaoFocoHost.controllerOf(context).abrirBemEstarDigital(),
          icon: const Icon(Icons.shield_outlined),
          label: const Text('Configurar bloqueio no Bem-estar Digital'),
        ),
      ),

    const SizedBox(height: 20),
  ];

  /// Relógio com os cartões do ciclo Pomodoro (usado no computador).
  List<Widget> _painelDoRelogio(bool isLivre) => [
    ..._cartoesPomodoro(isLivre),
    ..._relogioEControles(),
  ];

  /// Ciclo Pomodoro (só fora do modo Livre).
  List<Widget> _cartoesPomodoro(bool isLivre) => [
    if (!isLivre) ...[
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildDot(ativo: _modoAtual == ModoCronometro.pomodoroFoco),
          _buildDot(),
          _buildDot(),
          _buildDot(),
          const SizedBox(width: 8),
          Text('ciclo', style: TextStyle(color: textMuted, fontSize: 12)),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildPomodoroCard(
            'FOCO',
            '25',
            Icons.my_location,
            _modoAtual == ModoCronometro.pomodoroFoco,
            () => _mudarModo(ModoCronometro.pomodoroFoco),
            color: context.cores.erro,
          ),
          const SizedBox(width: 8),
          _buildPomodoroCard(
            'PAUSA',
            '5',
            Icons.coffee,
            _modoAtual == ModoCronometro.pomodoroPausa,
            () => _mudarModo(ModoCronometro.pomodoroPausa),
            color: context.cores.marca,
          ),
          const SizedBox(width: 8),
          _buildPomodoroCard(
            'LONGA',
            '15',
            Icons.weekend,
            _modoAtual == ModoCronometro.pomodoroLonga,
            () => _mudarModo(ModoCronometro.pomodoroLonga),
            color: primaryColor,
          ),
        ],
      ),
      const SizedBox(height: 24),
    ],
  ];

  /// Relógio e botões (parar, iniciar/pausar). No celular ficam fixos embaixo,
  /// para os controles não sumirem atrás da barra de navegação quando os
  /// seletores ocupam a tela.
  ///
  /// [compacto] (celular): relógio e botões menores, para sobrar espaço aos
  /// seletores. Os botões mantêm pelo menos 48 px de área de toque.
  List<Widget> _relogioEControles({bool compacto = false}) {
    final fonte = compacto ? 48.0 : 84.0;
    final espaco = compacto ? 12.0 : 40.0;
    final gap = compacto ? 16.0 : 24.0;
    final lado = compacto ? 48.0 : 56.0;
    final ladoPlay = compacto ? 64.0 : 80.0;
    final iconeLado = compacto ? 22.0 : 24.0;
    final iconePlay = compacto ? 32.0 : 40.0;
    return [
      // RELÓGIO PRINCIPAL
      Text(
        _formatarTime(_segundosDisplay),
        style: TextStyle(
          fontSize: fonte,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          fontFeatures: [FontFeature.tabularFigures()],
          height: 1,
        ),
      ),
      SizedBox(height: espaco),

      // CONTROLES PRINCIPAIS
      Wrap(
        alignment: WrapAlignment.center,
        spacing: gap,
        runSpacing: 8,
        children: [
          // Botão Parar / Salvar
          Semantics(
            button: true,
            label: 'Parar e salvar cronômetro',
            hint: 'Salva o tempo estudado e fecha a tela',
            child: InkWell(
              onTap: _pararESalvar,
              borderRadius: BorderRadius.circular(40),
              child: Container(
                width: lado,
                height: lado,
                decoration: BoxDecoration(
                  color: cardColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF2A2E3D)),
                ),
                child: Center(
                  child: Icon(
                    Icons.stop,
                    color: Colors.white70,
                    size: iconeLado,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: gap),
          // Botão Play / Pause
          Semantics(
            button: true,
            label: _isPaused ? 'Continuar cronômetro' : 'Pausar cronômetro',
            hint: 'Inicia ou pausa a contagem de tempo',
            child: InkWell(
              onTap: _pausarOuContinuar,
              borderRadius: BorderRadius.circular(40),
              child: Container(
                width: ladoPlay,
                height: ladoPlay,
                decoration: BoxDecoration(
                  color: primaryColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.4),
                      blurRadius: 20,
                    ),
                  ],
                ),
                child: Icon(
                  _isPaused ? Icons.play_arrow : Icons.pause,
                  color: Colors.white,
                  size: iconePlay,
                ),
              ),
            ),
          ),
          SizedBox(width: gap),
          // Botão Restart / Reset
          Semantics(
            button: true,
            enabled: _modoAtual != ModoCronometro.livre,
            label: 'Reiniciar cronômetro',
            hint: 'Reinicia o modo Pomodoro atual',
            child: InkWell(
              onTap: _modoAtual == ModoCronometro.livre
                  ? null
                  : () => _mudarModo(_modoAtual),
              borderRadius: BorderRadius.circular(40),
              child: Container(
                width: lado,
                height: lado,
                decoration: BoxDecoration(
                  color: cardColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _modoAtual == ModoCronometro.livre
                        ? Colors.transparent
                        : const Color(0xFF2A2E3D),
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.refresh,
                    color: _modoAtual == ModoCronometro.livre
                        ? Colors.transparent
                        : Colors.white70,
                    size: iconeLado,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      SizedBox(height: compacto ? 0 : 40),
    ];
  }

  Widget _buildTab(
    String title,
    IconData icon,
    bool isActive,
    VoidCallback onTap, {
    Color iconColor = Colors.white70,
  }) {
    return Semantics(
      button: true,
      selected: isActive,
      label: title,
      hint: isActive ? 'Selecionado' : 'Toque para selecionar',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: isActive
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: isActive ? iconColor : textMuted, size: 18),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: isActive ? textColor : textMuted,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirDropdown<T>({
    required String hint,
    required T valor,
    required List<DropdownMenuItem<T>> itens,
    required ValueChanged<T?>? onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2E3D)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          dropdownColor: cardColor,
          hint: Text(hint, style: TextStyle(color: textMuted)),
          style: const TextStyle(color: Colors.white, fontSize: 14),
          icon: Icon(Icons.keyboard_arrow_down, color: textMuted),
          isExpanded: true,
          value: valor,
          items: itens,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildDot({bool ativo = false}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: ativo ? context.cores.sucesso : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: ativo ? context.cores.sucesso : const Color(0xFF3B4053),
          width: 1.5,
        ),
      ),
    );
  }

  Widget _buildPomodoroCard(
    String title,
    String min,
    IconData icon,
    bool isSelected,
    VoidCallback onTap, {
    Color color = Colors.white,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.1) : cardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? color.withValues(alpha: 0.5)
                  : const Color(0xFF2A2E3D),
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: isSelected ? color : textMuted, size: 12),
                  const SizedBox(width: 4),
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected ? color : textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    min,
                    style: TextStyle(
                      color: isSelected ? textColor : textMuted,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      height: 1,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text('min', style: TextStyle(color: textMuted, fontSize: 10)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
