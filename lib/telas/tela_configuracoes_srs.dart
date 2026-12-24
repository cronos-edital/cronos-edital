import 'dart:convert';

import 'package:flutter/material.dart';

import '../db/app_storage.dart';
import '../log_utils.dart';
import '../srs/fsrs.dart';
import '../srs/fsrs_otimizador.dart';
import '../srs/revlog.dart';
import '../srs/srs_config.dart';

/// Configurações de repetição espaçada: algoritmo (SM-2/FSRS), retenção
/// desejada, intervalo máximo, algoritmo por baralho, recálculo pelo
/// histórico, otimizador de parâmetros e retenção real.
class TelaConfiguracoesSrs extends StatefulWidget {
  const TelaConfiguracoesSrs({super.key, this.concursoId});

  /// Quando informado, a lista de baralhos mostra só os deste concurso.
  final String? concursoId;

  @override
  State<TelaConfiguracoesSrs> createState() => _TelaConfiguracoesSrsState();
}

class _TelaConfiguracoesSrsState extends State<TelaConfiguracoesSrs> {
  SrsConfig _config = SrsConfig.atual.value;
  List<Map<String, dynamic>> _decks = [];
  List<dynamic> _log = [];
  bool _carregando = true;
  bool _ocupado = false;
  String? _statusOtimizador;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<List<dynamic>> _ler(AppStorage s, String chave) async {
    try {
      return await s.lerListaJsonProtegida(chave, origem: 'config_srs');
    } catch (e) {
      logErroTratado('TelaConfiguracoesSrs._ler[$chave]', e);
      return [];
    }
  }

  Future<void> _carregar() async {
    final s = await AppStorage.getInstance();
    final config = await SrsConfig.carregar(s);
    final decks = (await _ler(s, 'ct_flashcard_decks'))
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .where(
          (d) =>
              widget.concursoId == null ||
              d['concursoId']?.toString() == widget.concursoId,
        )
        .toList();
    final log = await _ler(s, 'ct_flashcard_log');
    if (!mounted) return;
    setState(() {
      _config = config;
      _decks = decks;
      _log = log;
      _carregando = false;
    });
  }

  Future<void> _salvar(SrsConfig nova) async {
    await nova.salvar();
    if (mounted) setState(() => _config = nova);
  }

  Future<void> _definirAlgoritmoDeck(String deckId, String? alg) async {
    final s = await AppStorage.getInstance();
    final todos = (await _ler(s, 'ct_flashcard_decks')).toList();
    for (var i = 0; i < todos.length; i++) {
      final d = todos[i];
      if (d is Map && d['id']?.toString() == deckId) {
        final novo = Map<String, dynamic>.from(d);
        if (alg == null) {
          novo.remove('srsAlgoritmo');
        } else {
          novo['srsAlgoritmo'] = alg;
        }
        todos[i] = novo;
      }
    }
    await s.setString('ct_flashcard_decks', jsonEncode(todos));
    await _carregar();
  }

