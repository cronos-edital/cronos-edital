import '../agenda/agenda_service.dart';
import '../agenda/evento_concurso.dart';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';
import '../servicos/prompt_extracao_edital.dart';

class TelaCadastroEdital extends StatefulWidget {
  // Quando fornecido, a tela entra em modo EDIÇÃO: os campos vêm
  // preenchidos com os dados desse concurso e, ao salvar, atualiza o
  // registro existente em vez de criar um novo.
  final Map<String, dynamic>? concursoExistente;

  const TelaCadastroEdital({super.key, this.concursoExistente});

  bool get _emEdicao => concursoExistente != null;

  @override
  State<TelaCadastroEdital> createState() => _TelaCadastroEditalState();
}

// Estrutura temporária de matéria->tópico->subtópico enquanto o usuário
// revisa o que foi importado, antes de salvar de fato.
class _MateriaTemp {
  String nome;
  final List<_TopicoTemp> topicos;
  _MateriaTemp(this.nome, this.topicos);
}

class _TopicoTemp {
  String nome;
  final List<String> subtopicos;
  _TopicoTemp(this.nome, this.subtopicos);
}

class _TelaCadastroEditalState extends State<TelaCadastroEdital> {
  int _passoAtual = 0;
  bool _isPreEdital = false;
  DateTime? _dataProva;

  /// Campo opcional `eventos` do JSON de edital (issue #62).
  Object? _eventosJson;
  bool _salvando = false;
  String? _erroImportacao;
  String? _nomeArquivoImportado;

  final _nomeController = TextEditingController();
  final _cargoController = TextEditingController();
  final _bancaController = TextEditingController();
  final _jsonController = TextEditingController();

  List<_MateriaTemp> _materiasImportadas = [];

