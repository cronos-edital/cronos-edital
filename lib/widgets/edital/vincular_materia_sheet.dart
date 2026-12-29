import 'package:flutter/material.dart';

class VincularMateriaSheet extends StatefulWidget {
  final List<Map<String, dynamic>> candidatas;
  final Set<String> jaVinculadas;

  const VincularMateriaSheet({
    super.key,
    required this.candidatas,
    required this.jaVinculadas,
  });

  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    required List<Map<String, dynamic>> candidatas,
    required Set<String> jaVinculadas,
  }) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => VincularMateriaSheet(
        candidatas: candidatas,
        jaVinculadas: jaVinculadas,
      ),
    );
  }

  @override
  State<VincularMateriaSheet> createState() => _VincularMateriaSheetState();
}

class _VincularMateriaSheetState extends State<VincularMateriaSheet> {
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final termo = _busca.trim().toLowerCase();
    final filtradas = termo.isEmpty
        ? widget.candidatas
        : widget.candidatas.where((candidata) {
            final materia = candidata['materia'] as Map;
            final nomeMateria = (materia['nome'] ?? '')
                .toString()
                .toLowerCase();
            final nomeConcurso = (candidata['concursoNome'] ?? '')
                .toString()
                .toLowerCase();
            return nomeMateria.contains(termo) || nomeConcurso.contains(termo);
          }).toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Vincular matéria existente',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Se este edital já tem essa matéria, as duas são unidas. Se não tem, ela é adicionada e vinculada. Em ambos os casos o tempo e o progresso são compartilhados.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Buscar por matéria ou edital...',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (valor) => setState(() => _busca = valor),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filtradas.isEmpty
                    ? const Center(
                        child: Text(
                          'Nenhuma matéria encontrada.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: filtradas.length,
                        itemBuilder: (context, index) {
                          final candidata = filtradas[index];
                          final materia = candidata['materia'] as Map;
                          final materiaId = materia['id'].toString();
                          final jaVinculada = widget.jaVinculadas.contains(
                            materiaId,
                          );

                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.link, size: 18),
                            title: Text(
                              (materia['nome'] ?? 'Matéria').toString(),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              (candidata['concursoNome'] ?? '').toString(),
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: jaVinculada
                                ? const Text(
                                    'Já vinculada',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.grey,
                                    ),
                                  )
                                : null,
                            enabled: !jaVinculada,
                            onTap: jaVinculada
                                ? null
                                : () => Navigator.pop(context, candidata),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
