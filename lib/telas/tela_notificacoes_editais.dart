import 'package:flutter/material.dart';

import '../servicos/notificacoes_editais_service.dart';
import 'tela_editais_premium.dart';

/// Caixa de entregas de editais premium vinculadas a este dispositivo.
///
/// Nenhuma entrega abre sozinha: o app só sincroniza. O usuário toca na
/// entrega, o app marca como lida no servidor e então navega para o catálogo
/// filtrado pelo edital. Se o edital saiu do catálogo, a entrega continua no
/// histórico — o usuário não perde o registro do que o painel enviou.
class TelaNotificacoesEditais extends StatefulWidget {
  const TelaNotificacoesEditais({super.key, this.servico});

  /// Injetável para teste; em produção usa o serviço padrão.
  final NotificacoesEditaisService? servico;

  @override
  State<TelaNotificacoesEditais> createState() =>
      _TelaNotificacoesEditaisState();
}

class _TelaNotificacoesEditaisState extends State<TelaNotificacoesEditais> {
  late final NotificacoesEditaisService _servico =
      widget.servico ?? NotificacoesEditaisService();
  bool _carregando = true;
  CaixaNotificacoes? _caixa;
  int _falhaAoMarcar = 0;

  @override
  void initState() {
    super.initState();
    _sincronizar();
  }

  Future<void> _sincronizar() async {
    if (!mounted) return;
    setState(() => _carregando = true);
    final caixa = await _servico.carregar();
    if (!mounted) return;
    setState(() {
      _caixa = caixa;
      _carregando = false;
    });
  }

  Future<void> _abrir(NotificacaoEdital entrega) async {
    setState(() => _falhaAoMarcar++);
    try {
      // Marca antes de navegar: se o PATCH falhar, a entrega continua não lida
      // e o usuário é avisado em vez de perder o registro.
      await _servico.marcarComoLida(entrega);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível marcar a entrega como lida.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final atualizada = await _sincronizarComSilencio();
    if (!mounted || atualizada == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelaEditaisPremium(buscaInicial: entrega.editalId),
      ),
    );
    await _sincronizar();
  }

  Future<CaixaNotificacoes?> _sincronizarComSilencio() async {
    final caixa = await _servico.carregar();
    if (mounted && caixa != null) setState(() => _caixa = caixa);
    return caixa;
  }

  @override
  Widget build(BuildContext context) {
    final caixa = _caixa;
    final itens = caixa?.items ?? const <NotificacaoEdital>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Entregas de editais'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Atualizar',
            onPressed: _sincronizar,
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _sincronizar,
              child: Column(
                children: <Widget>[
                  if (caixa?.erroDeSincronizacao ?? false)
                    _faixa(
                      Icons.wifi_off,
                      'Mostrando o histórico salvo. Não foi possível atualizar.',
                      Colors.orange,
                    ),
                  if (_falhaAoMarcar > 0) const SizedBox.shrink(),
                  _cabecalho(caixa),
                  Expanded(
                    child: itens.isEmpty
                        ? const _Vazio()
                        : ListView.builder(
                            itemCount: itens.length,
                            itemBuilder: (context, index) =>
                                _cartao(itens[index]),
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _cabecalho(CaixaNotificacoes? caixa) {
    final naoLidas = caixa?.unreadCount ?? 0;
    final rotulo = naoLidas == 1 ? '1 não lida' : '$naoLidas não lidas';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          naoLidas == 0 ? 'Tudo lido' : rotulo,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: naoLidas == 0
                ? Colors.grey
                : Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _faixa(IconData icone, String texto, Color cor) {
    return Container(
      width: double.infinity,
      color: cor.withValues(alpha: 0.15),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: <Widget>[
          Icon(icone, size: 14, color: cor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(texto, style: TextStyle(fontSize: 11, color: cor)),
          ),
        ],
      ),
    );
  }

  Widget _cartao(NotificacaoEdital entrega) {
    final naoLida = !entrega.lida;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: Icon(
          naoLida ? Icons.mark_email_unread : Icons.mark_email_read,
          color: naoLida ? Theme.of(context).colorScheme.primary : Colors.grey,
        ),
        title: Text(
          entrega.titulo,
          style: TextStyle(
            fontWeight: naoLida ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: Text(
          [
            if (entrega.orgao.isNotEmpty) entrega.orgao,
            naoLida ? 'Não lida' : 'Lido',
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _abrir(entrega),
      ),
    );
  }
}

class _Vazio extends StatelessWidget {
  const _Vazio();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: const <Widget>[
        SizedBox(height: 48),
        Center(child: Text('Nenhuma entrega de editais.')),
      ],
    );
  }
}
