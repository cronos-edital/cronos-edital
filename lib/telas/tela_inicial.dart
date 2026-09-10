import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../servicos/sincronizacao_service.dart';
import '../servicos/streak_service.dart';
import '../servicos/recordes_pessoais_service.dart';
import '../servicos/ranking_materias_service.dart';
import '../servicos/licenca_service.dart';
import 'tela_edital.dart' as edital_tela;
import 'tela_cadastro_edital.dart' as cadastro_tela;
import 'tela_materias_agrupadas.dart';
import 'tela_biblioteca.dart';
import '../cronometro_screen.dart';
import '../theme_controller.dart';
import 'tela_editais_premium.dart';
import '../controllers/tela_inicial_controller.dart';
import '../widgets/tela_inicial/concurso_card.dart';
import '../widgets/tela_inicial/destaques_card.dart';
import '../widgets/tela_inicial/estatisticas_gerais_card.dart';
import '../widgets/tela_inicial/ranking_materias_card.dart';
import '../widgets/tela_inicial/selo_licenca.dart';
import '../widgets/tela_inicial/streak_card.dart';
import '../widgets/tela_inicial/sugestao_card.dart';
import '../widgets/tela_inicial/todos_simulados_sheet.dart';

class TelaInicialMobile extends StatefulWidget {
  const TelaInicialMobile({super.key});

  @override
  State<TelaInicialMobile> createState() => _TelaInicialMobileState();
}

class _TelaInicialMobileState extends State<TelaInicialMobile> {
  bool _carregando = true;
  List<dynamic> _concursos = [];
  int _totalConcursos = 0;
  int _totalSegundosGerais = 0;
  int _totalQuestoesGerais = 0;
  int _totalAcertosGerais = 0;
  StreakInfo? _streak;
  List<RecordePessoal> _destaques = [];
  SugestaoPreditiva? _sugestao;
  List<RankingMateria> _rankingMaterias = [];
  InfoLicenca? _infoLicenca;

  @override
  void initState() {
    super.initState();
    _carregarDadosLocais();
  }

