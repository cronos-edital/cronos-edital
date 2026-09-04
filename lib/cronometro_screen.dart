import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db/database_helper.dart';

class CronometroScreen extends StatefulWidget {
  // Permite abrir a tela já com o concurso/matéria/tópico corretos
  // pré-selecionados (ex.: vindo de "Iniciar" dentro de um edital ou
  // de um tópico específico). Todos são opcionais — sem eles, o
  // comportamento é o mesmo de antes (usuário escolhe manualmente).
  final String? concursoIdInicial;
  final String? materiaIdInicial;
  final String? topicoIdInicial;

  const CronometroScreen({
    Key? key,
    this.concursoIdInicial,
    this.materiaIdInicial,
    this.topicoIdInicial,
  }) : super(key: key);

  @override
  State<CronometroScreen> createState() => _CronometroScreenState();
}

class _CronometroScreenState extends State<CronometroScreen> {
  // Listas para os Dropdowns
  List<Map<String, dynamic>> _concursos = [];
  List<Map<String, dynamic>> _materias = [];
  List<dynamic> _topicosDaMateria = [];

  // Seleções do usuário
  String? _selectedConcursoId;
  String? _selectedMateriaId;
  String? _selectedTopicoId;

  // Variáveis do Cronômetro
  Timer? _timer;
  int _segundos = 0;
  bool _isRunning = false;
  DateTime? _horaInicio;
  bool _carregandoTopicos = false;

  @override
  void initState() {
    super.initState();
    _carregarConcursos();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // 1. Carrega os concursos: sempre mescla o que está no SQLite com o que
  // está no SharedPreferences (fonte mais atualizada, usada por todas as
  // outras telas) e se auto-corrige — em vez de só usar o SharedPreferences
  // quando o SQLite estivesse totalmente vazio. Isso evita ficar com uma
  // lista "congelada" quando o espelhamento pro SQLite falhou/atrasou em
  // algum sync anterior, mesmo já havendo ALGUNS concursos ali.
  Future<void> _carregarConcursos() async {
    final doSqlite = await DatabaseHelper.instance.getConcursos();
    final doPrefs = await _lerConcursosDoSharedPreferences();

    final porId = <String, Map<String, dynamic>>{};
    for (final c in doSqlite) {
      porId[c['id'].toString()] = c;
    }
    for (final c in doPrefs) {
      porId[c['id'].toString()] = c; // SharedPreferences é a fonte mais atual, então vence em conflito
    }
    final concursos = porId.values.toList();

    // Mantém o SQLite sempre alinhado com esse resultado mesclado.
    await DatabaseHelper.instance.sincronizarConcursos(concursos);

    setState(() {
      _concursos = concursos;
      if (_concursos.isEmpty) return;

      // Usa o concurso pré-selecionado se ele existir na lista local,
      // senão cai no primeiro concurso disponível.
      final existeConcursoInicial = widget.concursoIdInicial != null &&
          _concursos.any((c) => c['id'] == widget.concursoIdInicial);
      _selectedConcursoId = existeConcursoInicial ? widget.concursoIdInicial : _concursos.first['id'];
    });
    if (_selectedConcursoId != null) {
      await _carregarMaterias(_selectedConcursoId!, preSelecionar: true);
    }
  }

  Future<List<Map<String, dynamic>>> _lerConcursosDoSharedPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('ct_concursos');
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return [];
      return decoded.whereType<Map>().map((c) {
        return {
          'id': (c['id'] ?? '').toString(),
          'nome': (c['nome'] ?? c['titulo'] ?? 'Sem nome').toString(),
          'banca': (c['banca'] ?? '').toString(),
        };
      }).where((c) => (c['id'] as String).isNotEmpty).toList();
    } catch (e) {
      debugPrint('Erro ao ler ct_concursos do SharedPreferences: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _lerMateriasDoSharedPreferences(String concursoId) async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('ct_materias');
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return [];
      return decoded.whereType<Map>().where((m) {
        final idDoConcurso = (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '').toString();
        return idDoConcurso == concursoId;
      }).map((m) {
        return {
          'id': (m['id'] ?? '').toString(),
          'concursoId': concursoId,
          'nome': (m['nome'] ?? m['titulo'] ?? 'Sem nome').toString(),
        };
      }).where((m) => (m['id'] as String).isNotEmpty).toList();
    } catch (e) {
      debugPrint('Erro ao ler ct_materias do SharedPreferences: $e');
      return [];
    }
  }

