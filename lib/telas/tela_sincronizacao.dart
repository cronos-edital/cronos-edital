import 'package:flutter/material.dart';

import '../sync/arquivos/biblioteca_arquivos.dart';
import '../sync/sync_service.dart';

/// Configurações → Sincronização (Google Drive ou servidor WebDAV).
class TelaSincronizacao extends StatefulWidget {
  const TelaSincronizacao({super.key, this.servico});

  final SyncService? servico;

  @override
  State<TelaSincronizacao> createState() => _TelaSincronizacaoState();
}

class _TelaSincronizacaoState extends State<TelaSincronizacao> {
  SyncService get _s => widget.servico ?? SyncService.instancia;

  final _url = TextEditingController();
  final _usuario = TextEditingController();
  final _senha = TextEditingController();
  bool _mostrarSenha = false;
  bool _formWebDav = false;

  @override
  void initState() {
    super.initState();
    _s.addListener(_atualizar);
    if (_s.estado == EstadoSync.desconectado) {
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
    _url.dispose();
    _usuario.dispose();
    _senha.dispose();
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
            'flashcards e metas. Escolha onde guardar: os dados ficam só na '
            'sua conta ou no seu servidor, nunca em um servidor do app.',
            style: tema.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          if (conectado) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_done_outlined),
                title: Text(
                  s.provedor == ProvedorSync.webdav
                      ? 'Servidor WebDAV conectado'
                      : 'Conta Google conectada',
                ),
                subtitle: Text(
                  [
                    if (s.provedor == ProvedorSync.webdav &&
                        s.enderecoWebDav != null)
                      s.enderecoWebDav!,
                    _quando(s.ultimoSync),
                  ].join('\n'),
                ),
                isThreeLine:
                    s.provedor == ProvedorSync.webdav &&
                    s.enderecoWebDav != null,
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
            FilledButton.icon(
              onPressed: ocupado ? null : s.sincronizar,
              icon: const Icon(Icons.sync),
              label: const Text('Sincronizar agora'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: ocupado ? null : () => _confirmarDesconectar(context),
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
            ..._blocoArquivos(context, s),
          ] else ...[
            if (s.mensagem != null)
              _Aviso(
                icone: Icons.error_outline,
                texto: s.mensagem!,
                erro: true,
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Google Drive', style: tema.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      'Pasta oculta do seu Drive, que só este app enxerga.',
                      style: tema.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    if (!s.googleDisponivel)
                      const _Aviso(
                        icone: Icons.info_outline,
                        texto:
                            'Esta versão do app foi compilada sem as '
                            'credenciais do Google, então o Google Drive não '
                            'está disponível.',
                      )
                    else
                      FilledButton.icon(
                        onPressed: ocupado ? null : s.conectar,
                        icon: const Icon(Icons.login),
                        label: const Text('Conectar conta Google'),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Servidor WebDAV (Nextcloud e similares)',
                      style: tema.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Seu próprio servidor ou qualquer serviço com WebDAV. '
                      'Os arquivos ficam na pasta CronosEdital.',
                      style: tema.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    if (!_formWebDav)
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _formWebDav = true),
                        icon: const Icon(Icons.dns_outlined),
                        label: const Text('Configurar servidor WebDAV'),
                      )
                    else ...[
                      TextField(
                        controller: _url,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Endereço do WebDAV',
                          hintText:
                              'https://servidor/remote.php/dav/files/usuario/',
                        ),
                      ),
                      TextField(
                        controller: _usuario,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'Usuário'),
                      ),
                      TextField(
                        controller: _senha,
                        obscureText: !_mostrarSenha,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: 'Senha de aplicativo',
                          helperText:
                              'No Nextcloud: Configurações → Segurança → '
                              'Criar nova senha de aplicativo.',
                          suffixIcon: IconButton(
                            icon: Icon(
                              _mostrarSenha
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            tooltip: _mostrarSenha
                                ? 'Ocultar senha'
                                : 'Mostrar senha',
                            onPressed: () =>
                                setState(() => _mostrarSenha = !_mostrarSenha),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: ocupado
                            ? null
                            : () => s.conectarWebDav(
                                url: _url.text,
                                usuario: _usuario.text,
                                senha: _senha.text,
                              ),
                        icon: const Icon(Icons.link),
                        label: const Text('Conectar ao servidor'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'A sincronização acontece ao abrir o app e poucos segundos depois '
            'de cada alteração. Para ver no outro aparelho, abra o app ou '
            'toque em "Sincronizar agora". Tema, notificações e o cronômetro '
            'em andamento não são sincronizados. Use o mesmo serviço em todos '
            'os aparelhos.',
            style: tema.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  /// Resumo dos PDFs/EPUBs/notas da biblioteca e botão para baixar os que
  /// só existem na nuvem.
  List<Widget> _blocoArquivos(BuildContext context, SyncService s) {
    final tema = Theme.of(context);
    final a = s.ultimoArquivos;
    final linhas = <String>[];
    if (a != null && a.enviados > 0) {
      linhas.add(
        'Biblioteca: ${a.enviados} arquivo(s) enviado(s), '
        '${formatarBytes(a.bytesOriginais)} → ${formatarBytes(a.bytesEnviados)}'
        '${a.economia >= 0.01 ? ' (${(a.economia * 100).round()}% menor)' : ''}.',
      );
    }
    if (a != null && a.grandes > 0) {
      linhas.add(
        '${a.grandes} arquivo(s) acima de '
        '${BibliotecaArquivos.limiteBytes ~/ (1024 * 1024)} MB não são '
        'sincronizados.',
      );
    }
    final faltam = a?.aguardandoDownload ?? 0;
    final baixando = s.baixando;
    return [
      if (linhas.isNotEmpty) ...[
        const SizedBox(height: 4),
        for (final l in linhas) Text(l, style: tema.textTheme.bodySmall),
      ],
      if (s.avisoArquivos != null)
        _Aviso(icone: Icons.info_outline, texto: s.avisoArquivos!, erro: true),
      if (faltam > 0 || baixando != null) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: baixando != null ? null : s.baixarTodosArquivos,
          icon: baixando != null
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_outlined),
          label: Text(
            baixando != null
                ? 'Baixando ${baixando.feitos}/${baixando.total}...'
                : 'Baixar $faltam arquivo(s) da biblioteca',
          ),
        ),
        Text(
          'Eles também são baixados sozinhos quando você os abre.',
          style: tema.textTheme.bodySmall,
        ),
      ],
    ];
  }

  Future<void> _confirmarDesconectar(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Desconectar?'),
        content: const Text(
          'Seus dados continuam neste aparelho e no serviço escolhido, mas '
          'deixam de ser sincronizados até você conectar de novo.',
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
  'ct_pastas_biblioteca': 'pastas da biblioteca',
  'ct_flashcard_decks': 'baralhos',
  'ct_flashcards': 'flashcards',
  'ct_flashcard_log': 'revisões de flashcard',
  'ct_revisoes': 'revisões',
  'ct_eventos': 'eventos',
  'ct_caderno_erros': 'itens do caderno de erros',
  'ct_metas': 'metas',
};

/// Ex.: 1536 -> "1,5 KB".
String formatarBytes(int b) {
  if (b < 1024) return '$b B';
  final (valor, unidade) = b < 1024 * 1024
      ? (b / 1024, 'KB')
      : (b / (1024 * 1024), 'MB');
  return '${valor.toStringAsFixed(1).replaceAll('.', ',')} $unidade';
}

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