  Future<void> _carregarDadosLocais() async {
    setState(() => _carregando = true);
    final dados = await TelaInicialController.carregarDadosCompletos();

    if (!mounted) return;
    setState(() {
      _concursos = dados.concursos;
      _totalConcursos = dados.concursos.length;
      _totalSegundosGerais = dados.totalSegundosGerais;
      _totalQuestoesGerais = dados.totalQuestoesGerais;
      _totalAcertosGerais = dados.totalAcertosGerais;
      _streak = dados.streak;
      _destaques = dados.destaques;
      _sugestao = dados.sugestao;
      _rankingMaterias = dados.rankingMaterias;
      _infoLicenca = dados.infoLicenca;
      _carregando = false;
    });

    if (dados.streak != null) {
      if (dados.streak!.congelamentoUsadoAgora) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '❄️ Você ficou um dia sem estudar, mas congelamos sua sequência automaticamente!',
              ),
              backgroundColor: Colors.blueAccent,
            ),
          );
        });
      }
      if (dados.streak!.marcoBatidoAgora != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '🏅 Marco de ${dados.streak!.marcoBatidoAgora} dias seguidos alcançado!',
              ),
              backgroundColor: Colors.amber.shade800,
            ),
          );
        });
      }
    }
  }

  Future<void> _abrirTodosSimulados() async {
    final dados = await TelaInicialController.carregarSimuladosAgrupados(
      _concursos,
    );
    if (!mounted) return;
    await TodosSimuladosSheet.show(context, dados: dados);
  }

  Future<void> _alternarContarEstatisticas(
    Map<String, dynamic> concurso,
    bool valor,
  ) async {
    setState(() => concurso['contarEstatisticas'] = valor);
    await TelaInicialController.alterarContarEstatisticas(
      concurso['id'].toString(),
      valor,
    );
    await _carregarDadosLocais();
  }

  Future<void> _abrirEdital(
    BuildContext context,
    Map<String, dynamic> concurso,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => edital_tela.TelaEdital(concurso: concurso),
      ),
    );
    await _carregarDadosLocais();
  }

  Future<void> _abrirCronometro(
    BuildContext context, {
    String? materiaIdInicial,
  }) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            CronometroScreen(materiaIdInicial: materiaIdInicial),
      ),
    );
    if (resultado == true) await _carregarDadosLocais();
  }

  Future<void> _editarConcurso(
    BuildContext context,
    Map<String, dynamic> concurso,
  ) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            cadastro_tela.TelaCadastroEdital(concursoExistente: concurso),
      ),
    );
    if (resultado == true) await _carregarDadosLocais();
  }

  Future<void> _confirmarEExcluirConcurso(
    BuildContext context,
    Map<String, dynamic> concurso,
  ) async {
    final nome = concurso['nome'] ?? concurso['titulo'] ?? 'este concurso';
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir edital?'),
        content: Text(
          'Isso vai apagar "$nome" e todas as matérias, tópicos, sessões de estudo e questões '
          'ligadas a ele — do celular e, na próxima sincronização, também do PC. Essa ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    final storage = await AppStorage.getInstance();
    await storage.apagarConcursoCompleto(concurso['id'].toString());
    await _carregarDadosLocais();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"$nome" excluído. Sincronize para remover também do PC.',
          ),
        ),
      );
    }
  }

  Future<void> _abrirSeletorDeTema(BuildContext context) async {
    final modoAtual = ThemeController.instance.modeNotifier.value;
    final escolhido = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tema do app'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<ThemeMode>(
              title: const Text('Automático (segue o sistema)'),
              value: ThemeMode.system,
              groupValue: modoAtual,
              onChanged: (v) => Navigator.pop(context, v),
            ),
            RadioListTile<ThemeMode>(
              title: const Text('Claro'),
              value: ThemeMode.light,
              groupValue: modoAtual,
              onChanged: (v) => Navigator.pop(context, v),
            ),
            RadioListTile<ThemeMode>(
              title: const Text('Escuro'),
              value: ThemeMode.dark,
              groupValue: modoAtual,
              onChanged: (v) => Navigator.pop(context, v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
    if (escolhido != null) await ThemeController.instance.definir(escolhido);
  }

  Future<void> _abrirCadastroEdital(BuildContext context) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => cadastro_tela.TelaCadastroEdital(),
      ),
    );
    if (resultado == true) await _carregarDadosLocais();
  }

  Future<void> _iniciarSincronizacao(BuildContext context) async {
    final syncService = SincronizacaoService();
    final ipSalvo = await syncService.obterUltimoIp();
    final ipController = TextEditingController(text: ipSalvo);

    final ipDigitado = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sincronizar com o PC'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Certifique-se de que o app desktop está aberto.'),
            const SizedBox(height: 16),
            TextField(
              controller: ipController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'IP Local',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, ipController.text.trim()),
            child: const Text('Sincronizar'),
          ),
        ],
      ),
    );

    ipController.dispose();
    if (ipDigitado == null || ipDigitado.isEmpty) return;

    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    final resultado = await syncService.sincronizarComPC(ipDigitado);
    if (!context.mounted) return;
    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(resultado['mensagem']),
        backgroundColor: resultado['ok'] ? Colors.green : Colors.red,
      ),
    );

    if (resultado['ok']) await _carregarDadosLocais();
  }

  Future<void> _abrirMiniCalendarioStreak() async {
    final dados = await StreakService.obterHeatmapGlobal(semanas: 12);
    if (!mounted) return;

    final maxSegundos = dados.values.isEmpty
        ? 0
        : dados.values.reduce((a, b) => a > b ? a : b);
    final hoje = DateTime.now();
    final fimSemana = hoje.add(Duration(days: 7 - hoje.weekday));
    final inicio = fimSemana.subtract(const Duration(days: 12 * 7 - 1));
    final inicioSegunda = inicio.subtract(Duration(days: inicio.weekday - 1));

    String key(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final semanas = <List<DateTime>>[];
    for (var w = 0; w < 12; w++) {
      semanas.add(
        List.generate(7, (d) => inicioSegunda.add(Duration(days: w * 7 + d))),
      );
    }
    const rotulosDias = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Seu calendário de estudo',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Últimas 12 semanas — toda matéria, todo edital.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: List.generate(
                        7,
                        (i) => SizedBox(
                          height: 16,
                          width: 16,
                          child: Center(
                            child: Text(
                              rotulosDias[i],
                              style: const TextStyle(
                                fontSize: 8,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    ...semanas.map((semana) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: Column(
                          children: semana.map((dia) {
                            final dentroDoIntervalo = !dia.isAfter(hoje);
                            final segundos = dados[key(dia)] ?? 0;
                            final ratio = maxSegundos > 0
                                ? segundos / maxSegundos
                                : 0.0;
                            Color cor;
                            if (!dentroDoIntervalo) {
                              cor = Colors.transparent;
                            } else if (segundos <= 0) {
                              cor = Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white.withValues(alpha: 0.045)
                                  : Colors.black.withValues(alpha: 0.045);
                            } else if (ratio >= 0.72) {
                              cor = Colors.deepOrange.shade700;
                            } else if (ratio >= 0.4) {
                              cor = Colors.deepOrange.shade400;
                            } else {
                              cor = Colors.deepOrange.shade100;
                            }
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: cor,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_streak != null)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _statMiniCalendario(
                      '${_streak!.diasSeguidos}',
                      'Sequência atual',
                    ),
                    _statMiniCalendario('${_streak!.recorde}', 'Recorde'),
                    _statMiniCalendario(
                      '${_streak!.congelamentosDisponiveis}',
                      'Congelamentos',
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statMiniCalendario(String valor, String rotulo) {
    return Column(
      children: [
        Text(
          valor,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        Text(rotulo, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }

  Future<void> _abrirConfiguracaoPeriodoSugestao() async {
    final atual = await RecordesPessoaisService.obterPeriodoConfigurado();
    var unidade = atual.unidade;
    var quantidade = atual.quantidade;

    final salvou = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        top: false,
        child: StatefulBuilder(
          builder: (context, setStateSheet) => Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Período do padrão',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Em que ciclo o app deve procurar repetições de matéria? (Ex.: a cada 7 dias = mesma matéria no mesmo dia da semana.)',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'dias', label: Text('Dias')),
                    ButtonSegment(value: 'semanas', label: Text('Semanas')),
                  ],
                  selected: {unidade},
                  onSelectionChanged: (novo) =>
                      setStateSheet(() => unidade = novo.first),
                  showSelectedIcon: false,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text('A cada', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 12),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: quantidade > 1
                          ? () => setStateSheet(() => quantidade--)
                          : null,
                    ),
                    SizedBox(
                      width: 32,
                      child: Text(
                        quantidade.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: quantidade < 30
                          ? () => setStateSheet(() => quantidade++)
                          : null,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      unidade == 'dias'
                          ? (quantidade == 1 ? 'dia' : 'dias')
                          : (quantidade == 1 ? 'semana' : 'semanas'),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      await RecordesPessoaisService.salvarPeriodoConfigurado(
                        unidade: unidade,
                        quantidade: quantidade,
                      );
                      if (context.mounted) Navigator.pop(context, true);
                    },
                    child: const Text('Salvar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (salvou == true) await _carregarDadosLocais();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final onSurface = tema.colorScheme.onSurface;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: false,
        title: RichText(
          text: const TextSpan(
            children: [
              TextSpan(
                text: 'Cronos ',
                style: TextStyle(
                  color: Colors.blueAccent,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontStyle: FontStyle.italic,
                ),
              ),
              TextSpan(
                text: 'Edital',
                style: TextStyle(
                  color: Colors.lightBlue,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        actions: [SeloLicenca(info: _infoLicenca)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirCronometro(context),
        backgroundColor: const Color(0xFF27ae60),
        icon: const Icon(Icons.timer_outlined),
        label: const Text('Estudar'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _atalhosTopo(tema),
            _cabecalhoMural(onSurface),
            const SizedBox(height: 24),
            StreakCard(streak: _streak, onTap: _abrirMiniCalendarioStreak),
            SugestaoCard(
              sugestao: _sugestao,
              onConfigurar: _abrirConfiguracaoPeriodoSugestao,
              onEstudar: (materiaId) => _abrirCronometro(
                context,
                materiaIdInicial: materiaId,
              ),
            ),
            DestaquesCard(destaques: _destaques),
            RankingMateriasCard(ranking: _rankingMaterias),
            _atalhoTodosSimulados(),
            EstatisticasGeraisCard(
              totalSegundos: _totalSegundosGerais,
              totalQuestoes: _totalQuestoesGerais,
              totalAcertos: _totalAcertosGerais,
              totalConcursos: _totalConcursos,
            ),
            const SizedBox(height: 32),
            _cabecalhoConcursos(tema, onSurface),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _abrirCadastroEdital(context),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Cadastrar Novo Concurso'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 24),
            _listaConcursos(),
            _novoConcursoCard(tema, onSurface),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _atalhosTopo(ThemeData tema) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: tema.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tema.dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          IconButton(
            icon: const Icon(Icons.quiz_outlined, color: Colors.blueAccent),
            tooltip: 'Todos os simulados',
            onPressed: _abrirTodosSimulados,
          ),
          IconButton(
            icon: const Icon(Icons.school_outlined, color: Colors.indigo),
            tooltip: 'Matérias',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TelaMateriasAgrupadas(),
              ),
            ).then((_) => _carregarDadosLocais()),
          ),
          IconButton(
            icon: const Icon(
              Icons.workspace_premium_outlined,
              color: Colors.amber,
            ),
            tooltip: 'Editais Premium',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TelaEditaisPremium(),
              ),
            ).then((_) => _carregarDadosLocais()),
          ),
          IconButton(
            icon: const Icon(Icons.menu_book_outlined, color: Colors.teal),
            tooltip: 'Minha Biblioteca',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TelaBiblioteca(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.brightness_6_outlined),
            tooltip: 'Tema',
            onPressed: () => _abrirSeletorDeTema(context),
          ),
          IconButton(
            icon: const Icon(Icons.sync, color: Colors.green),
            tooltip: 'Sincronizar',
            onPressed: () => _iniciarSincronizacao(context),
          ),
        ],
      ),
    );
  }

  Widget _cabecalhoMural(Color onSurface) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Text(
            'MURAL DE CONCURSOS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.blueAccent,
            ),
          ),
        ),
        const SizedBox(height: 12),
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Meus ',
                style: TextStyle(
                  color: onSurface,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const TextSpan(
                text: 'Concursos',
                style: TextStyle(
                  color: Colors.deepPurpleAccent,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Cada concurso é uma batalha. Guarde cada reprovação, cada aprovação: essa é a história da sua jornada.',
          style: TextStyle(color: Colors.grey, fontSize: 13, height: 1.4),
        ),
      ],
    );
  }

  Widget _atalhoTodosSimulados() {
    return InkWell(
      onTap: _abrirTodosSimulados,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.purple.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.purple.withValues(alpha: 0.25)),
        ),
        child: const Row(
          children: [
            Icon(Icons.quiz_outlined, color: Colors.purple, size: 22),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Todos os simulados',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Agrupados por edital',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _cabecalhoConcursos(ThemeData tema, Color onSurface) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text(
                    'CONCURSOS EM FOCO TOTAL',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.blueAccent,
                      letterSpacing: 0.5,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(Icons.track_changes, size: 12, color: Colors.redAccent),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Prioridade absoluta',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Concursos que estao no centro da sua rotina agora.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: tema.brightness == Brightness.dark
                ? Colors.white12
                : Colors.grey.shade200,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '$_totalConcursos concursos',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: onSurface.withValues(alpha: 0.7),
            ),
          ),
        ),
      ],
    );
  }

  Widget _listaConcursos() {
    if (_carregando) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_concursos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Nenhum concurso encontrado.',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    return Column(
      children: _concursos
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .map(
            (concurso) => ConcursoCard(
              concurso: concurso,
              onAlternarEstatisticas: (valor) =>
                  _alternarContarEstatisticas(concurso, valor),
              onEditar: () => _editarConcurso(context, concurso),
              onExcluir: () => _confirmarEExcluirConcurso(context, concurso),
              onAbrir: () => _abrirEdital(context, concurso),
            ),
          )
          .toList(),
    );
  }

  Widget _novoConcursoCard(ThemeData tema, Color onSurface) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: OutlinedButton(
        onPressed: () => _abrirCadastroEdital(context),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 24),
          side: BorderSide(color: tema.dividerColor),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Column(
          children: [
            const Icon(Icons.add, color: Colors.grey),
            const SizedBox(height: 8),
            Text(
              'Novo concurso',
              style: TextStyle(fontWeight: FontWeight.bold, color: onSurface),
            ),
            const Text(
              'Importe JSON ou cadastre\nmanualmente',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