  Future<void> _recalcularPeloHistorico() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Recalcular agendamento com FSRS'),
        content: const Text(
          'O estado de memória de cada card será reconstruído a partir do '
          'histórico de revisões. Cards sem histórico usam uma conversão '
          'aproximada do SM-2. Os dados do SM-2 continuam guardados: você '
          'pode voltar a ele quando quiser.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Recalcular'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    setState(() => _ocupado = true);
    try {
      final s = await AppStorage.getInstance();
      final cards = (await _ler(
        s,
        'ct_flashcards',
      )).whereType<Map>().map(Map<String, dynamic>.from).toList();
      await s.criarBackupColecao(
        'ct_flashcards',
        reason: 'antes_recalculo_fsrs',
      );
      final r = migrarCardsParaFsrs(cards, _log, _config);
      await s.setString('ct_flashcards', jsonEncode(r.cards));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${r.peloHistorico} card(s) pelo histórico, '
            '${r.aproximados} por conversão do SM-2.',
          ),
        ),
      );
    } catch (e) {
      logErroTratado('TelaConfiguracoesSrs._recalcular', e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível recalcular: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _otimizar() async {
    setState(() {
      _ocupado = true;
      _statusOtimizador = 'Otimizando… isso pode levar alguns segundos.';
    });
    try {
      final resultado = await FsrsOtimizador().otimizar(
        revlogPorCard(_log),
        inicial: _config.parametrosEfetivos,
      );
      if (!mounted) return;
      if (!resultado.aplicavel) {
        setState(() => _statusOtimizador = resultado.motivo);
        return;
      }
      final aplicar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Novos parâmetros encontrados'),
          content: Text(
            'Revisões analisadas: ${resultado.amostras}\n'
            'Log-loss: ${resultado.logLossAntes.toStringAsFixed(4)} → '
            '${resultado.logLossDepois.toStringAsFixed(4)}\n'
            'RMSE: ${resultado.rmseAntes.toStringAsFixed(4)} → '
            '${resultado.rmseDepois.toStringAsFixed(4)}\n\n'
            'Aplicar os parâmetros ajustados ao seu histórico?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Manter atuais'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      );
      if (aplicar == true) {
        await _salvar(
          _config.copyWith(
            parametros: resultado.parametros,
            parametrosOtimizadosEm: DateTime.now(),
          ),
        );
        setState(() => _statusOtimizador = 'Parâmetros aplicados.');
      } else {
        setState(() => _statusOtimizador = 'Parâmetros mantidos.');
      }
    } catch (e) {
      logErroTratado('TelaConfiguracoesSrs._otimizar', e);
      if (mounted) setState(() => _statusOtimizador = 'Falha: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Repetição espaçada')),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : AbsorbPointer(
              absorbing: _ocupado,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_ocupado) const LinearProgressIndicator(),
                  _secaoAlgoritmo(),
                  const Divider(height: 32),
                  _secaoFsrs(),
                  const Divider(height: 32),
                  _secaoRetencaoReal(),
                  if (_decks.isNotEmpty) ...[
                    const Divider(height: 32),
                    _secaoBaralhos(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _titulo(String texto) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      texto,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
    ),
  );

  Widget _secaoAlgoritmo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo('Algoritmo'),
        RadioGroup<AlgoritmoSrs>(
          groupValue: _config.algoritmo,
          onChanged: (v) {
            if (v != null) _salvar(_config.copyWith(algoritmo: v));
          },
          child: const Column(
            children: [
              RadioListTile<AlgoritmoSrs>(
                value: AlgoritmoSrs.fsrs,
                title: Text('FSRS-6'),
                subtitle: Text(
                  'Modelo de memória moderno (padrão do Anki desde a 23.10). '
                  'Agenda cada card pela chance de você lembrar dele.',
                ),
              ),
              RadioListTile<AlgoritmoSrs>(
                value: AlgoritmoSrs.sm2,
                title: Text('SM-2 clássico'),
                subtitle: Text(
                  'Fórmula anterior do app, com fator de facilidade.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _secaoFsrs() {
    final ret = _config.retencaoDesejada;
    final otimizadoEm = _config.parametrosOtimizadosEm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo('FSRS'),
        Text('Retenção desejada: ${(ret * 100).round()}%'),
        Slider(
          value: ret,
          min: SrsConfig.retencaoMinima,
          max: SrsConfig.retencaoMaxima,
          divisions: 27,
          label: '${(ret * 100).round()}%',
          onChanged: (v) => setState(
            () => _config = _config.copyWith(
              retencaoDesejada: double.parse(v.toStringAsFixed(2)),
            ),
          ),
          onChangeEnd: (_) => _salvar(_config),
        ),
        Text(
          'Mais retenção = mais revisões por dia. 85–92% é o equilíbrio '
          'recomendado.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue:
              const [
                30,
                90,
                180,
                365,
                730,
                36500,
              ].contains(_config.intervaloMaximo)
              ? _config.intervaloMaximo
              : 36500,
          decoration: const InputDecoration(
            labelText: 'Intervalo máximo',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 30, child: Text('30 dias')),
            DropdownMenuItem(value: 90, child: Text('3 meses')),
            DropdownMenuItem(value: 180, child: Text('6 meses')),
            DropdownMenuItem(value: 365, child: Text('1 ano')),
            DropdownMenuItem(value: 730, child: Text('2 anos')),
            DropdownMenuItem(value: 36500, child: Text('Sem limite')),
          ],
          onChanged: (v) {
            if (v != null) _salvar(_config.copyWith(intervaloMaximo: v));
          },
        ),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.history),
          title: const Text('Recalcular cards pelo histórico'),
          subtitle: const Text(
            'Reconstrói o estado FSRS de todos os cards a partir do log.',
          ),
          onTap: _recalcularPeloHistorico,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.auto_graph),
          title: const Text('Otimizar parâmetros com meu histórico'),
          subtitle: Text(
            _statusOtimizador ??
                (otimizadoEm == null
                    ? 'Usando parâmetros padrão. Requer 400+ revisões.'
                    : 'Otimizados em ${otimizadoEm.day.toString().padLeft(2, '0')}/'
                          '${otimizadoEm.month.toString().padLeft(2, '0')}/'
                          '${otimizadoEm.year}.'),
          ),
          onTap: _otimizar,
        ),
        if (_config.parametros != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.restart_alt),
            title: const Text('Restaurar parâmetros padrão'),
            onTap: () => _salvar(_config.copyWith(limparParametros: true)),
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Parâmetros atuais (w0–w20)'),
          children: [
            SelectableText(
              _config.parametrosEfetivos
                  .map((p) => p.toStringAsFixed(4))
                  .join(', '),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              'FSRS-6 · padrão: ${listEqualsDouble(_config.parametrosEfetivos, fsrsDefaultParameters) ? 'sim' : 'não'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ],
    );
  }

  Widget _secaoRetencaoReal() {
    final agora = DateTime.now();
    final periodos = [('7 dias', 7), ('30 dias', 30), ('90 dias', 90)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo('Retenção real'),
        Text(
          'Porcentagem de cards em revisão que você lembrou (nota diferente '
          'de "Novamente").',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final (rotulo, dias) in periodos)
          Builder(
            builder: (context) {
              final r = calcularRetencao(
                _log,
                desde: agora.subtract(Duration(days: dias)),
                ate: agora,
              );
              final pct = r.retencao;
              final tempo = r.tempoMedioMs;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('Últimos $rotulo'),
                subtitle: Text(
                  '${r.revisoes} revisões · ${r.revisoesMaduras} maduras'
                  '${tempo == null ? '' : ' · ${(tempo / 1000).toStringAsFixed(1)} s/card'}',
                ),
                trailing: Text(
                  pct == null ? '—' : '${(pct * 100).toStringAsFixed(1)}%',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _secaoBaralhos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo('Algoritmo por baralho'),
        for (final d in _decks)
          Row(
            children: [
              Expanded(
                child: Text(
                  (d['nome'] ?? d['name'] ?? 'Baralho').toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownButton<String?>(
                value:
                    (d['srsAlgoritmo'] == 'sm2' || d['srsAlgoritmo'] == 'fsrs')
                    ? d['srsAlgoritmo'] as String
                    : null,
                items: const [
                  DropdownMenuItem(value: null, child: Text('Padrão')),
                  DropdownMenuItem(value: 'fsrs', child: Text('FSRS')),
                  DropdownMenuItem(value: 'sm2', child: Text('SM-2')),
                ],
                onChanged: (v) => _definirAlgoritmoDeck(d['id'].toString(), v),
              ),
            ],
          ),
      ],
    );
  }
}

bool listEqualsDouble(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
