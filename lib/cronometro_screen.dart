import 'app_theme.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'db/app_storage.dart';
import 'db/database_helper.dart';
import 'log_utils.dart';
import 'servicos/subtopicos_service.dart';
import 'widgets/sessao_foco_host.dart';
import 'desktop/layout_desktop.dart';
part 'cronometro_screen_widgets.dart';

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

  /// Subtópicos do tópico escolhido (pendentes primeiro) e o selecionado.
  List<Map<String, dynamic>> _subtopicosDoTopico = [];
  String? _selectedSubtopicoId;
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
        _subtopicosDoTopico = [];
        _selectedSubtopicoId = null;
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
    await _carregarSubtopicos(topicoEscolhido);
  }

  /// Carrega os subtópicos do tópico (ou limpa se não há tópico/subtópicos).
  /// Trocar de tópico sempre desfaz a escolha de subtópico.
  Future<void> _carregarSubtopicos(String? topicoId) async {
    final subs = topicoId == null
        ? <Map<String, dynamic>>[]
        : await SubtopicosService.doTopico(topicoId);
    if (!mounted) return;
    setState(() {
      _subtopicosDoTopico = subs;
      _selectedSubtopicoId = null;
    });
  }

  // ===========================================================================
  // LÓGICA DO CRONÔMETRO (BLINDADA)
  // ===========================================================================

  void _atualizar(VoidCallback mudanca) => setState(mudanca);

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
          backgroundColor: context.cores.sucesso,
        ),
      );
    }

    setState(() {
      _segundosTotaisEstudados = 0;
      if (_modoAtual == ModoCronometro.livre) _segundosDisplay = 0;
    });

    await _perguntarSubtopicoEstudado();

    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  /// Depois de salvar a sessão, pergunta se o subtópico escolhido já foi
  /// estudado. Estudar alguns minutos não significa ter terminado o subtópico,
  /// então a resposta padrão é "Ainda não". Subtópico já estudado não pergunta.
  Future<void> _perguntarSubtopicoEstudado() async {
    final id = _selectedSubtopicoId;
    if (id == null || !mounted) return;
    final sub = _subtopicosDoTopico.where((s) => s['id'].toString() == id);
    if (sub.isEmpty || SubtopicosService.estaEstudado(sub.first)) return;
    final nome = (sub.first['nome'] ?? '').toString();

    final marcar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Marcar como estudado?'),
        content: Text('Você terminou o subtópico "$nome"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ainda não'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sim, estudado'),
          ),
        ],
      ),
    );
    if (marcar == true) {
      await SubtopicosService.definirEstudado(id, true);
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
              : usarLayoutDesktop()
              ? _corpoDesktop(context, isLivre)
              : Column(
                  children: [
                    // Seletores e ciclo Pomodoro rolam; o relógio com os
                    // botões fica sempre visível embaixo.
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                        child: Column(
                          children: [
                            ..._ajustesDaSessao(context, isLivre),
                            ..._cartoesPomodoro(isLivre),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      key: const Key('painel-relogio-fixo'),
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: Column(
                        children: _relogioEControles(compacto: true),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  // ===========================================================================
  // WIDGETS AUXILIARES
  // ===========================================================================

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
            child: Text(
              'Descartar',
              style: TextStyle(color: context.cores.erro),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, 'salvar'),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.cores.sucesso,
              foregroundColor: Colors.white,
            ),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }
}