  // 2. Carrega as matérias vinculadas ao concurso selecionado — mesma
  // lógica de mesclar sempre (não só quando vazio) usada em _carregarConcursos.
  Future<void> _carregarMaterias(String concursoId, {bool preSelecionar = false}) async {
    final doSqlite = await DatabaseHelper.instance.getMateriasPorConcurso(concursoId);
    final doPrefs = await _lerMateriasDoSharedPreferences(concursoId);

    final porId = <String, Map<String, dynamic>>{};
    for (final m in doSqlite) {
      porId[m['id'].toString()] = m;
    }
    for (final m in doPrefs) {
      porId[m['id'].toString()] = m;
    }
    final materias = porId.values.toList();

    // Insere aditivamente (NUNCA sincronizarMaterias aqui — apaga a
    // tabela inteira e apagaria as matérias de outros concursos).
    for (final m in materias) {
      await DatabaseHelper.instance.inserirMateriaLocal(m);
    }

    setState(() {
      _materias = materias;
      if (_materias.isEmpty) {
        _selectedMateriaId = null;
      } else if (preSelecionar &&
          widget.materiaIdInicial != null &&
          _materias.any((m) => m['id'] == widget.materiaIdInicial)) {
        _selectedMateriaId = widget.materiaIdInicial;
      } else {
        _selectedMateriaId = _materias.first['id'];
      }
    });
    if (_selectedMateriaId != null) {
      await _carregarTopicos(_selectedMateriaId!, preSelecionar: preSelecionar);
    } else {
      setState(() {
        _topicosDaMateria = [];
        _selectedTopicoId = null;
      });
    }
  }

  // 3. Carrega os tópicos da matéria (opcional — usuário pode deixar em "Geral")
  Future<void> _carregarTopicos(String materiaId, {bool preSelecionar = false}) async {
    setState(() => _carregandoTopicos = true);
    final prefs = await SharedPreferences.getInstance();
    final topicosJson = prefs.getString('ct_topicos');
    List<dynamic> todosTopicos = [];
    if (topicosJson != null && topicosJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(topicosJson);
        if (decoded is List) todosTopicos = decoded;
      } catch (_) {}
    }

    final topicosDaMateria = todosTopicos
        .whereType<Map>()
        .where((t) => (t['materiaId'] ?? '').toString() == materiaId)
        .toList();

