import '../app_theme.dart';
import '../log_utils.dart';
import '../servicos/caderno_erros_service.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models/concurso.dart';
import '../domain/models/materia.dart';
import '../domain/models/simulado.dart';
import '../domain/repositories/domain_repository.dart';
import '../modelos/questao.dart';
import '../servicos/banco_questoes_service.dart';
import '../servicos/simulado_cronometrado.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

part 'tela_simulado_cronometrado_desktop.dart';

/// Simulado cronometrado montado com questões do Banco de Questões
/// (issue #36). Regras em `docs/questoes/simulado-cronometrado.md`.
class TelaSimuladoCronometrado extends StatefulWidget {
  const TelaSimuladoCronometrado({
    super.key,
    required this.concurso,
    required this.materias,
    this.servico,
    this.salvar,
    this.agora,
  });

  final Concurso concurso;
  final List<Materia> materias;
  final BancoQuestoesService? servico;

  /// Grava o simulado corrigido; `null` usa o [DomainRepository].
  final Future<void> Function(Simulado simulado)? salvar;

  /// Relógio injetável para testes.
  final DateTime Function()? agora;

  @override
  State<TelaSimuladoCronometrado> createState() =>
      _TelaSimuladoCronometradoState();
}

enum _Etapa { configuracao, prova, resultado }

class _TelaSimuladoCronometradoState extends State<TelaSimuladoCronometrado> {
  late final BancoQuestoesService _servico =
      widget.servico ?? BancoQuestoesService();
  DateTime _agora() => (widget.agora ?? DateTime.now)();

  _Etapa _etapa = _Etapa.configuracao;
  bool _carregando = true;
  List<Questao> _banco = [];
  List<String> _bancas = [];
  String _banca = '';
  final Map<String, int> _quantidades = {};
  final TextEditingController _minutos = TextEditingController(text: '60');

