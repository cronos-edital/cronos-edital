import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'db/app_storage.dart';
import 'db/database_helper.dart';
import 'log_utils.dart';
import 'widgets/sessao_foco_host.dart';

enum ModoCronometro { livre, pomodoroFoco, pomodoroPausa, pomodoroLonga }

class CronometroScreen extends StatefulWidget {
  final String? concursoIdInicial;
  final String? materiaIdInicial;
  final String? topicoIdInicial;

  const CronometroScreen({
    super.key,
    this.concursoIdInicial,
    this.materiaIdInicial,
    this.topicoIdInicial,
  });

  @override
  State<CronometroScreen> createState() => _CronometroScreenState();
}

class _CronometroScreenState extends State<CronometroScreen> {
  // Listas de Seleção
  List<Map<String, dynamic>> _concursos = [];
  List<Map<String, dynamic>> _materias = [];
  List<dynamic> _topicosDaMateria = [];

  // Seleções do Usuário
  String? _selectedConcursoId;
  String? _selectedMateriaId;
  String? _selectedTopicoId;
  bool _carregandoTopicos = false;

  // Variáveis do Cronômetro
  Timer? _timer;
  DateTime? _horaUltimoTick;
  bool _isPaused = true;
  ModoCronometro _modoAtual = ModoCronometro.livre;

  int _segundosDisplay = 0;
  int _segundosTotaisEstudados = 0; // Vai para o banco (Livre e Foco)
  int _segundosPomodoroRestantes = 25 * 60;

  // Modo foco assistido: espelha a sessão numa notificação Android que
  // sobrevive ao app fechado. Opcional — o cronômetro local funciona
  // independentemente dele.
  bool _modoFocoAtivo = false;

  // Cores do Tema
  final Color bgColor = const Color(0xFF141721);
  final Color cardColor = const Color(0xFF1C202E);
  final Color primaryColor = const Color(0xFF7F63F4);
  final Color textColor = Colors.white;
  final Color textMuted = const Color(0xFF868C9E);

  @override
  void initState() {
    super.initState();
    _inicializarDados();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ===========================================================================
  // INICIALIZAÇÃO DE DADOS (PRE-SELEÇÃO AUTOMÁTICA)
  // ===========================================================================

  Future<void> _inicializarDados() async {
    final concursos = await DatabaseHelper.instance.getConcursos();

    String? concursoEscolhido;
    if (widget.concursoIdInicial != null &&
        concursos.any(
          (c) => c['id'].toString() == widget.concursoIdInicial.toString(),
        )) {
      concursoEscolhido = widget.concursoIdInicial;
    } else if (concursos.isNotEmpty) {
      concursoEscolhido = concursos.first['id'];
    }

    setState(() {
      _concursos = concursos;
      _selectedConcursoId = concursoEscolhido;
    });

    if (concursoEscolhido != null) {
      await _carregarMaterias(concursoEscolhido, preSelecionar: true);
    }
  }

  Future<void> _carregarMaterias(
    String concursoId, {
    bool preSelecionar = false,
  }) async {
    final materias = await DatabaseHelper.instance.getMateriasPorConcurso(
      concursoId,
    );

    String? materiaEscolhida;
    if (preSelecionar && widget.materiaIdInicial != null) {
      final existe = materias.any(
        (m) => m['id'].toString() == widget.materiaIdInicial.toString(),
      );
      if (existe) materiaEscolhida = widget.materiaIdInicial;
    }

    if (materiaEscolhida == null && materias.isNotEmpty) {
      materiaEscolhida = materias.first['id'];
    }

    setState(() {
      _materias = materias;
      _selectedMateriaId = materiaEscolhida;
    });

    if (materiaEscolhida != null) {
      await _carregarTopicos(materiaEscolhida, preSelecionar: preSelecionar);
    } else {
      setState(() {
        _topicosDaMateria = [];
        _selectedTopicoId = null;
      });
    }
  }

  Future<void> _carregarTopicos(
    String materiaId, {
    bool preSelecionar = false,
  }) async {
    setState(() => _carregandoTopicos = true);
    final prefs = await AppStorage.getInstance();
    final topicosJson = prefs.getString('ct_topicos');
    List<dynamic> todosTopicos = [];
    if (topicosJson != null && topicosJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(topicosJson);
        if (decoded is List) todosTopicos = decoded;
      } catch (e) {
        // Cache de tópicos corrompido: segue com lista vazia — o seletor
        // de tópico simplesmente fica sem opções em vez de travar a tela.
        logErroTratado('CronometroScreen._carregarTopicos', e);
      }
    }

    final topicosDaMateria = todosTopicos
        .whereType<Map>()
        .where((t) => (t['materiaId'] ?? '').toString() == materiaId.toString())
        .toList();

    String? topicoEscolhido;
    if (preSelecionar && widget.topicoIdInicial != null) {
      final existe = topicosDaMateria.any(
        (t) => t['id'].toString() == widget.topicoIdInicial.toString(),
      );
      if (existe) topicoEscolhido = widget.topicoIdInicial;
    }

    setState(() {
      _topicosDaMateria = topicosDaMateria;
      _selectedTopicoId = topicoEscolhido;
      _carregandoTopicos = false;
    });
  }

