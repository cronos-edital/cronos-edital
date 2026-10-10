import 'package:flutter/material.dart';

import 'admin_view_model.dart';

class PremiumEditaisPage extends StatelessWidget {
  const PremiumEditaisPage({super.key, required this.viewModel});

  final AdminViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final editais = viewModel.state.editaisPremium;
    return RefreshIndicator(
      onRefresh: viewModel.loadPremiumEditais,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
        children: <Widget>[
          Text(
            'Editais Premium',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          const Text(
            'Selecione um edital para enviar aos assinantes elegíveis.',
          ),
          const SizedBox(height: 20),
          if (editais.isEmpty)
            const _EmptyPremiumEditais()
          else
            ...editais.map(
              (edital) =>
                  _PremiumEditalCard(edital: edital, viewModel: viewModel),
            ),
        ],
      ),
    );
  }
}

class _EmptyPremiumEditais extends StatelessWidget {
  const _EmptyPremiumEditais();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Center(child: Text('Nenhum edital premium disponível.')),
  );
}

class _PremiumEditalCard extends StatelessWidget {
  const _PremiumEditalCard({required this.edital, required this.viewModel});

  final Map<String, Object?> edital;
  final AdminViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final id = edital['id'] as String?;
    final title =
        edital['titulo'] as String? ??
        edital['orgao'] as String? ??
        'Edital Premium';
    final details = <String>[
      if (edital['cargo'] case final String cargo when cargo.isNotEmpty) cargo,
      if (edital['orgao'] case final String orgao when orgao.isNotEmpty) orgao,
      if (edital['banca'] case final String banca when banca.isNotEmpty) banca,
      if (edital['ano'] case final String ano when ano.isNotEmpty) ano,
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const CircleAvatar(
                  child: Icon(Icons.workspace_premium_outlined),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const Chip(label: Text('Premium')),
              ],
            ),
            if (details.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(details.join(' · ')),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: id == null
                    ? null
                    : () => _showDeliverySheet(
                        context,
                        editalId: id,
                        title: title,
                      ),
                icon: const Icon(Icons.send_outlined),
                label: const Text('Enviar para assinante'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDeliverySheet(
    BuildContext context, {
    required String editalId,
    required String title,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _DeliverySheet(
        editalId: editalId,
        title: title,
        viewModel: viewModel,
      ),
    );
  }
}

class _DeliverySheet extends StatefulWidget {
  const _DeliverySheet({
    required this.editalId,
    required this.title,
    required this.viewModel,
  });

  final String editalId;
  final String title;
  final AdminViewModel viewModel;

  @override
  State<_DeliverySheet> createState() => _DeliverySheetState();
}

class _DeliverySheetState extends State<_DeliverySheet> {
  int? _recipientId;
  bool _sending = false;

  @override
  Widget build(BuildContext context) {
    final eligible = widget.viewModel.state.users
        .where((user) => user.podeReceberEdital)
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          20,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Enviar edital',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(widget.title),
            const SizedBox(height: 20),
            if (eligible.isEmpty)
              const Text('Nenhum assinante elegível no momento.')
            else
              DropdownButtonFormField<int>(
                initialValue: _recipientId,
                decoration: const InputDecoration(
                  labelText: 'Assinante',
                  border: OutlineInputBorder(),
                ),
                items: eligible
                    .map(
                      (user) => DropdownMenuItem<int>(
                        value: user.id,
                        child: Text('${user.nome} · ${user.email}'),
                      ),
                    )
                    .toList(),
                onChanged: _sending
                    ? null
                    : (value) => setState(() => _recipientId = value),
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _recipientId == null || _sending
                  ? null
                  : () async {
                      setState(() => _sending = true);
                      await widget.viewModel.enviarNotificacaoEdital(
                        _recipientId!,
                        editalId: widget.editalId,
                      );
                      if (context.mounted) Navigator.pop(context);
                    },
              icon: const Icon(Icons.send_outlined),
              label: Text(_sending ? 'Enviando...' : 'Enviar edital'),
            ),
          ],
        ),
      ),
    );
  }
}