    setState(() {
      _topicosDaMateria = topicosDaMateria;
      if (preSelecionar &&
          widget.topicoIdInicial != null &&
          topicosDaMateria.any((t) => t['id'].toString() == widget.topicoIdInicial)) {
        _selectedTopicoId = widget.topicoIdInicial;
      } else {
        _selectedTopicoId = null; // "Geral" por padrão
      }
      _carregandoTopicos = false;
    });
  }

  // 4. Lógica do Cronômetro
  void _iniciarCronometro() {
    if (_selectedConcursoId == null || _selectedMateriaId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione um concurso e uma matéria primeiro.')),
      );
      return;
    }

    setState(() {
      _isRunning = true;
      _horaInicio ??= DateTime.now(); // Salva a hora exata do início
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _segundos++;
      });
    });
  }

  void _pausarCronometro() {
    _timer?.cancel();
    setState(() => _isRunning = false);
  }

  Future<void> _pararESalvar() async {
    if (!_isRunning && _segundos == 0) return;

    _timer?.cancel();

    // Denormaliza o nome junto com o id: se por qualquer motivo o
    // materiaId divergir do id atual em ct_materias (ex.: matéria foi
    // recriada no desktop com novo id), telas como tela_edital.dart
    // ainda conseguem atribuir a sessão à matéria certa casando pelo nome.
    final nomeConcurso = _concursos
        .firstWhere((c) => c['id'] == _selectedConcursoId, orElse: () => const {})['nome'];
    final nomeMateria = _materias
        .firstWhere((m) => m['id'] == _selectedMateriaId, orElse: () => const {})['nome'];

    final sessao = {
      'id': 'sess_${DateTime.now().millisecondsSinceEpoch}', // ID único offline
      'concursoId': _selectedConcursoId,
      'concursoNome': nomeConcurso,
      'materiaId': _selectedMateriaId,
      'materiaNome': nomeMateria,
      'topicoId': _selectedTopicoId,
      'data': DateTime.now().toIso8601String().substring(0, 10), // Formato YYYY-MM-DD
      'horaInicio': _horaInicio?.toIso8601String(),
      'duracaoSegundos': _segundos,
      'origem': 'mobile_offline',
    };

    // Salva no SQLite local (fonte de verdade offline, pendente de sync)
    await DatabaseHelper.instance.inserirSessao(sessao);

    // Escreve também em ct_sessoes (SharedPreferences) para que as telas
    // de estatística (tela_edital/tela_materia) já reflitam essa sessão
    // imediatamente, sem precisar esperar o próximo sync com o PC.
    await _refletirSessaoLocalmente(sessao);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sessão de ${_formatarTempo(_segundos)} salva! Sincronize para enviar ao PC.'),
          backgroundColor: Colors.green,
        ),
      );
    }

    final segundosSalvos = _segundos;
    setState(() {
      _isRunning = false;
      _segundos = 0;
      _horaInicio = null;
    });

    if (segundosSalvos > 0 && mounted) {
      // Espera o rebuild deste setState acontecer antes de fechar a tela:
      // o PopScope usa o `canPop` calculado na última build concluída, e
      // se chamássemos Navigator.pop() na mesma sincronia do setState()
      // acima, ele ainda enxergaria o estado antigo (cronômetro rodando)
      // e bloquearia o fechamento, reabrindo o diálogo de confirmação
      // mesmo a sessão já tendo sido salva.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pop(context, true); // avisa quem abriu que houve mudança
        }
      });
    }
  }

  Future<void> _refletirSessaoLocalmente(Map<String, dynamic> sessao) async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('ct_sessoes');
    List<dynamic> sessoes = [];
    if (json != null && json.isNotEmpty) {
      try {
        final decoded = jsonDecode(json);
        if (decoded is List) sessoes = decoded;
      } catch (_) {}
    }
    sessoes.add(sessao);
    await prefs.setString('ct_sessoes', jsonEncode(sessoes));
  }

  // Formata os segundos para HH:MM:SS
  String _formatarTempo(int segundos) {
    final duration = Duration(seconds: segundos);
    final h = duration.inHours.toString().padLeft(2, '0');
    final m = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final s = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Bloqueia a saída (seta do app OU botão/gesto de voltar do Android)
      // enquanto houver tempo não salvo, para nunca perder uma sessão em
      // andamento silenciosamente.
      canPop: !_isRunning && _segundos == 0,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final decisao = await _confirmarSaidaComTempoNaoSalvo();
        if (decisao == 'salvar') {
          await _pararESalvar(); // já faz o pop(true) internamente
        } else if (decisao == 'descartar' && mounted) {
          Navigator.pop(context);
        }
        // decisao == 'cancelar' (ou dialog fechado): não faz nada, permanece na tela
      },
      child: Scaffold(
      backgroundColor: const Color(0xFF171c28), // Cor de fundo inspirada no seu app desktop
      appBar: AppBar(
        title: const Text('Cronômetro de Estudos'),
        backgroundColor: const Color(0xFF1a1e2a),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: _concursos.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'Nenhum concurso encontrado.\nSincronize com o PC (ícone 🔄 na tela inicial) para importar seus editais.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            )
          : SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  // Dropdown de Concursos
                  const Text('Concurso', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 8),
                  _construirDropdown<String?>(
                    valor: _selectedConcursoId,
                    itens: _concursos.map((c) {
                      return DropdownMenuItem<String?>(
                        value: c['id'],
                        child: Text(c['nome'] ?? '', overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: _isRunning
                        ? null
                        : (novoId) {
                            if (novoId != null) {
                              setState(() => _selectedConcursoId = novoId);
                              _carregarMaterias(novoId);
                            }
                          },
                  ),

                  const SizedBox(height: 20),

                  // Dropdown de Matérias
                  const Text('Matéria', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 8),
                  _materias.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Nenhuma matéria cadastrada para este concurso.', style: TextStyle(color: Colors.white38, fontSize: 12)),
                        )
                      : _construirDropdown<String?>(
                          valor: _selectedMateriaId,
                          itens: _materias.map((m) {
                            return DropdownMenuItem<String?>(
                              value: m['id'],
                              child: Text(m['nome'] ?? '', overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: _isRunning
                              ? null
                              : (novoId) {
                                  if (novoId != null) {
                                    setState(() => _selectedMateriaId = novoId);
                                    _carregarTopicos(novoId);
                                  }
                                },
                        ),

                  const SizedBox(height: 20),

                  // Dropdown de Tópicos (opcional)
                  const Text('Tópico (opcional)', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 8),
                  _carregandoTopicos
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white38)),
                        )
                      : _construirDropdown<String?>(
                          valor: _selectedTopicoId,
                          itens: [
                            const DropdownMenuItem<String?>(value: null, child: Text('Geral (sem tópico específico)')),
                            ..._topicosDaMateria.map((t) {
                              return DropdownMenuItem<String?>(
                                value: t['id'].toString(),
                                child: Text(t['nome'] ?? '', overflow: TextOverflow.ellipsis),
                              );
                            }),
                          ],
                          onChanged: _isRunning ? null : (novoId) => setState(() => _selectedTopicoId = novoId),
                        ),

                  const Spacer(),

                  // Display do Cronômetro
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        _formatarTempo(_segundos),
                        style: const TextStyle(
                          fontSize: 72,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Botões de Ação
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isRunning ? Colors.orange : const Color(0xFF27ae60),
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _isRunning ? _pausarCronometro : _iniciarCronometro,
                          child: Text(
                            _isRunning ? 'PAUSAR' : (_segundos > 0 ? 'CONTINUAR' : 'INICIAR'),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFe74c3c),
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _isRunning || _segundos > 0 ? _pararESalvar : null,
                          child: const Text(
                            'PARAR E SALVAR',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // Espaço reservado para a navigation bar do Android
                  const SizedBox(height: 24),
                ],
              ),
            ),
            ),
      ),
      ),
    );
  }

  Future<String?> _confirmarSaidaComTempoNaoSalvo() {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair sem salvar?'),
        content: Text('Você tem ${_formatarTempo(_segundos)} de estudo não salvos. O que deseja fazer?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'cancelar'),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'descartar'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Descartar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, 'salvar'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF27ae60), foregroundColor: Colors.white),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  Widget _construirDropdown<T>({
    required T valor,
    required List<DropdownMenuItem<T>> itens,
    required ValueChanged<T?>? onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF202635),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          dropdownColor: const Color(0xFF202635),
          style: const TextStyle(color: Colors.white),
          isExpanded: true,
          value: valor,
          items: itens,
          onChanged: onChanged,
        ),
      ),
    );
  }
}