  @override
  void initState() {
    super.initState();
    final existente = widget.concursoExistente;
    if (existente != null) {
      _nomeController.text = (existente['nome'] ?? existente['titulo'] ?? '')
          .toString();
      _cargoController.text = (existente['cargo'] ?? '').toString();
      _bancaController.text =
          (existente['banca'] ?? existente['instituicao'] ?? '').toString();
      _isPreEdital = existente['preEdital'] == true;

      String? dataStr = existente['data_prova'] ?? existente['dataProva'];
      if (dataStr != null && dataStr.isNotEmpty) {
        _dataProva = DateTime.tryParse(dataStr);
      }
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _cargoController.dispose();
    _bancaController.dispose();
    _jsonController.dispose();
    super.dispose();
  }

  // ── Escolher e ler um arquivo .json do dispositivo via file_selector ──
  Future<void> _escolherArquivoJSON() async {
    setState(() => _erroImportacao = null);
    try {
      const XTypeGroup typeGroup = XTypeGroup(
        label: 'Arquivos JSON',
        extensions: ['json'],
      );

      final XFile? arquivo = await openFile(acceptedTypeGroups: [typeGroup]);
      if (arquivo == null) return;

      final texto = await arquivo.readAsString();
      setState(() {
        _jsonController.text = texto;
        _nomeArquivoImportado = arquivo.name;
      });
      _processarJSON();
    } catch (e) {
      // Usuário já vê a mensagem de erro na tela (`_erroImportacao`); loga
      // também para investigar falhas recorrentes de leitura de arquivo.
      logErroTratado('TelaCadastroEdital._escolherArquivoJSON', e);
      setState(() => _erroImportacao = 'Erro ao abrir o arquivo: $e');
    }
  }

  void _processarJSON() {
    final texto = _jsonController.text.trim();
    if (texto.isEmpty) {
      setState(() {
        _materiasImportadas = [];
        _erroImportacao = null;
      });
      return;
    }
    try {
      final decodificado = jsonDecode(texto);
      _eventosJson = decodificado is Map ? decodificado['eventos'] : null;
      List<dynamic> listaMaterias;
      if (decodificado is Map && decodificado['materias'] is List) {
        listaMaterias = decodificado['materias'] as List;
      } else if (decodificado is List) {
        listaMaterias = decodificado;
      } else {
        throw const FormatException(
          'Formato não reconhecido — esperava um objeto com "materias" ou uma lista.',
        );
      }

      final materias = listaMaterias
          .map((m) {
            if (m is String) {
              return _MateriaTemp(m, []);
            }
            if (m is Map) {
              final nome = (m['nome'] ?? m['name'] ?? 'Matéria sem nome')
                  .toString();
              final topicosJson = (m['topicos'] is List)
                  ? m['topicos'] as List
                  : [];
              final topicos = topicosJson.map((t) {
                if (t is String) return _TopicoTemp(t, []);
                if (t is Map) {
                  final nomeTopico =
                      (t['nome'] ?? t['name'] ?? 'Tópico sem nome').toString();
                  final subsJson = (t['subtopicos'] is List)
                      ? t['subtopicos'] as List
                      : [];
                  final subs = subsJson
                      .map((s) {
                        if (s is String) return s;
                        if (s is Map) {
                          return (s['nome'] ?? s['name'] ?? '').toString();
                        }
                        return s.toString();
                      })
                      .where((s) => s.trim().isNotEmpty)
                      .toList();
                  return _TopicoTemp(nomeTopico, subs);
                }
                return _TopicoTemp(t.toString(), <String>[]);
              }).toList();
              return _MateriaTemp(nome, topicos);
            }
            return _MateriaTemp(m.toString(), <_TopicoTemp>[]);
          })
          .where((m) => m.nome.trim().isNotEmpty)
          .toList();

      setState(() {
        _materiasImportadas = materias;
        _erroImportacao = materias.isEmpty
            ? 'Nenhuma matéria encontrada nesse JSON.'
            : null;
      });
    } catch (e) {
      // Usuário já vê a mensagem de erro na tela (`_erroImportacao`); loga
      // também para investigar padrões recorrentes de JSON inválido.
      logErroTratado('TelaCadastroEdital._processarJSON', e);
      setState(() {
        _materiasImportadas = [];
        _erroImportacao = 'JSON inválido: $e';
      });
    }
  }

  int get _totalTopicosImportados =>
      _materiasImportadas.fold(0, (acc, m) => acc + m.topicos.length);
  int get _totalSubtopicosImportados => _materiasImportadas.fold(
    0,
    (acc, m) => acc + m.topicos.fold(0, (a2, t) => a2 + t.subtopicos.length),
  );

  Future<void> _verPromptDeExtracao() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Prompt pronto pra IA',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Text(
                'Copie, cole numa IA (ChatGPT, Claude, Gemini etc.) junto '
                'com o texto ou PDF do edital, e depois cole a resposta '
                'dela aqui embaixo, no campo de JSON.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: SelectableText(
                    kPromptExtracaoEdital,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copiar prompt'),
                onPressed: () async {
                  await Clipboard.setData(
                    const ClipboardData(text: kPromptExtracaoEdital),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Prompt copiado.')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _salvarEdital() async {
    if (_nomeController.text.trim().isEmpty ||
        _bancaController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preencha ao menos o nome e a banca.')),
      );
      setState(() => _passoAtual = 0);
      return;
    }

    setState(() => _salvando = true);

    final emEdicao = widget._emEdicao;
    final concursoId = emEdicao
        ? widget.concursoExistente!['id'].toString()
        : 'concurso_${DateTime.now().millisecondsSinceEpoch}';

    final concursoAtualizado = {
      if (emEdicao) ...widget.concursoExistente!,
      'id': concursoId,
      'nome': _nomeController.text.trim(),
      'cargo': _cargoController.text.trim(),
      'banca': _bancaController.text.trim(),
      'preEdital': _isPreEdital,
      'data_prova': _isPreEdital || _dataProva == null
          ? null
          : _dataProva!.toIso8601String(),
      if (!emEdicao) 'contarEstatisticas': true,
      if (!emEdicao) 'origem': 'mobile',
      if (!emEdicao) 'criadoEm': DateTime.now().toIso8601String(),
      'atualizadoEm': DateTime.now().toIso8601String(),
    };

    final novasMaterias = <Map<String, dynamic>>[];
    final novosTopicos = <Map<String, dynamic>>[];
    final novosSubtopicos = <Map<String, dynamic>>[];

    for (final m in _materiasImportadas) {
      final materiaId =
          'materia_${DateTime.now().microsecondsSinceEpoch}_${novasMaterias.length}_${m.nome.hashCode}';
      novasMaterias.add({
        'id': materiaId,
        'concursoId': concursoId,
        'nome': m.nome,
      });

      for (final t in m.topicos) {
        final topicoId =
            'topico_${DateTime.now().microsecondsSinceEpoch}_${novosTopicos.length}_${t.nome.hashCode}';
        novosTopicos.add({
          'id': topicoId,
          'materiaId': materiaId,
          'nome': t.nome,
          'estudado': false,
        });

        for (final s in t.subtopicos) {
          final subtopicoId =
              'subtopico_${DateTime.now().microsecondsSinceEpoch}_${novosSubtopicos.length}_${s.hashCode}';
          novosSubtopicos.add({
            'id': subtopicoId,
            'topicoId': topicoId,
            'nome': s,
            'estudado': false,
          });
        }
      }
    }

    final prefs = await AppStorage.getInstance();

    final concursosAtuais = _decodificarLista(prefs.getString('ct_concursos'));
    final indiceExistente = concursosAtuais.indexWhere(
      (c) => c['id'].toString() == concursoId,
    );
    if (indiceExistente >= 0) {
      concursosAtuais[indiceExistente] = concursoAtualizado;
    } else {
      concursosAtuais.add(concursoAtualizado);
    }
    await prefs.setString('ct_concursos', jsonEncode(concursosAtuais));

    if (novasMaterias.isNotEmpty) {
      final materiasAtuais = _decodificarLista(prefs.getString('ct_materias'));
      materiasAtuais.addAll(novasMaterias);
      await prefs.setString('ct_materias', jsonEncode(materiasAtuais));
    }
    if (novosTopicos.isNotEmpty) {
      final topicosAtuais = _decodificarLista(prefs.getString('ct_topicos'));
      topicosAtuais.addAll(novosTopicos);
      await prefs.setString('ct_topicos', jsonEncode(topicosAtuais));
    }
    if (novosSubtopicos.isNotEmpty) {
      final subtopicosAtuais = _decodificarLista(
        prefs.getString('ct_subtopicos'),
      );
      subtopicosAtuais.addAll(novosSubtopicos);
      await prefs.setString('ct_subtopicos', jsonEncode(subtopicosAtuais));
    }

    final eventos = EventoConcurso.doJsonIa(
      _eventosJson,
      concursoId: concursoId,
    );
    if (eventos.isNotEmpty) {
      await AgendaService.adicionarEventos(eventos, prefs);
      if (_dataProva == null && !_isPreEdital) {
        final prova = eventos.where((e) => e.tipo == TipoEvento.prova);
        if (prova.isNotEmpty) {
          concursoAtualizado['data_prova'] = prova.first.data.toIso8601String();
          final lista = _decodificarLista(prefs.getString('ct_concursos'));
          final i = lista.indexWhere((c) => c['id'].toString() == concursoId);
          if (i >= 0) {
            lista[i] = concursoAtualizado;
            await prefs.setString('ct_concursos', jsonEncode(lista));
          }
        }
      }
    }

    setState(() => _salvando = false);

    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  List<Map<String, dynamic>> _decodificarLista(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final decodificado = jsonDecode(json);
      if (decodificado is List) {
        return decodificado
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — a
      // pré-visualização de matérias importadas segue sem esses dados.
      logErroTratado('TelaCadastroEdital._decodificarLista', e);
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final emEdicao = widget._emEdicao;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          emEdicao ? 'Editar Edital' : 'Cadastrar Edital',
          style: const TextStyle(fontSize: 18),
        ),
        elevation: 1,
      ),
      body: Stepper(
        currentStep: _passoAtual,
        onStepContinue: () {
          if (_passoAtual < 3) {
            setState(() => _passoAtual += 1);
          } else {
            _salvarEdital();
          }
        },
        onStepCancel: () {
          if (_passoAtual > 0) {
            setState(() => _passoAtual -= 1);
          } else {
            Navigator.pop(context);
          }
        },
        controlsBuilder: (BuildContext context, ControlsDetails details) {
          return Padding(
            padding: const EdgeInsets.only(top: 24.0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ElevatedButton(
                    onPressed: _salvando ? null : details.onStepContinue,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueAccent,
                      foregroundColor: Colors.white,
                    ),
                    child: _salvando
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _passoAtual == 3
                                ? (emEdicao
                                      ? '✓ Salvar Alterações'
                                      : '✓ Salvar e Concluir')
                                : 'Próximo →',
                          ),
                  ),
                ),
                if (_passoAtual > 0) ...[
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _salvando ? null : details.onStepCancel,
                    child: const Text(
                      'Voltar',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
        steps: [
          Step(
            title: const Text('Informações gerais'),
            subtitle: const Text('Nome, logos e banca'),
            isActive: _passoAtual >= 0,
            state: _passoAtual > 0 ? StepState.complete : StepState.indexed,
            content: Column(
              children: [
                TextFormField(
                  controller: _nomeController,
                  decoration: const InputDecoration(
                    labelText: 'Nome da Instituição ou Concurso *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _cargoController,
                  decoration: const InputDecoration(
                    labelText: 'Cargo / Área',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bancaController,
                  decoration: const InputDecoration(
                    labelText: 'Banca organizadora *',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          Step(
            title: const Text('Data da prova'),
            subtitle: const Text('Timer ou modo pré-edital'),
            isActive: _passoAtual >= 1,
            state: _passoAtual > 1 ? StepState.complete : StepState.indexed,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  title: const Text('Modo Pré-Edital'),
                  subtitle: const Text('Ainda não há data definida.'),
                  value: _isPreEdital,
                  activeThumbColor: Colors.blueAccent,
                  onChanged: (val) {
                    setState(() => _isPreEdital = val);
                  },
                ),
                if (!_isPreEdital) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today),
                    label: Text(
                      _dataProva == null
                          ? 'Selecionar Data da Prova *'
                          : 'Data da Prova: ${_dataProva!.toIso8601String().substring(0, 10)}',
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _dataProva ?? DateTime.now(),
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(() => _dataProva = picked);
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          Step(
            title: Text(emEdicao ? 'Adicionar matérias' : 'Importar edital'),
            subtitle: Text(
              emEdicao
                  ? 'Opcional — arquivo ou texto'
                  : 'Arquivo .json ou colar texto',
            ),
            isActive: _passoAtual >= 2,
            state: _passoAtual > 2 ? StepState.complete : StepState.indexed,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: _verPromptDeExtracao,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Ver prompt pronto pra IA'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _escolherArquivoJSON,
                  icon: const Icon(Icons.upload_file),
                  label: Text(
                    _nomeArquivoImportado ??
                        'Escolher arquivo .json do celular',
                  ),
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'ou cole o texto',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _jsonController,
                  maxLines: 6,
                  onChanged: (_) => _processarJSON(),
                  decoration: const InputDecoration(
                    labelText: 'JSON das matérias/tópicos',
                    hintText:
                        '{"materias":[{"nome":"Português","topicos":[{"nome":"Crase","subtopicos":[{"nome":"Casos obrigatórios"}]}]}]}',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                if (_erroImportacao != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _erroImportacao!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ],
                if (_materiasImportadas.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    '${_materiasImportadas.length} matéria(s) • $_totalTopicosImportados tópico(s) • $_totalSubtopicosImportados subtópico(s) encontrados',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._materiasImportadas.map(
                    (m) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${m.nome}${m.topicos.isNotEmpty ? " (${m.topicos.length} tópicos)" : ""}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Step(
            title: const Text('Revisar e salvar'),
            isActive: _passoAtual >= 3,
            content: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.05),
                border: Border.all(
                  color: Colors.blueAccent.withValues(alpha: 0.3),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    emEdicao ? 'Resumo das Alterações' : 'Resumo do Concurso',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Nome: ${_nomeController.text.isEmpty ? "—" : _nomeController.text}',
                  ),
                  Text(
                    'Banca: ${_bancaController.text.isEmpty ? "—" : _bancaController.text}',
                  ),
                  Text(
                    'Status: ${_isPreEdital ? "Pré-Edital" : (_dataProva == null ? "Pós-Edital (Sem data)" : "Data: ${_dataProva!.toIso8601String().substring(0, 10)}")}',
                  ),
                  Text(
                    '${emEdicao ? "Novas matérias" : "Matérias importadas"}: ${_materiasImportadas.length}',
                  ),
                  Text('Tópicos importados: $_totalTopicosImportados'),
                  Text('Subtópicos importados: $_totalSubtopicosImportados'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