  // ===========================================================================
  // LÓGICA DO CRONÔMETRO (BLINDADA)
  // ===========================================================================

  void _mudarModo(ModoCronometro novoModo) {
    setState(() {
      _modoAtual = novoModo;
      _isPaused = true; // Sempre pausa ao mudar de modo
      _horaUltimoTick = null;
      _timer?.cancel();

      switch (novoModo) {
        case ModoCronometro.livre:
          _segundosDisplay = _segundosTotaisEstudados;
          break;
        case ModoCronometro.pomodoroFoco:
          _segundosPomodoroRestantes = 25 * 60;
          _segundosDisplay = _segundosPomodoroRestantes;
          break;
        case ModoCronometro.pomodoroPausa:
          _segundosPomodoroRestantes = 5 * 60;
          _segundosDisplay = _segundosPomodoroRestantes;
          break;
        case ModoCronometro.pomodoroLonga:
          _segundosPomodoroRestantes = 15 * 60;
          _segundosDisplay = _segundosPomodoroRestantes;
          break;
      }
    });
  }

  void _pausarOuContinuar() {
    if (_selectedConcursoId == null || _selectedMateriaId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecione um concurso e uma matéria primeiro.'),
        ),
      );
      return;
    }

    setState(() {
      if (_isPaused) {
        _horaUltimoTick = DateTime.now();
        _isPaused = false;

        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!_isPaused && _horaUltimoTick != null) {
            final agora = DateTime.now();
            final diff = agora.difference(_horaUltimoTick!).inSeconds;
            _horaUltimoTick = agora;
            if (diff > 0) _processarTick(diff);
          }
        });

        if (_modoFocoAtivo) {
          final controller = SessaoFocoHost.controllerOf(context);
          final nomeConcurso = _concursos.firstWhere(
            (c) => c['id'] == _selectedConcursoId,
            orElse: () => const {},
          )['nome'];
          final nomeMateria = _materias.firstWhere(
            (m) => m['id'] == _selectedMateriaId,
            orElse: () => const {},
          )['nome'];
          if (controller.sessaoAtual != null) {
            unawaited(controller.retomar());
          } else {
            unawaited(
              controller.iniciar(
                concursoId: _selectedConcursoId!,
                concursoNome: nomeConcurso ?? '',
                materiaId: _selectedMateriaId!,
                materiaNome: nomeMateria ?? '',
                topicoId: _selectedTopicoId,
                modoFocoAtivo: true,
              ),
            );
          }
        }
      } else {
        if (_horaUltimoTick != null) {
          final diff = DateTime.now().difference(_horaUltimoTick!).inSeconds;
          if (diff > 0) _processarTick(diff);
        }
        _isPaused = true;
        _horaUltimoTick = null;
        _timer?.cancel();

        if (_modoFocoAtivo) {
          final controller = SessaoFocoHost.controllerOf(context);
          if (controller.sessaoAtual != null) {
            unawaited(controller.pausar());
          }
        }
      }
    });
  }

  void _processarTick(int segundosPassados) {
    setState(() {
      if (_modoAtual == ModoCronometro.livre) {
        _segundosTotaisEstudados += segundosPassados;
        _segundosDisplay = _segundosTotaisEstudados;
      } else if (_modoAtual == ModoCronometro.pomodoroFoco) {
        _segundosTotaisEstudados += segundosPassados; // Foco conta como estudo!
        _segundosPomodoroRestantes -= segundosPassados;
        if (_segundosPomodoroRestantes <= 0) {
          _segundosPomodoroRestantes = 0;
          _isPaused = true;
          _horaUltimoTick = null;
        }
        _segundosDisplay = _segundosPomodoroRestantes;
      } else {
        // Pausas
        _segundosPomodoroRestantes -= segundosPassados;
        if (_segundosPomodoroRestantes <= 0) {
          _segundosPomodoroRestantes = 0;
          _isPaused = true;
          _horaUltimoTick = null;
        }
        _segundosDisplay = _segundosPomodoroRestantes;
      }
    });
  }

  Future<void> _pararESalvar() async {
    final sessaoFocoController = _modoFocoAtivo
        ? SessaoFocoHost.controllerOf(context)
        : null;

    if (!_isPaused) {
      _pausarOuContinuar(); // Garante que contabilizou o último segundo
    }

    if (_segundosTotaisEstudados == 0) return;

    final nomeConcurso = _concursos.firstWhere(
      (c) => c['id'] == _selectedConcursoId,
      orElse: () => const {},
    )['nome'];
    final nomeMateria = _materias.firstWhere(
      (m) => m['id'] == _selectedMateriaId,
      orElse: () => const {},
    )['nome'];

    final sessao = {
      'id': 'sess_${DateTime.now().millisecondsSinceEpoch}',
      'concursoId': _selectedConcursoId,
      'concursoNome': nomeConcurso,
      'materiaId': _selectedMateriaId,
      'materiaNome': nomeMateria,
      'topicoId': _selectedTopicoId,
      'data': DateTime.now().toIso8601String().substring(0, 10),
      'horaInicio': DateTime.now()
          .subtract(Duration(seconds: _segundosTotaisEstudados))
          .toIso8601String(),
      'duracaoSegundos': _segundosTotaisEstudados,
      'origem': 'mobile_pomodoro',
    };

    final storage = await AppStorage.getInstance();
    await storage.registrarSessaoLocal(sessao);

    if (_modoFocoAtivo && sessaoFocoController != null) {
      // O histórico já foi gravado pelo fluxo local acima (ID próprio da
      // tela); aqui só limpamos o snapshot/notificação do modo foco.
      if (sessaoFocoController.sessaoAtual != null) {
        await sessaoFocoController.descartar();
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Estudo de ${_formatarTime(_segundosTotaisEstudados)} salvo!',
            style: const TextStyle(color: Colors.white),
          ),
          backgroundColor: const Color(0xFF27ae60),
        ),
      );
    }

    setState(() {
      _segundosTotaisEstudados = 0;
      if (_modoAtual == ModoCronometro.livre) _segundosDisplay = 0;
    });

    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  String _formatarTime(int segundos) {
    final h = (segundos ~/ 3600).toString().padLeft(2, '0');
    final m = ((segundos % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (segundos % 60).toString().padLeft(2, '0');
    return h == '00' ? '$m:$s' : '$h:$m:$s';
  }

  // ===========================================================================
  // INTERFACE DE USUÁRIO (TELA CHEIA)
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final isLivre = _modoAtual == ModoCronometro.livre;

    return PopScope(
      canPop: _segundosTotaisEstudados == 0,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final decisao = await _confirmarSaidaComTempoNaoSalvo();
        if (decisao == 'salvar') {
          await _pararESalvar();
        } else if (decisao == 'descartar' && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          title: const Text(
            'Cronômetro',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          backgroundColor: bgColor,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: SafeArea(
          child: _concursos.isEmpty
              ? Center(
                  child: Text(
                    'Nenhum concurso encontrado.',
                    style: TextStyle(color: textMuted),
                  ),
                )
              : SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      children: [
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
                              Container(
                                width: 1,
                                height: 24,
                                color: const Color(0xFF2A2E3D),
                              ),
                              Expanded(
                                child: _buildTab(
                                  'Pomodoro',
                                  Icons.local_fire_department,
                                  !isLivre,
                                  () => _mudarModo(ModoCronometro.pomodoroFoco),
                                  iconColor: Colors.redAccent,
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
                                    setState(
                                      () => _selectedConcursoId = novoId,
                                    );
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
                                    setState(() => _selectedMateriaId = novoId);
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
                                    : (novoId) => setState(
                                        () => _selectedTopicoId = novoId,
                                      ),
                              ),

                        const SizedBox(height: 20),

                        // MODO FOCO ASSISTIDO: espelha a sessão em uma
                        // notificação Android persistente (sobrevive ao app
                        // fechado) e oferece atalho ao Bem-estar Digital.
                        SwitchListTile(
                          value: _modoFocoAtivo,
                          onChanged: !_isPaused
                              ? null
                              : (ativo) =>
                                    setState(() => _modoFocoAtivo = ativo),
                          title: const Text('Modo foco assistido'),
                          subtitle: const Text(
                            'Mostra uma notificação com pausar/retomar/encerrar '
                            'e ajuda a bloquear distrações.',
                          ),
                          activeThumbColor: const Color(0xFF27ae60),
                        ),
                        if (_modoFocoAtivo &&
                            SessaoFocoHost.controllerOf(
                              context,
                            ).notificacaoSuportada)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => SessaoFocoHost.controllerOf(
                                context,
                              ).abrirBemEstarDigital(),
                              icon: const Icon(Icons.shield_outlined),
                              label: const Text(
                                'Configurar bloqueio no Bem-estar Digital',
                              ),
                            ),
                          ),

                        const SizedBox(height: 20),

                        // CICLO POMODORO
                        if (!isLivre) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildDot(
                                ativo:
                                    _modoAtual == ModoCronometro.pomodoroFoco,
                              ),
                              _buildDot(),
                              _buildDot(),
                              _buildDot(),
                              const SizedBox(width: 8),
                              Text(
                                'ciclo',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 12,
                                ),
                              ),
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
                                color: Colors.redAccent,
                              ),
                              const SizedBox(width: 8),
                              _buildPomodoroCard(
                                'PAUSA',
                                '5',
                                Icons.coffee,
                                _modoAtual == ModoCronometro.pomodoroPausa,
                                () => _mudarModo(ModoCronometro.pomodoroPausa),
                                color: Colors.blueAccent,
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
                          const SizedBox(height: 40),
                        ],

                        // RELÓGIO PRINCIPAL
                        Text(
                          _formatarTime(_segundosDisplay),
                          style: const TextStyle(
                            fontSize: 84,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 40),

                        // CONTROLES PRINCIPAIS
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 24,
                          runSpacing: 16,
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
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: cardColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFF2A2E3D),
                                    ),
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.stop,
                                      color: Colors.white70,
                                      size: 24,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 24),
                            // Botão Play / Pause
                            Semantics(
                              button: true,
                              label: _isPaused
                                  ? 'Continuar cronômetro'
                                  : 'Pausar cronômetro',
                              hint: 'Inicia ou pausa a contagem de tempo',
                              child: InkWell(
                                onTap: _pausarOuContinuar,
                                borderRadius: BorderRadius.circular(40),
                                child: Container(
                                  width: 80,
                                  height: 80,
                                  decoration: BoxDecoration(
                                    color: primaryColor,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: primaryColor.withValues(
                                          alpha: 0.4,
                                        ),
                                        blurRadius: 20,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    _isPaused ? Icons.play_arrow : Icons.pause,
                                    color: Colors.white,
                                    size: 40,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 24),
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
                                  width: 56,
                                  height: 56,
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
                                      size: 24,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  // ===========================================================================
  // WIDGETS AUXILIARES
  // ===========================================================================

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
        color: ativo ? const Color(0xFF27ae60) : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: ativo ? const Color(0xFF27ae60) : const Color(0xFF3B4053),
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

  Future<String?> _confirmarSaidaComTempoNaoSalvo() {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cardColor,
        title: const Text(
          'Sair sem salvar?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Você tem ${_formatarTime(_segundosTotaisEstudados)} de estudo. O que deseja fazer?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'cancelar'),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: Colors.white54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'descartar'),
            child: const Text(
              'Descartar',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, 'salvar'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF27ae60),
              foregroundColor: Colors.white,
            ),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }
}
