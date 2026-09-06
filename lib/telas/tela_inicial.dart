import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import 'package:tracker_editais/servicos/sincronizacao_service.dart';
import 'package:tracker_editais/servicos/streak_service.dart';
import 'package:tracker_editais/servicos/recordes_pessoais_service.dart';
import 'package:tracker_editais/servicos/ranking_materias_service.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';
import 'tela_edital.dart' as edital_tela;
import 'tela_cadastro_edital.dart' as cadastro_tela;
import 'tela_materias_agrupadas.dart';
import 'tela_biblioteca.dart';
import '../cronometro_screen.dart';
import '../db/database_helper.dart';
import '../theme_controller.dart';
import 'tela_editais_premium.dart';
import '../servicos/estatisticas_concursos_service.dart';
import '../servicos/concurso_cascade_service.dart';

class TelaInicialMobile extends StatefulWidget {
  const TelaInicialMobile({super.key});

  @override
  _TelaInicialMobileState createState() => _TelaInicialMobileState();
}

class _TelaInicialMobileState extends State<TelaInicialMobile> {
  bool _carregando = true;
  List<dynamic> _concursos = [];
  int _totalConcursos = 0;

  // Estatísticas Gerais Globais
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
    final prefs = await AppStorage.getInstance();

    final concursosDecodificados = await DatabaseHelper.instance.getConcursos();
    final materiasDecodificadas = await _lerMateriasDoBanco();
    String? questoesJson = prefs.getString('ct_questoes');

    if (concursosDecodificados.isNotEmpty) {
      try {
        List<dynamic> questoesDecodificadas = questoesJson != null
            ? jsonDecode(questoesJson)
            : [];

        await _calcularEstatisticasReais(
          materiasDecodificadas,
          questoesDecodificadas,
        );
        if (!mounted) return;
        setState(() {
          _concursos = concursosDecodificados;
          _totalConcursos = _concursos.length;
        });
      } catch (e) {
        debugPrint('Erro ao decodificar dados locais: $e');
      }
    }

