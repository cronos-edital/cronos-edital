import '../app_theme.dart';
import 'package:flutter/material.dart';
import 'package:cronos_edital/servicos/agrupador_materias_service.dart';
import 'package:cronos_edital/servicos/vinculo_materias_service.dart';
import 'package:cronos_edital/log_utils.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

part 'tela_materias_agrupadas_desktop.dart';

class TelaMateriasAgrupadas extends StatefulWidget {
  const TelaMateriasAgrupadas({super.key});

  @override
  State<TelaMateriasAgrupadas> createState() => _TelaMateriasAgrupadasState();
}

class _TelaMateriasAgrupadasState extends State<TelaMateriasAgrupadas>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Seleção do computador.
  String? _concursoAberto;
  bool _verSugestoes = false;
  bool _carregando = true;
  List<GrupoMateriaSimilar> _gruposSimilares = [];
  Map<String, ConteudoConcurso> _materiasAgrupadas = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _carregarDados();
  }

  Future<void> _carregarDados() async {
    setState(() => _carregando = true);
    try {
      await VinculoMateriasService.mesclarCopiasDuplicadas();
      final similares =
          await AgrupadorMateriasService.obterGruposMateriaSimilar();
      final agrupadas = await AgrupadorMateriasService.obterMateriasAgrupadas();

      if (mounted) {
        setState(() {
          _gruposSimilares = similares;
          _materiasAgrupadas = agrupadas;
          _carregando = false;
        });
      }
    } catch (e) {
      // Usuário já vê a mensagem de erro na SnackBar abaixo; loga também
      // para investigar falhas recorrentes de agrupamento de matérias.
      logErroTratado('TelaMateriasAgrupadas._carregarDados', e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar matérias: $e')),
        );
        setState(() => _carregando = false);
      }
    }
  }

  void _mostrarSnackBar(String mensagem, Color cor) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem, style: const TextStyle(color: Colors.white)),
        backgroundColor: cor,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _atualizar(VoidCallback mudanca) => setState(mudanca);

  @override
  Widget build(BuildContext context) {
    if (usarLayoutDesktop()) return _construirDesktop(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gerenciador de Matérias'),
        elevation: 2,
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.list), text: 'Todas as Matérias'),
            Tab(icon: Icon(Icons.link), text: 'Sugestões de Vínculo'),
          ],
        ),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _construirAbaTodasMaterias(),
                _construirAbaSugestoesVinculo(),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: _carregarDados,
        tooltip: 'Recarregar',
        child: const Icon(Icons.refresh),
      ),
    );
  }

  Widget _construirAbaTodasMaterias() {
    if (_materiasAgrupadas.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.school_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'Nenhuma matéria encontrada',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text('Sincronize seus editais para ver as matérias'),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _materiasAgrupadas.length,
      itemBuilder: (context, index) {
        final concursoId = _materiasAgrupadas.keys.elementAt(index);
        final conteudo = _materiasAgrupadas[concursoId]!;

        return _construirCardConcurso(conteudo);
      },
    );
  }

  Widget _construirCardConcurso(ConteudoConcurso conteudo) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      elevation: 2,
      child: ExpansionTile(
        title: Text(
          conteudo.concursoNome,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Text(
          '${conteudo.banca} • ${conteudo.materias.length} matéria(s)',
          style: TextStyle(color: Colors.grey[600], fontSize: 12),
        ),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: context.cores.marca.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '${conteudo.materias.length}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: context.cores.marca,
              ),
            ),
          ),
        ),
        children: conteudo.materias.map((materia) {
          return _construirItemMateria(materia, conteudo);
        }).toList(),
      ),
    );
  }

  Widget _construirItemMateria(
    MateriaDados materia,
    ConteudoConcurso conteudo,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.grey.shade50,
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        materia.nome,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        children: [
                          _construirBadge(materia.banca, context.cores.marca),
                          _construirBadge(
                            '${materia.topicos.length} tópicos',
                            context.cores.sucesso,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (materia.topicos.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),
              const Text(
                'Tópicos:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: materia.topicos.take(5).map((topico) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? context.cores.realce.withValues(alpha: 0.15)
                          : context.cores.realce.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      topico,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? context.cores.realce.withValues(alpha: 0.25)
                            : Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
              ),
              if (materia.topicos.length > 5)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '+${materia.topicos.length - 5} mais',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _construirAcoesGerais() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: _limparCopiasDuplicadas,
          icon: const Icon(Icons.cleaning_services_outlined, size: 18),
          label: const Text('Limpar cópias duplicadas'),
        ),
      ),
    );
  }

  Future<void> _limparCopiasDuplicadas() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Limpar cópias duplicadas?'),
        content: const Text(
          'O vínculo antigo criava uma cópia da matéria dentro de editais que '
          'já tinham a mesma matéria. Esta ação remove só as cópias que '
          'nunca foram usadas (sem sessões de estudo ou registros ligados) e '
          'mantém o progresso dos tópicos já estudados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Limpar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    final corSucesso = context.cores.sucesso;
    final corErro = context.cores.erro;
    try {
      final removidas = await VinculoMateriasService.removerCopiasRedundantes();
      _mostrarSnackBar(
        removidas == 0
            ? 'Nenhuma cópia duplicada para remover.'
            : '$removidas cópia(s) duplicada(s) removida(s).',
        corSucesso,
      );
      await _carregarDados();
    } catch (e) {
      logErroTratado('TelaMateriasAgrupadas._limparCopiasDuplicadas', e);
      _mostrarSnackBar('❌ Erro ao limpar cópias: $e', corErro);
    }
  }

  Future<void> _unirGrupo(GrupoMateriaSimilar grupo) async {
    final corSucesso = context.cores.sucesso;
    final corErro = context.cores.erro;
    try {
      final vinculoId = await VinculoMateriasService.unirMaterias([
        for (final m in grupo.materias) m.id,
      ]);
      if (vinculoId == null) {
        _mostrarSnackBar(
          '❌ Não foi possível unir: há duas matérias do mesmo edital no grupo.',
          corErro,
        );
        return;
      }
      _mostrarSnackBar(
        '✅ "${grupo.nomePrincipal}" unida em ${grupo.materias.length} editais: '
        'tempo e progresso agora são compartilhados.',
        corSucesso,
      );
      await _carregarDados();
    } catch (e) {
      logErroTratado('TelaMateriasAgrupadas._unirGrupo', e);
      _mostrarSnackBar('❌ Erro ao vincular: $e', corErro);
    }
  }

  Future<void> _rejeitarGrupo(GrupoMateriaSimilar grupo) async {
    final corMarca = context.cores.marca;
    final corErro = context.cores.erro;
    try {
      await VinculoMateriasService.rejeitarGrupo([
        for (final m in grupo.materias) m.id,
      ]);
      _mostrarSnackBar(
        'Entendido: não vou sugerir essas matérias de novo.',
        corMarca,
      );
      await _carregarDados();
    } catch (e) {
      logErroTratado('TelaMateriasAgrupadas._rejeitarGrupo', e);
      _mostrarSnackBar('❌ Erro: $e', corErro);
    }
  }

  Widget _construirAbaSugestoesVinculo() {
    if (_gruposSimilares.isEmpty) {
      return Column(
        children: [
          _construirAcoesGerais(),
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 64,
                    color: context.cores.sucesso.withValues(alpha: 0.4),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Nenhuma matéria similar encontrada',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text('Suas matérias já estão bem organizadas!'),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _gruposSimilares.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _construirAcoesGerais();
        return _construirCardSugestao(_gruposSimilares[index - 1]);
      },
    );
  }

  Widget _construirCardSugestao(GrupoMateriaSimilar grupo) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final alta = grupo.altaConfianca;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      elevation: 2,
      color: isDark
          ? const Color(0xFF2A2210)
          : context.cores.realce.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? context.cores.realce
                        : context.cores.realce.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '💡 ${grupo.percentualSimilaridade}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    grupo.nomePrincipal,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${alta ? 'Alta confiança' : 'Confira antes de unir'}'
              '${grupo.motivo.isEmpty ? '' : ' · ${grupo.motivo}'}',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[700],
              ),
            ),
            const SizedBox(height: 12),
            ...grupo.materias.map(_construirItemSugestao),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _unirGrupo(grupo),
                    icon: const Icon(Icons.link, size: 18),
                    label: const Text(
                      'Unir (compartilhar tempo e progresso)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.cores.sucesso,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _rejeitarGrupo(grupo),
                  child: const Text('Não é a mesma'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirItemSugestao(MateriaDados materia) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
          color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        materia.nome,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Edital: ${materia.concursoNome}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[700],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _construirBadge(materia.banca, context.cores.marca),
              ],
            ),
            if (materia.topicos.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${materia.topicos.length} tópicos · '
                '${materia.topicos.take(3).join(', ')}'
                '${materia.topicos.length > 3 ? '…' : ''}',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.black87,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _construirBadge(String texto, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: cor.withValues(alpha: 0.5), width: 1),
      ),
      child: Text(
        texto,
        style: TextStyle(fontSize: 11, color: cor, fontWeight: FontWeight.bold),
      ),
    );
  }
}
