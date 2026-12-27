import 'app_theme.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'db/app_storage.dart';
import 'db/database_helper.dart';

enum ModoCronometro { livre, pomodoroFoco, pomodoroPausa, pomodoroLonga }

class CronometroFlutuante {
  static final CronometroFlutuante instancia = CronometroFlutuante._();
  CronometroFlutuante._();

  OverlayEntry? _overlayEntry;
  Timer? _timer;
  DateTime? _horaUltimoTick;

  // Notifiers para a interface reagir em tempo real sem reconstruir tudo
  final ValueNotifier<int> _segundosDisplay = ValueNotifier<int>(0);
  final ValueNotifier<bool> _isPaused = ValueNotifier<bool>(false);
  final ValueNotifier<ModoCronometro> _modoAtual =
      ValueNotifier<ModoCronometro>(ModoCronometro.livre);

  String? _concursoId;
  String? _materiaId;
  String? _topicoId;

  // Nomes para exibir nos "dropdowns" falsos
  String _concursoNome = 'Carregando...';
  String _materiaNome = 'Selecionar matéria...';
  final String _topicoNome = 'Geral (sem subtópico)...';

  int _segundosTotaisEstudados =
      0; // O que realmente vai pro banco (só Livre e Foco)
  int _segundosPomodoroRestantes = 25 * 60;

  void iniciar(
    BuildContext context, {
    required String concursoId,
    required String materiaId,
    String? topicoId,
  }) {
    if (_overlayEntry != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Já existe um cronômetro em andamento.')),
      );
      return;
    }

    _concursoId = concursoId;
    _materiaId = materiaId;
    _topicoId = topicoId;
    _segundosDisplay.value = 0;
    _segundosTotaisEstudados = 0;
    _segundosPomodoroRestantes = 25 * 60;
    _modoAtual.value = ModoCronometro.livre;
    _isPaused.value = false;
    _horaUltimoTick = DateTime.now();

    _carregarNomes(context);