    // Atualiza o streak (aplica congelamento automático se necessário) toda
    // vez que os dados são recarregados — cobre tanto a abertura do app
    // quanto o retorno de uma sessão de estudo recém-registrada.
    final streak = await StreakService.obterEAtualizar();
    if (mounted) {
      setState(() => _streak = streak);
      if (streak.congelamentoUsadoAgora) {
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
      if (streak.marcoBatidoAgora != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '🏅 Marco de ${streak.marcoBatidoAgora} dias seguidos alcançado!',
              ),
              backgroundColor: Colors.amber.shade800,
            ),
          );
        });
      }
    }

    // Recordes/padrões pessoais — leve o suficiente para rodar toda vez
    // que os dados são recarregados, sem precisar de estado persistido.
    final destaques = await RecordesPessoaisService.obterDestaques();
    final sugestao = await RecordesPessoaisService.obterSugestaoHoje();
    final ranking = await RankingMateriasService.obterTop(limite: 5);
    final infoLicenca = await LicencaService.obterInfoLicenca();
    if (mounted) {
      setState(() {
        _destaques = destaques;
        _sugestao = sugestao;
        _rankingMaterias = ranking;
        _infoLicenca = infoLicenca;
      });
    }

    setState(() => _carregando = false);
  }

  Future<List<Map<String, dynamic>>> _lerMateriasDoBanco() async {
    final db = await DatabaseHelper.instance.database;
    return db.query('materias');
  }

  // ── Selo de licença: vitalícia (ícone) ou dias restantes ──
  Widget _construirSeloLicenca() {
    final info = _infoLicenca;
    if (info == null) return const SizedBox.shrink();

    if (info.vitalicia) {
      return const Padding(
        padding: EdgeInsets.only(right: 4),
        child: Tooltip(
          message: 'Licença vitalícia',
          child: Icon(Icons.all_inclusive, size: 18, color: Colors.amber),
        ),
      );
    }

    final dias = info.diasRestantes ?? 0;
    final corAviso = dias <= 7
        ? Colors.red
        : (dias <= 30 ? Colors.orange : Colors.grey);

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Tooltip(
        message: 'Licença expira em $dias dia(s)',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: corAviso.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, size: 13, color: corAviso),
              const SizedBox(width: 4),
              Text(
                '${dias}d',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: corAviso,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Ranking das 5 matérias mais estudadas (todos os concursos) ──
  Widget _construirCardRankingMaterias() {
    if (_rankingMaterias.isEmpty) return const SizedBox.shrink();

    final maiorTempo = _rankingMaterias.first.segundos;
    const medalhas = ['🥇', '🥈', '🥉', '4º', '5º'];

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.emoji_events_outlined,
                  size: 16,
                  color: Colors.amber,
                ),
                SizedBox(width: 6),
                Text(
                  'MATÉRIAS MAIS ESTUDADAS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...List.generate(_rankingMaterias.length, (index) {
              final item = _rankingMaterias[index];
              final proporcao = maiorTempo > 0
                  ? item.segundos / maiorTempo
                  : 0.0;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == _rankingMaterias.length - 1 ? 0 : 12,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        medalhas[index],
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  item.nome,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _formatarTempo(item.segundos),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blueAccent,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: proporcao,
                              minHeight: 5,
                              backgroundColor: Theme.of(context).dividerColor,
                              color: Colors.amber,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.concursoNome,
                            style: const TextStyle(
                              fontSize: 9,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _abrirTodosSimulados() async {
    final prefs = await AppStorage.getInstance();
    final simuladosJson = prefs.getString('ct_simulados');
    final simulados = <Map<String, dynamic>>[];

    if (simuladosJson != null && simuladosJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(simuladosJson);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              simulados.add(Map<String, dynamic>.from(item));
            }
          }
        }
      } catch (_) {}
    }

    final mapaConcurso = {
      for (final concurso in _concursos)
        (concurso['id'] ?? '').toString(): concurso as Map<String, dynamic>,
    };

    final agrupados = <String, List<Map<String, dynamic>>>{};
    for (final simulado in simulados) {
      final concursoId =
          (simulado['concursoId'] ?? simulado['concurso_id'] ?? '').toString();
      if (concursoId.isEmpty) continue;
      agrupados
          .putIfAbsent(concursoId, () => <Map<String, dynamic>>[])
          .add(simulado);
    }

    final chavesOrdenadas = agrupados.keys.toList()
      ..sort((a, b) {
        final nomeA =
            (mapaConcurso[a]?['titulo'] ?? mapaConcurso[a]?['nome'] ?? 'Edital')
                .toString();
        final nomeB =
            (mapaConcurso[b]?['titulo'] ?? mapaConcurso[b]?['nome'] ?? 'Edital')
                .toString();
        return nomeA.toLowerCase().compareTo(nomeB.toLowerCase());
      });

    if (!mounted) return;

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
                'Todos os simulados',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Agrupados por edital',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              if (chavesOrdenadas.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Nenhum simulado cadastrado.',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              else
                ...chavesOrdenadas.map((concursoId) {
                  final nomeEdital =
                      (mapaConcurso[concursoId]?['titulo'] ??
                              mapaConcurso[concursoId]?['nome'] ??
                              'Edital')
                          .toString();
                  final simuladosDoEdital =
                      agrupados[concursoId] ?? const <Map<String, dynamic>>[];
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nomeEdital,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...simuladosDoEdital.map((simulado) {
                          final nome = (simulado['nome'] ?? 'Simulado')
                              .toString();
                          final nota =
                              num.tryParse(
                                simulado['pct']?.toString() ?? '0',
                              ) ??
                              0;
                          final data = (simulado['criadoEm'] ?? '').toString();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: nota >= 70
                                        ? Colors.green.withValues(alpha: 0.15)
                                        : (nota >= 50
                                              ? Colors.orange.withValues(
                                                  alpha: 0.15,
                                                )
                                              : Colors.red.withValues(
                                                  alpha: 0.15,
                                                )),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${nota.round()}%',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: nota >= 70
                                            ? Colors.green
                                            : (nota >= 50
                                                  ? Colors.orange
                                                  : Colors.red),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        nome,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        data.length >= 10
                                            ? '${data.substring(8, 10)}/${data.substring(5, 7)}/${data.substring(0, 4)}'
                                            : data,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  // ── Cálculo Real baseado em Concurso, Matérias, Sessões e Questões ──
  Future<void> _calcularEstatisticasReais(
    List<dynamic> materias,
    List<dynamic> questoes,
  ) async {
    final resultado = await const EstatisticasConcursosService().calcular(
      concursos: _concursos.whereType<Map<String, dynamic>>().toList(),
      materias: materias,
      questoes: questoes,
    );
    _totalSegundosGerais = resultado.segundosGerais;
    _totalQuestoesGerais = resultado.questoesGerais;
    _totalAcertosGerais = resultado.acertosGerais;
  }

  String _formatarTempo(int segundos) {
    if (segundos == 0) return '0h';
    int minutos = segundos ~/ 60;
    if (minutos < 60) return '${minutos}min';
    int h = minutos ~/ 60;
    int m = minutos % 60;
    if (m == 0) return '${h}h';
    return '${h}h${m}min';
  }

  Future<void> _alternarContarEstatisticas(
    Map<String, dynamic> concurso,
    bool valor,
  ) async {
    setState(() {
      concurso['contarEstatisticas'] = valor;
    });

    final prefs = await AppStorage.getInstance();
    final json = prefs.getString('ct_concursos');
    List<dynamic> lista = [];
    if (json != null && json.isNotEmpty) {
      try {
        final decoded = jsonDecode(json);
        if (decoded is List) lista = decoded;
      } catch (_) {}
    }
    final idConcurso = concurso['id'].toString();
    final idx = lista.indexWhere(
      (c) => c is Map && c['id'].toString() == idConcurso,
    );
    if (idx >= 0) {
      final atualizado = Map<String, dynamic>.from(lista[idx] as Map);
      atualizado['contarEstatisticas'] = valor;
      lista[idx] = atualizado;
      await prefs.setString('ct_concursos', jsonEncode(lista));
    }

    final materias = await _lerMateriasDoBanco();
    final questoesJson = prefs.getString('ct_questoes');
    await _calcularEstatisticasReais(
      materias,
      questoesJson != null && questoesJson.isNotEmpty
          ? jsonDecode(questoesJson)
          : [],
    );
    if (mounted) setState(() {});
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
    if (resultado == true) {
      await _carregarDadosLocais();
    }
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
    if (resultado == true) {
      await _carregarDadosLocais();
    }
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

    await const ConcursoCascadeService().excluir(concurso['id'].toString());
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
    if (escolhido != null) {
      await ThemeController.instance.definir(escolhido);
    }
  }

  Future<void> _abrirCadastroEdital(BuildContext context) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => cadastro_tela.TelaCadastroEdital(),
      ),
    );
    if (resultado == true) {
      await _carregarDadosLocais();
    }
  }

  Future<void> _iniciarSincronizacao(BuildContext context) async {
    final syncService = SincronizacaoService();
    String ipSalvo = await syncService.obterUltimoIp();
    TextEditingController ipController = TextEditingController(text: ipSalvo);

    String? ipDigitado = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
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
              onPressed: () => Navigator.pop(context, null),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, ipController.text.trim()),
              child: const Text('Sincronizar'),
            ),
          ],
        );
      },
    );

    if (ipDigitado == null || ipDigitado.isEmpty) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    final resultado = await syncService.sincronizarComPC(ipDigitado);
    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(resultado['mensagem']),
        backgroundColor: resultado['ok'] ? Colors.green : Colors.red,
      ),
    );

    if (resultado['ok']) await _carregarDadosLocais();
  }

  Widget _construirLogo(String? base64Str) {
    if (base64Str != null && base64Str.contains('base64,')) {
      try {
        String pureBase64 = base64Str.split('base64,')[1];
        Uint8List bytes = base64Decode(pureBase64);
        return Image.memory(bytes, width: 60, height: 60, fit: BoxFit.contain);
      } catch (e) {
        debugPrint('Erro ao decodificar imagem: $e');
      }
    }
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.account_balance, color: Colors.grey, size: 30),
    );
  }

  // ── Card de Streak (sequência de dias estudados, com congelamento) ──
  Widget _construirCardStreak() {
    final streak = _streak;
    if (streak == null) return const SizedBox.shrink();

    final onSurface = Theme.of(context).colorScheme.onSurface;
    final corFogo = streak.diasSeguidos > 0 ? Colors.deepOrange : Colors.grey;
    final noRecorde =
        streak.diasSeguidos > 0 && streak.diasSeguidos >= streak.recorde;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _abrirMiniCalendarioStreak,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: streak.diasSeguidos > 0
              ? LinearGradient(
                  colors: [
                    Colors.deepOrange.withValues(alpha: 0.12),
                    Colors.orange.withValues(alpha: 0.04),
                  ],
                )
              : null,
          color: streak.diasSeguidos > 0 ? null : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: streak.diasSeguidos > 0
                ? Colors.deepOrange.withValues(alpha: 0.25)
                : Theme.of(context).dividerColor,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.local_fire_department, color: corFogo, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        streak.diasSeguidos > 0
                            ? '${streak.diasSeguidos} dia(s) seguidos'
                            : 'Comece sua sequência hoje',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      if (noRecorde) ...[
                        const SizedBox(width: 6),
                        const Text('🏆', style: TextStyle(fontSize: 13)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    streak.estudouHoje
                        ? 'Você já estudou hoje — sequência garantida!'
                        : 'Estude hoje para manter sua sequência viva.',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  if (!noRecorde && streak.recorde > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Seu recorde: ${streak.recorde} dia(s)',
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ],
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message:
                      '${streak.congelamentosDisponiveis} congelamento(s) disponível(is)\nProtegem sua sequência se você faltar um dia.',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.ac_unit,
                        size: 18,
                        color: Colors.lightBlue,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${streak.congelamentosDisponiveis}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.lightBlue,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                const Icon(
                  Icons.calendar_month_outlined,
                  size: 14,
                  color: Colors.grey,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Mini-calendário (heatmap) do streak, tocado a partir do card ──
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
    for (int w = 0; w < 12; w++) {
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
                              cor =
                                  Theme.of(context).brightness ==
                                      Brightness.dark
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

  // ── Sugestão preditiva: convite baseado no padrão, ANTES de estudar ──
  Widget _construirCardSugestao() {
    final sugestao = _sugestao;
    if (sugestao == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.blueAccent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Text('🔮', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Hora de manter o ritmo?',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _abrirConfiguracaoPeriodoSugestao,
                      borderRadius: BorderRadius.circular(12),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.tune, size: 16, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  sugestao.mensagem,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () =>
                _abrirCronometro(context, materiaIdInicial: sugestao.materiaId),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blueAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Estudar',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ── Configuração do período usado para detectar o padrão da sugestão ──
  Future<void> _abrirConfiguracaoPeriodoSugestao() async {
    final atual = await RecordesPessoaisService.obterPeriodoConfigurado();
    String unidade = atual.unidade;
    int quantidade = atual.quantidade;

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
                    Text('A cada', style: const TextStyle(fontSize: 13)),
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

    if (salvou == true) {
      await _carregarDadosLocais();
    }
  }

  // ── Destaques pessoais (recordes e padrões, tipo "recorde pessoal" do Strava) ──
  Widget _construirCardDestaques() {
    if (_destaques.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _destaques.map((d) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Text(d.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.titulo,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      d.subtitulo,
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _construirEstatisticasGerais() {
    String tempoDisplay = _formatarTempo(_totalSegundosGerais);
    String questoesDisplay = _totalQuestoesGerais > 0
        ? _totalQuestoesGerais.toString()
        : '0';

    String taxaDisplay = '-';
    if (_totalQuestoesGerais > 0) {
      double taxa = (_totalAcertosGerais / _totalQuestoesGerais) * 100;
      taxaDisplay = '${taxa.toStringAsFixed(0)}%';
    }

    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ESTATÍSTICAS GERAIS',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _itemEstatistica(tempoDisplay, 'Horas totais', Colors.blue),
                _itemEstatistica(
                  questoesDisplay,
                  'Questões resolvidas',
                  Colors.orange,
                ),
                _itemEstatistica(
                  taxaDisplay,
                  'Taxa média de acertos',
                  Colors.green,
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16.0),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Column(
                      children: const [
                        Text(
                          '-',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Último Simulado',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'média geral: -',
                          style: TextStyle(fontSize: 9, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _itemEstatistica(
                    _totalConcursos.toString(),
                    'Concursos realizados',
                    Colors.deepPurple,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemEstatistica(String valor, String rotulo, Color cor) {
    return Column(
      children: [
        Text(
          valor,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: cor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          rotulo,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 9,
            color: Colors.grey,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _miniEstatisticaConcurso(String valor, String rotulo) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            valor,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            rotulo,
            style: const TextStyle(
              fontSize: 9,
              color: Colors.grey,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCartaoConcurso(Map<String, dynamic> concurso) {
    String titulo = concurso['titulo'] ?? concurso['nome'] ?? 'Sem Título';
    String banca =
        concurso['banca'] ?? concurso['instituicao'] ?? 'Banca indefinida';
    String cargo = concurso['cargo'] ?? 'Cargo indefinido';
    String logoBase64 = concurso['logoBase64'] ?? '';

    var salarioCru = concurso['salario'];
    String salario =
        salarioCru != null && salarioCru.toString().trim().isNotEmpty
        ? salarioCru.toString()
        : 'R\$ -';
    if (!salario.contains('R\$') && salario != 'R\$ -') {
      salario = 'R\$ $salario';
    }

    String diasProva = '-';
    String dataProvaString =
        concurso['data_prova'] ?? concurso['dataProva'] ?? '';
    if (dataProvaString.isNotEmpty) {
      try {
        DateTime dataProva = DateTime.parse(dataProvaString);
        DateTime hoje = DateTime.now();
        hoje = DateTime(hoje.year, hoje.month, hoje.day);
        dataProva = DateTime(dataProva.year, dataProva.month, dataProva.day);
        int diferencaDias = dataProva.difference(hoje).inDays;
        diasProva = diferencaDias < 0 ? '0' : diferencaDias.toString();
      } catch (e) {
        diasProva = '-';
      }
    }

    int segundosCard = concurso['_segundosCalculados'] ?? 0;
    String horasCard = segundosCard > 0 ? _formatarTempo(segundosCard) : '-';

    int questoesCardNum = concurso['_questoesCalculadas'] ?? 0;
    String questoesCard = questoesCardNum > 0
        ? questoesCardNum.toString()
        : '-';

    int acertosCardNum = concurso['_acertosCalculados'] ?? 0;
    String acertosCard = questoesCardNum > 0 ? '$acertosCardNum' : '-';

    String totalTopicos = concurso['total_topicos']?.toString() ?? '0';
    String topicosConcluidos =
        concurso['topicos_concluidos']?.toString() ?? '0';
    String totalMaterias = concurso['total_materias']?.toString() ?? '0';

    int tTotal = int.tryParse(totalTopicos) ?? 0;
    int tConc = int.tryParse(topicosConcluidos) ?? 0;
    double progressoValor = tTotal > 0 ? (tConc / tTotal) : 0.0;
    String progressoPercentual = '${(progressoValor * 100).toInt()}%';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _construirLogo(logoBase64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        banca,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cargo,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        salario,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: const [
                          Icon(
                            Icons.sports_martial_arts,
                            size: 14,
                            color: Colors.grey,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'FAIXA BRANCA',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Text(
                      diasProva,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.redAccent,
                      ),
                    ),
                    const Text(
                      'DIAS P/\nPROVA',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9,
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _miniEstatisticaConcurso(horasCard, 'HORAS')),
                const SizedBox(width: 8),
                Expanded(
                  child: _miniEstatisticaConcurso(questoesCard, 'QUESTÕES'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _miniEstatisticaConcurso(acertosCard, 'ACERTOS'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Progresso $tConc / $tTotal ($progressoPercentual)',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Matérias $totalMaterias  Tópicos $tTotal',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progressoValor,
              backgroundColor: Theme.of(context).dividerColor,
              color: Theme.of(context).colorScheme.primary,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Contar nas estatísticas gerais',
                  style: TextStyle(fontSize: 12),
                ),
                SizedBox(
                  height: 24,
                  child: Switch(
                    value: concurso['contarEstatisticas'] != false,
                    onChanged: (val) =>
                        _alternarContarEstatisticas(concurso, val),
                    activeThumbColor: Colors.blueAccent,
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12.0),
              child: Divider(height: 1),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Último estudo: nenhum\nestudo',
                  style: TextStyle(fontSize: 10, color: Colors.grey),
                ),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () => _editarConcurso(context, concurso),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 32),
                        side: BorderSide(color: Theme.of(context).dividerColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: const Text(
                        'Editar',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: () =>
                          _confirmarEExcluirConcurso(context, concurso),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 32),
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: const Text(
                        'Excluir',
                        style: TextStyle(fontSize: 11, color: Colors.redAccent),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: () => _abrirEdital(context, concurso),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text(
                        'Abrir →',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final onSurface = tema.colorScheme.onSurface;
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: false,
        // Logo atualizada para CronosEdital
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
        actions: [_construirSeloLicenca()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirCronometro(context),
        backgroundColor: const Color(0xFF27ae60),
        icon: const Icon(Icons.timer_outlined),
        label: const Text('Estudar'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Barra de Atalhos e Ferramentas (Material Design Limpo) ──
            Container(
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
                    icon: const Icon(
                      Icons.quiz_outlined,
                      color: Colors.blueAccent,
                    ),
                    tooltip: 'Todos os simulados',
                    onPressed: _abrirTodosSimulados,
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.school_outlined,
                      color: Colors.indigo,
                    ),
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
                    icon: const Icon(
                      Icons.menu_book_outlined,
                      color: Colors.teal,
                    ),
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
            ),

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
            const SizedBox(height: 24),

            _construirCardStreak(),
            _construirCardSugestao(),
            _construirCardDestaques(),
            _construirCardRankingMaterias(),

            InkWell(
              onTap: _abrirTodosSimulados,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: Colors.purple.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.purple.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.quiz_outlined,
                      color: Colors.purple,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Todos os simulados',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Agrupados por edital',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              ),
            ),

            _construirEstatisticasGerais(),
            const SizedBox(height: 32),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'CONCURSOS EM FOCO TOTAL',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueAccent,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.track_changes,
                            size: 12,
                            color: Colors.redAccent,
                          ),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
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
            ),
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

            if (_carregando)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_concursos.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Text(
                    'Nenhum concurso encontrado.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              Column(
                children: _concursos
                    .map(
                      (item) => _construirCartaoConcurso(
                        item as Map<String, dynamic>,
                      ),
                    )
                    .toList(),
              ),

            Container(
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
                  side: BorderSide(
                    color: tema.dividerColor,
                    style: BorderStyle.solid,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.add, color: Colors.grey),
                    const SizedBox(height: 8),
                    Text(
                      'Novo concurso',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: onSurface,
                      ),
                    ),
                    const Text(
                      'Importe JSON ou cadastre\nmanualmente',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
