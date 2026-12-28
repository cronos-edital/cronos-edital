import 'package:flutter/material.dart';

import '../sync/sync_service.dart';

/// Configurações → Sincronização (Google Drive).
class TelaSincronizacao extends StatefulWidget {
  const TelaSincronizacao({super.key, this.servico});

  final SyncService? servico;

  @override
  State<TelaSincronizacao> createState() => _TelaSincronizacaoState();
}

class _TelaSincronizacaoState extends State<TelaSincronizacao> {
  SyncService get _s => widget.servico ?? SyncService.instancia;

  @override
  void initState() {
    super.initState();
    _s.addListener(_atualizar);
    if (_s.estado == EstadoSync.desconectado && _s.configurado) {
      // Estado inicial ainda não lido (tela aberta antes do bootstrap).
      _s.iniciar();
    }
  }

  void _atualizar() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _s.removeListener(_atualizar);
    super.dispose();
  }

  String _quando(DateTime? d) {
    if (d == null) return 'Ainda não sincronizado';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'Agora há pouco';
    if (diff.inHours < 1) return 'Há ${diff.inMinutes} min';
    if (diff.inDays < 1) return 'Há ${diff.inHours} h';
    return 'Em ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final tema = Theme.of(context);
    final ocupado = s.estado == EstadoSync.sincronizando;
    final conectado =
        s.estado == EstadoSync.ocioso ||
        s.estado == EstadoSync.sincronizando ||
        (s.estado == EstadoSync.erro);

    return Scaffold(
      appBar: AppBar(title: const Text('Sincronização')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Mantenha o celular e o computador com os mesmos editais, estudos, '
            'flashcards e metas. Os dados ficam numa pasta oculta do seu '
            'Google Drive, que só este app enxerga.',
            style: tema.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          if (s.estado == EstadoSync.naoConfigurado)
            const _Aviso(
              icone: Icons.info_outline,
              texto:
                  'Esta versão do app foi compilada sem as credenciais do '
                  'Google, então a sincronização não está disponível.',
            )
          else ...[
            Card(
              child: ListTile(
                leading: Icon(
                  conectado
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined,
                ),
                title: Text(
                  conectado
                      ? 'Conta Google conectada'
                      : 'Conta Google não conectada',
                ),
                subtitle: conectado ? Text(_quando(s.ultimoSync)) : null,
                trailing: ocupado
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
            ),
            if (s.mensagem != null)
              _Aviso(
                icone: Icons.error_outline,
                texto: s.mensagem!,
                erro: true,
              ),
            const SizedBox(height: 8),
            if (!conectado)
              FilledButton.icon(
                onPressed: ocupado ? null : s.conectar,
                icon: const Icon(Icons.login),
                label: const Text('Conectar conta Google'),
              )
            else ...[
              FilledButton.icon(
                onPressed: ocupado ? null : s.sincronizar,
                icon: const Icon(Icons.sync),
                label: const Text('Sincronizar agora'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: ocupado
                    ? null
                    : () => _confirmarDesconectar(context),
                icon: const Icon(Icons.link_off),
                label: const Text('Desconectar'),
              ),
              if (s.ultimoResultado != null) ...[
                const SizedBox(height: 16),
                Text(
                  'Última sincronização: ${s.ultimoResultado!.enviados} enviados, '
                  '${s.ultimoResultado!.recebidos} recebidos.',
                  style: tema.textTheme.bodySmall,
                ),
                if (s.ultimoResultado!.enviadosPorColecao.isNotEmpty)
                  Text(
                    'Enviados: ${descreverColecoes(s.ultimoResultado!.enviadosPorColecao)}',
                    style: tema.textTheme.bodySmall,
                  ),
                if (s.ultimoResultado!.recebidosPorColecao.isNotEmpty)
                  Text(
                    'Recebidos: ${descreverColecoes(s.ultimoResultado!.recebidosPorColecao)}',
                    style: tema.textTheme.bodySmall,
                  ),
              ],
            ],
            const SizedBox(height: 24),
            Text(
              'A sincronização acontece ao abrir o app e poucos segundos depois '
              'de cada alteração. Para ver no outro aparelho, abra o app ou '
              'toque em "Sincronizar agora". Tema, notificações e o cronômetro '
              'em andamento não são sincronizados.',
              style: tema.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmarDesconectar(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Desconectar?'),
        content: const Text(
          'Seus dados continuam neste aparelho e no Drive, mas deixam de ser '
          'sincronizados até você conectar de novo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Desconectar'),
          ),
        ],
      ),
    );
    if (ok == true) await _s.desconectar();
  }
}

const _nomesColecoes = {
  'ct_concursos': 'editais',
  'ct_materias': 'matérias',
  'ct_topicos': 'tópicos',
  'ct_subtopicos': 'subtópicos',
  'ct_sessoes': 'sessões de estudo',
  'ct_questoes': 'questões',
  'ct_questoes@dominio': 'questões',
  'ct_excluidos_concursos': 'editais excluídos',
  'ct_simulados': 'simulados',
  'ct_recursos': 'materiais',
  'ct_flashcard_decks': 'baralhos',
  'ct_flashcards': 'flashcards',
  'ct_flashcard_log': 'revisões de flashcard',
  'ct_revisoes': 'revisões',
  'ct_eventos': 'eventos',
  'ct_caderno_erros': 'itens do caderno de erros',
  'ct_metas': 'metas',
};

/// Ex.: {ct_concursos: 2, ct_sessoes: 5} -> "2 editais, 5 sessões de estudo".
String descreverColecoes(Map<String, int> m) {
  final partes = m.entries
      .where((e) => e.value > 0)
      .map((e) => '${e.value} ${_nomesColecoes[e.key] ?? e.key}');
  return partes.join(', ');
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.icone, required this.texto, this.erro = false});

  final IconData icone;
  final String texto;
  final bool erro;

  @override
  Widget build(BuildContext context) {
    final cor = erro
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: cor, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texto, style: TextStyle(color: cor)),
          ),
        ],
      ),
    );
  }
}
