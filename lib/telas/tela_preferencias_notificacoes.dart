import 'package:flutter/material.dart';

import '../servicos/notificacoes/lembrete.dart';
import '../servicos/notificacoes/lembretes_service.dart';

/// Preferências de notificação (issues #65, #66 e #67).
class TelaPreferenciasNotificacoes extends StatefulWidget {
  const TelaPreferenciasNotificacoes({super.key, this._servico});

  final LembretesService? _servico;

  @override
  State<TelaPreferenciasNotificacoes> createState() =>
      _TelaPreferenciasNotificacoesState();
}

class _TelaPreferenciasNotificacoesState
    extends State<TelaPreferenciasNotificacoes> {
  LembretesService get _servico =>
      widget._servico ?? LembretesService.instancia;
  PreferenciasLembretes _prefs = const PreferenciasLembretes();
  bool _carregando = true;
  bool _permissao = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final prefs = await PreferenciasLembretes.carregar();
    final permissao = await _servico.scheduler.temPermissao();
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _permissao = permissao;
      _carregando = false;
    });
  }

  Future<void> _salvar(PreferenciasLembretes nova) async {
    setState(() => _prefs = nova);
    await nova.salvar();
    await _servico.reagendar();
  }

  Future<void> _alternarGeral(bool ligar) async {
    if (ligar && !_permissao) {
      final ok = await _servico.scheduler.pedirPermissao();
      if (!mounted) return;
      setState(() => _permissao = ok);
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sem permissão de notificação. Libere nas configurações do '
              'sistema/navegador para receber lembretes.',
            ),
          ),
        );
        return;
      }
    }
    await _salvar(_prefs.copyWith(ativo: ligar));
  }

  Future<void> _escolherHora(
    HoraDoDia atual,
    void Function(HoraDoDia) aplicar,
  ) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: atual.hora, minute: atual.minuto),
    );
    if (t != null) aplicar(HoraDoDia(t.hour, t.minute));
  }

  String _dias(List<int> dias) => dias.isEmpty
      ? 'nenhum'
      : dias.map((d) => d == 0 ? 'no dia' : 'D-$d').join(', ');

  @override
  Widget build(BuildContext context) {
    final suportado = _servico.scheduler.suportado;
    return Scaffold(
      appBar: AppBar(title: const Text('Notificações')),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.info_outline, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${_servico.scheduler.capacidade}\n\n'
                              'Tudo é calculado e agendado no próprio '
                              'aparelho: nenhum dado sai dele.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SwitchListTile(
                  title: const Text('Ativar lembretes'),
                  subtitle: Text(
                    !suportado
                        ? 'Indisponível nesta plataforma'
                        : (_permissao
                              ? 'Permissão concedida'
                              : 'A permissão será pedida ao ativar'),
                  ),
                  value: _prefs.ativo && suportado,
                  onChanged: suportado ? _alternarGeral : null,
                ),
                const Divider(),
                for (final t in TipoLembrete.values)
                  CheckboxListTile(
                    title: Text(t.rotulo),
                    subtitle: Text(t.descricao),
                    value: _prefs.tiposAtivos.contains(t),
                    onChanged: !_prefs.ativo
                        ? null
                        : (v) {
                            final tipos = {..._prefs.tiposAtivos};
                            if (v == true) {
                              tipos.add(t);
                            } else {
                              tipos.remove(t);
                            }
                            _salvar(_prefs.copyWith(tiposAtivos: tipos));
                          },
                  ),
                const Divider(),
                ListTile(
                  enabled: _prefs.ativo,
                  leading: const Icon(Icons.wb_sunny_outlined),
                  title: const Text('Horário do resumo diário'),
                  trailing: Text('${_prefs.horaResumo}'),
                  onTap: () => _escolherHora(
                    _prefs.horaResumo,
                    (h) => _salvar(_prefs.copyWith(horaResumo: h)),
                  ),
                ),
                ListTile(
                  enabled: _prefs.ativo,
                  leading: const Icon(Icons.local_fire_department_outlined),
                  title: const Text('Aviso de sequência em risco'),
                  trailing: Text('${_prefs.horaStreak}'),
                  onTap: () => _escolherHora(
                    _prefs.horaStreak,
                    (h) => _salvar(_prefs.copyWith(horaStreak: h)),
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.bedtime_outlined),
                  title: const Text('Horário de silêncio'),
                  subtitle: Text(
                    '${_prefs.silencioInicio} às ${_prefs.silencioFim} — '
                    'lembretes nesse período chegam no fim da janela',
                  ),
                  value: _prefs.silencioAtivo,
                  onChanged: !_prefs.ativo
                      ? null
                      : (v) => _salvar(_prefs.copyWith(silencioAtivo: v)),
                ),
                if (_prefs.silencioAtivo)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: !_prefs.ativo
                              ? null
                              : () => _escolherHora(
                                  _prefs.silencioInicio,
                                  (h) => _salvar(
                                    _prefs.copyWith(silencioInicio: h),
                                  ),
                                ),
                          child: Text('Início ${_prefs.silencioInicio}'),
                        ),
                        TextButton(
                          onPressed: !_prefs.ativo
                              ? null
                              : () => _escolherHora(
                                  _prefs.silencioFim,
                                  (h) =>
                                      _salvar(_prefs.copyWith(silencioFim: h)),
                                ),
                          child: Text('Fim ${_prefs.silencioFim}'),
                        ),
                      ],
                    ),
                  ),
                ListTile(
                  enabled: _prefs.ativo,
                  leading: const Icon(Icons.event_note_outlined),
                  title: const Text('Antecedência dos prazos'),
                  subtitle: Text(_dias(_prefs.antecedenciaPrazosDias)),
                  onTap: () => _editarDias(
                    _prefs.antecedenciaPrazosDias,
                    const [7, 3, 2, 1, 0],
                    (l) => _salvar(_prefs.copyWith(antecedenciaPrazosDias: l)),
                  ),
                ),
                ListTile(
                  enabled: _prefs.ativo,
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('Contagem da prova'),
                  subtitle: Text(_dias(_prefs.antecedenciaProvaDias)),
                  onTap: () => _editarDias(
                    _prefs.antecedenciaProvaDias,
                    const [60, 30, 15, 7, 3, 1],
                    (l) => _salvar(_prefs.copyWith(antecedenciaProvaDias: l)),
                  ),
                ),
                const Divider(),
                ValueListenableBuilder<List<Lembrete>>(
                  valueListenable: _servico.ultimos,
                  builder: (context, lista, _) => ExpansionTile(
                    title: Text('Próximos lembretes (${lista.length})'),
                    children: [
                      for (final l in lista.take(20))
                        ListTile(
                          dense: true,
                          title: Text(l.titulo),
                          subtitle: Text(l.corpo),
                          trailing: Text(
                            '${l.quando.day.toString().padLeft(2, '0')}/'
                            '${l.quando.month.toString().padLeft(2, '0')} '
                            '${l.quando.hour.toString().padLeft(2, '0')}:'
                            '${l.quando.minute.toString().padLeft(2, '0')}',
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
    );
  }

  Future<void> _editarDias(
    List<int> atuais,
    List<int> opcoes,
    void Function(List<int>) aplicar,
  ) async {
    final selecionados = {...atuais};
    final r = await showDialog<List<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Avisar com antecedência'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final d in opcoes)
                CheckboxListTile(
                  title: Text(d == 0 ? 'No dia' : '$d dia(s) antes'),
                  value: selecionados.contains(d),
                  onChanged: (v) => setLocal(() {
                    if (v == true) {
                      selecionados.add(d);
                    } else {
                      selecionados.remove(d);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                selecionados.toList()..sort((a, b) => b.compareTo(a)),
              ),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (r != null) aplicar(r);
  }
}