    // Motor blindado: calcula a diferença de tempo real para não pausar se minimizar o app
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isPaused.value && _horaUltimoTick != null) {
        final agora = DateTime.now();
        final diff = agora.difference(_horaUltimoTick!).inSeconds;
        _horaUltimoTick = agora; // Reseta o marco temporal

        if (diff > 0) {
          _processarTick(diff);
        }
      }
    });

    _overlayEntry = OverlayEntry(
      builder: (context) => CronometroFlutuanteWidget(
        segundosNotifier: _segundosDisplay,
        isPausedNotifier: _isPaused,
        modoNotifier: _modoAtual,
        materiaNome: _materiaNome,
        topicoNome: _topicoNome,
        onMudarModo: _mudarModo,
        onPauseToggle: _pausarOuContinuar,
        onStopAndSave: (ctx) => _pararESalvar(ctx),
        onCloseDiscard: (ctx) => _confirmarDescarte(ctx),
      ),
    );

    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);
  }

  void _processarTick(int segundosPassados) {
    if (_modoAtual.value == ModoCronometro.livre) {
      _segundosTotaisEstudados += segundosPassados;
      _segundosDisplay.value = _segundosTotaisEstudados;
    } else if (_modoAtual.value == ModoCronometro.pomodoroFoco) {
      _segundosTotaisEstudados +=
          segundosPassados; // Foco também conta como estudo!
      _segundosPomodoroRestantes -= segundosPassados;
      if (_segundosPomodoroRestantes <= 0) {
        _segundosPomodoroRestantes = 0;
        _isPaused.value = true; // Auto-pausa ao fim do Pomodoro
      }
      _segundosDisplay.value = _segundosPomodoroRestantes;
    } else {
      // Pausas do pomodoro (não contabilizam tempo de estudo no banco)
      _segundosPomodoroRestantes -= segundosPassados;
      if (_segundosPomodoroRestantes <= 0) {
        _segundosPomodoroRestantes = 0;
        _isPaused.value = true;
      }
      _segundosDisplay.value = _segundosPomodoroRestantes;
    }
  }

  Future<void> _carregarNomes(BuildContext context) async {
    final concursos = await DatabaseHelper.instance.getConcursos();
    final materias = await DatabaseHelper.instance.getMateriasPorConcurso(
      _concursoId!,
    );

    _concursoNome =
        concursos.firstWhere(
          (c) => c['id'].toString() == _concursoId,
          orElse: () => const {},
        )['nome'] ??
        'Concurso';
    _materiaNome =
        materias.firstWhere(
          (m) => m['id'].toString() == _materiaId,
          orElse: () => const {},
        )['nome'] ??
        'Matéria';

    // Simples notificação para o UI se reconstruir com os nomes corretos
    _isPaused.value = _isPaused.value;
  }

  void _mudarModo(ModoCronometro novoModo) {
    _modoAtual.value = novoModo;
    _isPaused.value = true;
    _horaUltimoTick = DateTime.now();

    switch (novoModo) {
      case ModoCronometro.livre:
        _segundosDisplay.value = _segundosTotaisEstudados;
        break;
      case ModoCronometro.pomodoroFoco:
        _segundosPomodoroRestantes = 25 * 60;
        _segundosDisplay.value = _segundosPomodoroRestantes;
        break;
      case ModoCronometro.pomodoroPausa:
        _segundosPomodoroRestantes = 5 * 60;
        _segundosDisplay.value = _segundosPomodoroRestantes;
        break;
      case ModoCronometro.pomodoroLonga:
        _segundosPomodoroRestantes = 15 * 60;
        _segundosDisplay.value = _segundosPomodoroRestantes;
        break;
    }
  }

  void _pausarOuContinuar() {
    if (_isPaused.value) {
      _horaUltimoTick = DateTime.now(); // Marca o tempo de retorno
      _isPaused.value = false;
    } else {
      // Calcula fração pendente antes de pausar
      if (_horaUltimoTick != null) {
        final diff = DateTime.now().difference(_horaUltimoTick!).inSeconds;
        if (diff > 0) _processarTick(diff);
      }
      _isPaused.value = true;
      _horaUltimoTick = null;
    }
  }

  Future<void> _pararESalvar(BuildContext context) async {
    if (!_isPaused.value) {
      _pausarOuContinuar(); // Força pausa para capturar o último segundo
    }

    if (_segundosTotaisEstudados == 0) {
      _fechar();
      return;
    }

    try {
      final sessao = {
        'id': 'sess_${DateTime.now().millisecondsSinceEpoch}',
        'concursoId': _concursoId,
        'concursoNome': _concursoNome,
        'materiaId': _materiaId,
        'materiaNome': _materiaNome,
        'topicoId': _topicoId,
        'data': DateTime.now().toIso8601String().substring(0, 10),
        'horaInicio': DateTime.now()
            .subtract(Duration(seconds: _segundosTotaisEstudados))
            .toIso8601String(),
        'duracaoSegundos': _segundosTotaisEstudados,
        'origem': 'mobile_flutuante_pro',
      };

      final storage = await AppStorage.getInstance();
      await storage.registrarSessaoLocal(sessao);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Estudo de ${_formatarS(_segundosTotaisEstudados)} salvo!',
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: context.cores.sucesso,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      _fechar();
    }
  }

  Future<void> _confirmarDescarte(BuildContext context) async {
    final descartar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1a1e2a),
        title: const Text(
          'Descartar estudo?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'O cronômetro será fechado sem salvar. Tem certeza?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: Colors.white54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: context.cores.erro),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (descartar == true) _fechar();
  }

  void _fechar() {
    _timer?.cancel();
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  String _formatarS(int segundos) {
    final m = (segundos ~/ 60).toString().padLeft(2, '0');
    final s = (segundos % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

// ============================================================================
// UI FLUTUANTE (DESIGN BASEADO NA IMAGEM)
// ============================================================================

class CronometroFlutuanteWidget extends StatefulWidget {
  final ValueNotifier<int> segundosNotifier;
  final ValueNotifier<bool> isPausedNotifier;
  final ValueNotifier<ModoCronometro> modoNotifier;
  final String materiaNome;
  final String topicoNome;
  final Function(ModoCronometro) onMudarModo;
  final VoidCallback onPauseToggle;
  final Function(BuildContext) onStopAndSave;
  final Function(BuildContext) onCloseDiscard;

  const CronometroFlutuanteWidget({
    super.key,
    required this.segundosNotifier,
    required this.isPausedNotifier,
    required this.modoNotifier,
    required this.materiaNome,
    required this.topicoNome,
    required this.onMudarModo,
    required this.onPauseToggle,
    required this.onStopAndSave,
    required this.onCloseDiscard,
  });

  @override
  State<CronometroFlutuanteWidget> createState() => _CronometroWidgetUIState();
}

class _CronometroWidgetUIState extends State<CronometroFlutuanteWidget> {
  double top = 100.0;
  double left = 40.0;
  bool _isMinimized = false;

  // Cores do Tema da Imagem
  final Color bgColor = const Color(0xFF141721);
  final Color cardColor = const Color(0xFF1C202E);
  final Color primaryColor = const Color(0xFF7F63F4); // Roxo do botão play
  final Color textColor = Colors.white;
  final Color textMuted = const Color(0xFF868C9E);

  String _formatTime(int segundos) {
    final m = (segundos ~/ 60).toString().padLeft(2, '0');
    final s = (segundos % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.of(context).size;

    // Impede que o widget suma da tela
    if (left > tela.width - 50) left = tela.width - 80;
    if (top > tela.height - 50) top = tela.height - 80;
    if (left < 0) left = 10;
    if (top < 0) top = 40;

    return Positioned(
      top: top,
      left: left,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            top += details.delta.dy;
            left += details.delta.dx;
          });
        },
        child: Material(
          color: Colors.transparent,
          child: _isMinimized ? _buildMinimized() : _buildMaximized(),
        ),
      ),
    );
  }

  Widget _buildMinimized() {
    return Container(
      width: 140,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: cardColor, width: 2),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 10),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: () => setState(() => _isMinimized = false),
            child: const Icon(
              Icons.open_in_full,
              color: Colors.white54,
              size: 18,
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: widget.segundosNotifier,
            builder: (_, seg, _) => Text(
              _formatTime(seg),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: widget.isPausedNotifier,
            builder: (_, isPaused, _) => GestureDetector(
              onTap: widget.onPauseToggle,
              child: Icon(
                isPaused ? Icons.play_arrow : Icons.pause,
                color: primaryColor,
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMaximized() {
    return Container(
      width: (MediaQuery.sizeOf(context).width - 16)
          .clamp(140.0, 320.0)
          .toDouble(),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // HEADER ARRASTÁVEL
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
            decoration: const BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    color: Colors.white70,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'CRONÔMETRO',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: () => setState(() => _isMinimized = true),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.remove,
                        color: Colors.white54,
                        size: 20,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => widget.onCloseDiscard(context),
                    child: const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Icon(Icons.close, color: Colors.white54, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFF2A2E3D)),

          ValueListenableBuilder<ModoCronometro>(
            valueListenable: widget.modoNotifier,
            builder: (context, modoAtual, child) {
              final isLivre = modoAtual == ModoCronometro.livre;

              return Column(
                children: [
                  // TABS (Livre / Pomodoro)
                  Row(
                    children: [
                      Expanded(
                        child: _buildTab(
                          'Livre',
                          Icons.timer,
                          isLivre,
                          () => widget.onMudarModo(ModoCronometro.livre),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 24,
                        color: const Color(0xFF2A2E3D),
                      ), // Divisor
                      Expanded(
                        child: _buildTab(
                          'Pomodoro',
                          Icons.local_fire_department,
                          !isLivre,
                          () => widget.onMudarModo(ModoCronometro.pomodoroFoco),
                          iconColor: context.cores.erro,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 1, color: Color(0xFF2A2E3D)),

                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        // SELECTORS FALSOS (Exibe o que está sendo estudado)
                        _buildFakeDropdown(widget.materiaNome),
                        const SizedBox(height: 8),
                        _buildFakeDropdown(widget.topicoNome),
                        const SizedBox(height: 16),

                        // CICLO POMODORO (Visível apenas se modo Pomodoro)
                        if (!isLivre) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildDot(
                                ativo: modoAtual == ModoCronometro.pomodoroFoco,
                              ),
                              _buildDot(),
                              _buildDot(),
                              _buildDot(),
                              const SizedBox(width: 8),
                              Text(
                                'ciclo 1/4',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildPomodoroCard(
                                'FOCO',
                                '25',
                                Icons.my_location,
                                modoAtual == ModoCronometro.pomodoroFoco,
                                () => widget.onMudarModo(
                                  ModoCronometro.pomodoroFoco,
                                ),
                                color: context.cores.erro,
                              ),
                              const SizedBox(width: 8),
                              _buildPomodoroCard(
                                'PAUSA',
                                '5',
                                Icons.coffee,
                                modoAtual == ModoCronometro.pomodoroPausa,
                                () => widget.onMudarModo(
                                  ModoCronometro.pomodoroPausa,
                                ),
                                color: context.cores.marca,
                              ),
                              const SizedBox(width: 8),
                              _buildPomodoroCard(
                                'LONGA',
                                '15',
                                Icons.weekend,
                                modoAtual == ModoCronometro.pomodoroLonga,
                                () => widget.onMudarModo(
                                  ModoCronometro.pomodoroLonga,
                                ),
                                color: primaryColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                        ],

                        // RELÓGIO PRINCIPAL
                        ValueListenableBuilder<int>(
                          valueListenable: widget.segundosNotifier,
                          builder: (context, segundos, child) {
                            return Text(
                              _formatTime(segundos),
                              style: const TextStyle(
                                fontSize: 64,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                fontFeatures: [FontFeature.tabularFigures()],
                                height: 1,
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 24),

                        // CONTROLES
                        ValueListenableBuilder<bool>(
                          valueListenable: widget.isPausedNotifier,
                          builder: (context, isPaused, child) {
                            return Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 16,
                              runSpacing: 12,
                              children: [
                                // Botão Parar e Salvar (Quadrado)
                                Semantics(
                                  button: true,
                                  label: 'Parar e salvar cronômetro',
                                  child: GestureDetector(
                                    onTap: () => widget.onStopAndSave(context),
                                    child: Container(
                                      width: 44,
                                      height: 44,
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
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                // Botão Principal Play/Pause
                                GestureDetector(
                                  onTap: widget.onPauseToggle,
                                  child: Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      color: primaryColor,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: primaryColor.withValues(
                                            alpha: 0.4,
                                          ),
                                          blurRadius: 15,
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      isPaused ? Icons.play_arrow : Icons.pause,
                                      color: Colors.white,
                                      size: 36,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                // Botão Reset (Apenas reinicia o contador atual)
                                GestureDetector(
                                  onTap: () {
                                    if (modoAtual == ModoCronometro.livre) {
                                      return; // Livre não reseta
                                    }
                                    widget.onMudarModo(modoAtual);
                                  },
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: cardColor,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: const Color(0xFF2A2E3D),
                                      ),
                                    ),
                                    child: const Center(
                                      child: Icon(
                                        Icons.refresh,
                                        color: Colors.white54,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTab(
    String title,
    IconData icon,
    bool isActive,
    VoidCallback onTap, {
    Color iconColor = Colors.white70,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        color: isActive ? cardColor : Colors.transparent,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: isActive ? iconColor : textMuted, size: 16),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: isActive ? textColor : textMuted,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFakeDropdown(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2A2E3D)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: textMuted, fontSize: 13),
            ),
          ),
          Icon(Icons.arrow_drop_down, color: textMuted, size: 18),
        ],
      ),
    );
  }

  Widget _buildDot({bool ativo = false}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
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
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.1) : cardColor,
            borderRadius: BorderRadius.circular(8),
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
                  Icon(icon, color: isSelected ? color : textMuted, size: 10),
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
              const SizedBox(height: 6),
              Text(
                min,
                style: TextStyle(
                  color: isSelected ? textColor : textMuted,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
              ),
              Text('min', style: TextStyle(color: textMuted, fontSize: 10)),
            ],
          ),
        ),
      ),
    );
  }
}
