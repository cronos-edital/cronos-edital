import 'package:flutter/material.dart';

import '../domain/repositories/domain_repository.dart';
import '../servicos/premium_gate.dart';
import '../servicos/premium_servidor.dart';
import '../servicos/ranking_service.dart';
import '../widgets/paywall_sheet.dart';

typedef CarregarMetricas = Future<MetricasSemanais> Function(String concursoId);

Future<MetricasSemanais> _metricasDoAparelho(String concursoId) async {
  final repositorio = await DomainRepository.create();
  return calcularMetricasSemanais(
    concursoId: concursoId,
    sessoes: await repositorio.listarSessoes(),
    simulados: await repositorio.listarSimulados(),
    agora: DateTime.now(),
  );
}

/// Ranking semanal por concurso (#38). Participação opcional e desligada por
/// padrão; formato em docs/licenciamento/ranking-privacidade.md.
class TelaRanking extends StatefulWidget {
  const TelaRanking({
    super.key,
    required this.concursoId,
    this.servidor,
    this.metricas,
  });

  final String concursoId;
  final PremiumServidor? servidor;
  final CarregarMetricas? metricas;

  @override
  State<TelaRanking> createState() => _TelaRankingState();
}

class _TelaRankingState extends State<TelaRanking> {
  late final PremiumServidor _servidor = widget.servidor ?? PremiumServidor();
  final _apelido = TextEditingController();
  ParticipacaoRanking? _participacao;
  Map<String, dynamic>? _placar;
  bool _maiorDeIdade = false;
  bool _aceitou = false;
  bool _ocupado = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void dispose() {
    _apelido.dispose();
    super.dispose();
  }

  Future<void> _iniciar() async {
    _participacao = await ParticipacaoRanking.carregar();
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (_participacao != null && PremiumGate.instance.currentValue) {
      await _atualizar();
    }
  }

  Future<void> _executar(Future<void> Function() acao) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await acao();
    } on ErroPremiumServidor catch (erro) {
      _erro = erro.mensagem;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Envia os números da semana e recebe o placar.
  Future<void> _atualizar() => _executar(() async {
    final participacao = _participacao!;
    final metricas = await (widget.metricas ?? _metricasDoAparelho)(
      widget.concursoId,
    );
    _placar = await _servidor.enviar('/api/premium/ranking', {
      'participante': participacao.id,
      'concurso': widget.concursoId,
      'apelido': participacao.apelido,
      'minutos': metricas.minutos,
      'acertos': metricas.acertos,
      'questoes': metricas.questoes,
    });
  });

  Future<void> _entrar() async {
    final apelido = _apelido.text.trim();
    if (!RegExp(r'^[\p{L}\p{N} ._-]{3,24}$', unicode: true).hasMatch(apelido)) {
      setState(() => _erro = 'Apelido deve ter de 3 a 24 letras ou números.');
      return;
    }
    _participacao = await ParticipacaoRanking.entrar(apelido);
    await _atualizar();
  }

  /// Só esquece o identificador depois que o servidor confirma a exclusão.
  Future<void> _sair() => _executar(() async {
    await _servidor.enviar('/api/premium/ranking/sair', {
      'participante': _participacao!.id,
    }, comLicenca: false);
    await ParticipacaoRanking.esquecer();
    _participacao = null;
    _placar = null;
    _aceitou = false;
    _maiorDeIdade = false;
  });

  List<Widget> _consentimento() => [
    const Text(
      'A participação é opcional. Ao entrar, saem do aparelho: o apelido '
      'escolhido, o identificador deste concurso e, por semana, os minutos '
      'estudados, os acertos e o total de questões dos simulados.\n\n'
      'Não saem: nome, e-mail, matérias, anotações, questões, horários das '
      'sessões nem o código do aparelho. Os dados são apagados após 12 semanas '
      'ou quando você tocar em "Sair e apagar". O placar só aparece com 10 '
      'participantes ou mais.',
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _apelido,
      maxLength: 24,
      decoration: const InputDecoration(
        labelText: 'Apelido (não use seu nome)',
        border: OutlineInputBorder(),
      ),
    ),
    CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: _maiorDeIdade,
      onChanged: (valor) => setState(() => _maiorDeIdade = valor ?? false),
      title: const Text('Tenho 18 anos ou mais'),
    ),
    CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: _aceitou,
      onChanged: (valor) => setState(() => _aceitou = valor ?? false),
      title: const Text('Concordo em enviar os dados acima'),
    ),
    FilledButton(
      onPressed: _maiorDeIdade && _aceitou && !_ocupado ? _entrar : null,
      child: const Text('Participar do ranking'),
    ),
  ];

  List<Widget> _placarAtual() {
    final posicoes = _placar?['posicoes'];
    return [
      Text('Participando como ${_participacao!.apelido}'),
      const SizedBox(height: 8),
      if (posicoes is List && posicoes.isNotEmpty)
        for (final linha in posicoes.whereType<Map>())
          ListTile(
            selected: linha['voce'] == true,
            leading: Text('${linha['posicao']}º'),
            title: Text('${linha['apelido']}'),
            subtitle: Text(
              '${linha['minutos']} min · '
              '${linha['acertos']}/${linha['questoes']} acertos',
            ),
          )
      else if (_placar != null)
        Text(
          'O placar aparece com ${_placar!['minimo']} participantes. '
          'Agora são ${_placar!['participantes']}.',
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _ocupado ? null : _atualizar,
        child: const Text('Atualizar'),
      ),
      TextButton(
        onPressed: _ocupado ? null : _sair,
        child: const Text('Sair e apagar meus dados'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final premium = PremiumGate.instance.currentValue;
    return Scaffold(
      appBar: AppBar(title: const Text('Ranking da semana')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_ocupado) const LinearProgressIndicator(),
          if (_erro != null)
            Text(
              _erro!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          // Sair continua disponível sem Premium.
          if (_participacao != null)
            ..._placarAtual()
          else if (premium)
            ..._consentimento()
          else
            FilledButton(
              onPressed: () => PaywallSheet.show(context),
              child: const Text('Assinar Premium'),
            ),
        ],
      ),
    );
  }
}
