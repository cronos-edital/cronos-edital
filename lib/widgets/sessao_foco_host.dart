import 'package:flutter/material.dart';

import '../domain/models/sessao_foco.dart';
import '../servicos/sessao_foco_controller.dart';

class SessaoFocoHost extends StatefulWidget {
  final SessaoFocoController controller;
  final Widget child;

  /// Chamado quando o usuário escolhe "Continuar" na recuperação: o app abre
  /// a tela do cronômetro, que retoma a sessão gravada.
  final VoidCallback? onContinuar;

  const SessaoFocoHost({
    super.key,
    required this.controller,
    required this.child,
    this.onContinuar,
  });

  static SessaoFocoController controllerOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_SessaoFocoScope>();
    assert(scope != null, 'SessaoFocoHost não encontrado no contexto');
    return scope!.controller;
  }

  @override
  State<SessaoFocoHost> createState() => _SessaoFocoHostState();
}

class _SessaoFocoHostState extends State<SessaoFocoHost>
    with WidgetsBindingObserver {
  String? _dialogShownForSessionId;
  Future<void> _lifecycleQueue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycleQueue = _initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _lifecycleQueue = _lifecycleQueue.then((_) => _synchronize());
  }

  Future<void> _initialize() async {
    await widget.controller.inicializar();
    await _synchronize();
  }

  Future<void> _synchronize() async {
    await widget.controller.sincronizarComAndroid();
    if (!mounted) return;
    await _showRecoveryIfNeeded();
  }

  Future<void> _showRecoveryIfNeeded() async {
    final session = widget.controller.sessaoAtual;
    if (session == null || session.estado != EstadoSessaoFoco.executando) {
      return;
    }
    if (_dialogShownForSessionId == session.id) return;
    _dialogShownForSessionId = session.id;

    final action = await showDialog<_RecoveryAction>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sessão interrompida'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(session.materiaNome),
            const SizedBox(height: 8),
            Text(_formatDuration(widget.controller.duracaoEm(DateTime.now()))),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _RecoveryAction.continueSession),
            child: const Text('Continuar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _RecoveryAction.finishAndSave),
            child: const Text('Encerrar e salvar'),
          ),
        ],
      ),
    );

    if (action == _RecoveryAction.finishAndSave) {
      await widget.controller.encerrarESalvar();
    } else if (action == _RecoveryAction.continueSession) {
      widget.onContinuar?.call();
    }
  }

  String _formatDuration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final hours = (safe ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((safe % 3600) ~/ 60).toString().padLeft(2, '0');
    final remaining = (safe % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$remaining';
  }

  @override
  Widget build(BuildContext context) =>
      _SessaoFocoScope(controller: widget.controller, child: widget.child);
}

class _SessaoFocoScope extends InheritedNotifier<SessaoFocoController> {
  final SessaoFocoController controller;

  const _SessaoFocoScope({required this.controller, required super.child})
    : super(notifier: controller);
}

enum _RecoveryAction { continueSession, finishAndSave }