  MontagemSimulado? _montagem;
  final Map<int, int> _respostas = {};
  int _atual = 0;
  DateTime? _inicio;
  Duration _restante = Duration.zero;
  Timer? _timer;
  CorrecaoSimulado? _correcao;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _minutos.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final banco = await _servico.listarQuestoes();
    final bancas = await _servico.valoresDistintos('banca');
    if (!mounted) return;
    setState(() {
      _banco = banco;
      _bancas = bancas;
      _carregando = false;
    });
  }

  Duration get _duracao =>
      Duration(minutes: int.tryParse(_minutos.text.trim()) ?? 0);

  int get _totalPedido => _quantidades.values.fold(0, (a, b) => a + b);

  void _iniciar() {
    final montagem = montarSimulado(
      banco: _banco,
      materias: widget.materias,
      quantidades: _quantidades,
      banca: _banca,
    );
    if (!montagem.completa) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Faltam questões no banco para a distribuição.'),
        ),
      );
      return;
    }
    _inicio = _agora();
    setState(() {
      _montagem = montagem;
      _respostas.clear();
      _atual = 0;
      _restante = _duracao;
      _etapa = _Etapa.prova;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tique());
  }

  void _tique() {
    final restante = _duracao - _agora().difference(_inicio!);
    if (restante <= Duration.zero) {
      _entregar();
      return;
    }
    if (mounted) setState(() => _restante = restante);
  }

  Future<void> _confirmarEntrega() async {
    final semResposta = _montagem!.questoes.length - _respostas.length;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Entregar o simulado?'),
        content: Text(
          semResposta == 0
              ? 'Todas as questões foram respondidas.'
              : '$semResposta questão(ões) sem resposta contam como erro.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Entregar'),
          ),
        ],
      ),
    );
    if (confirmar == true) await _entregar();
  }

  Future<void> _entregar() async {
    if (_etapa != _Etapa.prova || _salvando) return;
    _timer?.cancel();
    _salvando = true;
    final montagem = _montagem!;
    final correcao = corrigirSimulado(montagem.questoes, _respostas);
    final agora = _agora();
    var usado = agora.difference(_inicio!);
    if (usado > _duracao) usado = _duracao;
    final simulado = simuladoDaCorrecao(
      id: 'sim_${agora.microsecondsSinceEpoch}',
      concursoId: widget.concurso.id,
      nome: 'Simulado cronometrado',
      data: agora,
      correcao: correcao,
      duracao: _duracao,
      tempoUsado: usado,
      banca: _banca,
    );
    if (widget.salvar != null) {
      await widget.salvar!(simulado);
    } else {
      final repository = await DomainRepository.create();
      final todos = await repository.listarSimulados();
      await repository.salvarSimulados([...todos, simulado]);
      // Questões erradas/em branco vão para o caderno de erros (#76).
      try {
        await CadernoErrosService().registrarResultados(
          concursoId: widget.concurso.id,
          respostas: [
            for (var i = 0; i < montagem.questoes.length; i++)
              (
                questao: montagem.questoes[i].questao,
                materiaId: montagem.questoes[i].materiaId,
                resposta: _respostas[i],
                banca: _banca,
              ),
          ],
          agora: agora,
        );
      } catch (e) {
        logErroTratado('TelaSimuladoCronometrado.cadernoErros', e);
      }
    }
    if (!mounted) return;
    setState(() {
      _correcao = correcao;
      _etapa = _Etapa.resultado;
      _salvando = false;
    });
  }

  void _atualizar(VoidCallback mudanca) => setState(mudanca);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _etapa != _Etapa.prova,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmarEntrega();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(switch (_etapa) {
            _Etapa.configuracao => 'Simulado cronometrado',
            _Etapa.prova => _formatarTempo(_restante),
            _Etapa.resultado => 'Resultado',
          }),
          actions: [
            if (_etapa == _Etapa.prova)
              TextButton(
                onPressed: _confirmarEntrega,
                child: const Text('Entregar'),
              ),
          ],
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : switch (_etapa) {
                _Etapa.prova when usarLayoutDesktop() => _provaDesktop(),
                _Etapa.prova => _prova(),
                _Etapa.configuracao when usarLayoutDesktop() => LarguraMaxima(
                  child: _configuracao(),
                ),
                _Etapa.configuracao => _configuracao(),
                _Etapa.resultado when usarLayoutDesktop() => LarguraMaxima(
                  child: _resultado(),
                ),
                _Etapa.resultado => _resultado(),
              },
      ),
    );
  }

  Widget _configuracao() {
    if (widget.materias.isEmpty) {
      return const _Aviso(
        'Cadastre as matérias deste concurso para montar o simulado.',
      );
    }
    if (_banco.isEmpty) {
      return const _Aviso(
        'O Banco de Questões está vazio. Cadastre ou importe questões '
        '(Banco de Questões → menu → Importar questões).',
      );
    }
    final disponiveis = questoesDisponiveis(
      banco: _banco,
      materias: widget.materias,
      banca: _banca,
    );
    final faltaAlguma = widget.materias.any(
      (m) => (_quantidades[m.id] ?? 0) > (disponiveis[m.id] ?? 0),
    );
    final podeIniciar =
        _totalPedido > 0 && _duracao.inMinutes > 0 && !faltaAlguma;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Monte como a prova real: tempo total e quantas questões de cada '
          'matéria. As questões são sorteadas do seu Banco de Questões.',
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('simulado_minutos'),
          controller: _minutos,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Tempo total (minutos)',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _banca,
          decoration: const InputDecoration(
            labelText: 'Banca',
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('Todas')),
            for (final banca in _bancas)
              DropdownMenuItem(value: banca, child: Text(banca)),
          ],
          onChanged: (valor) => setState(() => _banca = valor ?? ''),
        ),
        const SizedBox(height: 16),
        for (final materia in widget.materias)
          _LinhaMateria(
            materia: materia,
            quantidade: _quantidades[materia.id] ?? 0,
            disponiveis: disponiveis[materia.id] ?? 0,
            onChanged: (valor) =>
                setState(() => _quantidades[materia.id] = valor),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('simulado_iniciar'),
          onPressed: podeIniciar ? _iniciar : null,
          icon: const Icon(Icons.play_arrow),
          label: Text('Iniciar ($_totalPedido questões)'),
        ),
      ],
    );
  }

  Widget _prova() {
    final questoes = _montagem!.questoes;
    final item = questoes[_atual];
    final materia = widget.materias
        .firstWhere((m) => m.id == item.materiaId)
        .nome;
    return Column(
      children: [
        LinearProgressIndicator(value: (_atual + 1) / questoes.length),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Questão ${_atual + 1} de ${questoes.length} · $materia',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 12),
              Text(item.questao.enunciado),
              const SizedBox(height: 12),
              RadioGroup<int>(
                groupValue: _respostas[_atual],
                onChanged: (valor) {
                  if (valor != null) setState(() => _respostas[_atual] = valor);
                },
                child: Column(
                  children: [
                    for (var i = 0; i < item.questao.alternativas.length; i++)
                      RadioListTile<int>(
                        value: i,
                        title: Text(
                          '${String.fromCharCode(65 + i)}) '
                          '${item.questao.alternativas[i]}',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: _atual == 0
                      ? null
                      : () => setState(() => _atual--),
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Anterior'),
                ),
                const Spacer(),
                Text('${_respostas.length}/${questoes.length} respondidas'),
                const Spacer(),
                if (_atual < questoes.length - 1)
                  TextButton.icon(
                    onPressed: () => setState(() => _atual++),
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('Próxima'),
                  )
                else
                  FilledButton(
                    onPressed: _confirmarEntrega,
                    child: const Text('Entregar'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _resultado() {
    final correcao = _correcao!;
    final questoes = _montagem!.questoes;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${correcao.notaGeral.toStringAsFixed(1)}%',
          key: const Key('simulado_nota'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.displaySmall,
        ),
        Text(
          '${correcao.acertos} de ${correcao.total} questões. '
          'Salvo nos simulados deste concurso.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        for (final materia in widget.materias)
          if (correcao.notasPorMateria.containsKey(materia.id))
            ListTile(
              dense: true,
              title: Text(materia.nome),
              trailing: Text(
                '${correcao.notasPorMateria[materia.id]!.toStringAsFixed(1)}%',
              ),
            ),
        const Divider(),
        for (var i = 0; i < questoes.length; i++)
          _Correcao(
            numero: i + 1,
            questao: questoes[i].questao,
            resposta: _respostas[i],
          ),
      ],
    );
  }

  static String _formatarTempo(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}

class _LinhaMateria extends StatelessWidget {
  const _LinhaMateria({
    required this.materia,
    required this.quantidade,
    required this.disponiveis,
    required this.onChanged,
  });

  final Materia materia;
  final int quantidade;
  final int disponiveis;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final falta = quantidade > disponiveis;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(materia.nome),
      subtitle: Text(
        falta
            ? 'Só $disponiveis no banco'
            : '$disponiveis disponível(is) no banco',
        style: falta
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Menos',
            onPressed: quantidade == 0 ? null : () => onChanged(quantidade - 1),
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text('$quantidade'),
          IconButton(
            key: Key('simulado_mais_${materia.id}'),
            tooltip: 'Mais',
            onPressed: () => onChanged(quantidade + 1),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}

class _Correcao extends StatelessWidget {
  const _Correcao({
    required this.numero,
    required this.questao,
    required this.resposta,
  });

  final int numero;
  final Questao questao;
  final int? resposta;

  @override
  Widget build(BuildContext context) {
    final acertou = resposta == questao.gabarito;
    String letra(int i) => String.fromCharCode(65 + i);
    return ExpansionTile(
      leading: Icon(
        acertou ? Icons.check_circle : Icons.cancel,
        color: acertou ? context.cores.sucesso : context.cores.erro,
      ),
      title: Text(
        '$numero. ${questao.enunciado}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(questao.enunciado),
        const SizedBox(height: 8),
        Text(
          resposta == null
              ? 'Sem resposta'
              : 'Sua resposta: ${letra(resposta!)}',
        ),
        Text(
          'Gabarito: ${letra(questao.gabarito)}) '
          '${questao.alternativas[questao.gabarito]}',
        ),
        if (questao.comentario.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(questao.comentario),
        ],
      ],
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(texto, textAlign: TextAlign.center),
      ),
    );
  }
}
