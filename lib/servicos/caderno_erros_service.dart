import 'dart:convert';

import '../agenda/evento_concurso.dart' show chaveDia, parseDia;
import '../ankidroid/ankidroid_sync_service.dart';
import '../db/app_storage.dart';
import '../flashcards_srs.dart' as srs;
import '../log_utils.dart';
import '../modelos/questao.dart';
import '../srs/fsrs.dart';
import '../srs/srs_config.dart';

/// Motivo do erro, informado pelo aluno (opcional).
enum MotivoErro {
  conteudo('conteudo', 'Não sabia o conteúdo'),
  atencao('atencao', 'Falta de atenção'),
  interpretacao('interpretacao', 'Interpretação'),
  chute('chute', 'Chute'),
  tempo('tempo', 'Falta de tempo');

  const MotivoErro(this.id, this.rotulo);
  final String id;
  final String rotulo;

  static MotivoErro? fromId(Object? id) {
    for (final m in MotivoErro.values) {
      if (m.id == id) return m;
    }
    return null;
  }
}

/// Uma questão errada no caderno de erros (issue #76).
///
/// Guarda um retrato da questão (enunciado, alternativas e gabarito) para
/// continuar revisável mesmo se a questão for editada/apagada no banco, e
/// o estado FSRS da revisão (`srs.fsrs`).
class ItemCadernoErros {
  ItemCadernoErros(this.dados);

  final Map<String, dynamic> dados;

  String get id => dados['id'].toString();
  String get concursoId => (dados['concursoId'] ?? '').toString();
  String get questaoId => (dados['questaoId'] ?? '').toString();
  String get materia => (dados['materia'] ?? '').toString();
  String get materiaId => (dados['materiaId'] ?? '').toString();
  String get topico => (dados['topico'] ?? '').toString();
  String get banca => (dados['banca'] ?? '').toString();
  String get enunciado => (dados['enunciado'] ?? '').toString();
  List<String> get alternativas => (dados['alternativas'] is List)
      ? (dados['alternativas'] as List).map((e) => e.toString()).toList()
      : const [];
  int get gabarito => (dados['gabarito'] as num?)?.toInt() ?? 0;
  int? get respostaDada => (dados['respostaDada'] as num?)?.toInt();
  int get erros => (dados['erros'] as num?)?.toInt() ?? 1;
  int get acertosSeguidos => (dados['acertosSeguidos'] as num?)?.toInt() ?? 0;
  MotivoErro? get motivo => MotivoErro.fromId(dados['motivo']);
  bool get arquivado => dados['arquivado'] == true;
  DateTime? get proximaRevisao => parseDia(dados['proximaRevisao']);
  String? get flashcardId => dados['flashcardId']?.toString();

  bool vencido(DateTime hoje) {
    final p = proximaRevisao;
    if (arquivado || p == null) return false;
    return !p.isAfter(DateTime(hoje.year, hoje.month, hoje.day));
  }
}

/// Acertos seguidos que arquivam automaticamente um item.
const int acertosParaArquivar = 3;

class CadernoErrosService {
  CadernoErrosService({this._storage, this._config});

  static const colecao = 'ct_caderno_erros';
  static const _limiteTexto = 5000;

  final AppStorage? _storage;
  final SrsConfig? _config;

  Future<AppStorage> get _s async => _storage ?? AppStorage.getInstance();
  SrsConfig get _cfg => _config ?? SrsConfig.atual.value;

  Future<List<Map<String, dynamic>>> _ler() async {
    try {
      return (await (await _s).lerListaJsonProtegida(
        colecao,
        origem: 'caderno_erros',
      )).whereType<Map>().map(Map<String, dynamic>.from).toList();
    } catch (e) {
      logErroTratado('CadernoErrosService._ler', e);
      rethrow;
    }
  }

  Future<void> _gravar(List<Map<String, dynamic>> itens) async =>
      (await _s).setString(colecao, jsonEncode(itens));

  Future<List<ItemCadernoErros>> listar({String? concursoId}) async {
    final todos = await _ler();
    return [
      for (final d in todos)
        if (concursoId == null || d['concursoId']?.toString() == concursoId)
          ItemCadernoErros(d),
    ];
  }

  static String idPara(String concursoId, String questaoId) =>
      'erro_${concursoId}_$questaoId';

  /// Registra o resultado de questões respondidas (ex.: simulado).
  ///
  /// Erros (ou em branco) entram no caderno — ou somam mais um erro e voltam
  /// para revisão hoje. Acertos em questões que já estão no caderno contam
  /// como revisão bem-sucedida.
  Future<int> registrarResultados({
    required String concursoId,
    required List<
      ({Questao questao, String materiaId, int? resposta, String banca})
    >
    respostas,
    String origem = 'simulado',
    DateTime? agora,
  }) async {
    final now = agora ?? DateTime.now();
    final itens = await _ler();
    final porId = {for (final d in itens) d['id'].toString(): d};
    var novosErros = 0;
    for (final r in respostas) {
      final id = idPara(concursoId, r.questao.id);
      final existente = porId[id];
      final acertou = r.resposta == r.questao.gabarito;
      if (acertou) {
        if (existente != null) {
          _aplicarRevisao(existente, acertou: true, agora: now);
        }
        continue;
      }
      novosErros++;
      if (existente != null) {
        existente['erros'] = ((existente['erros'] as num?)?.toInt() ?? 1) + 1;
        existente['respostaDada'] = r.resposta;
        existente['arquivado'] = false;
        _aplicarRevisao(existente, acertou: false, agora: now);
        continue;
      }
      final q = r.questao;
      final novo = <String, dynamic>{
        'id': id,
        'concursoId': concursoId,
        'questaoId': q.id,
        'materiaId': r.materiaId,
        'materia': q.materia,
        'topico': q.topico,
        'banca': r.banca.isNotEmpty ? r.banca : q.banca,
        'ano': q.ano,
        'enunciado': _cortar(q.enunciado),
        'alternativas': [for (final a in q.alternativas.take(10)) _cortar(a)],
        'gabarito': q.gabarito,
        'comentario': _cortar(q.comentario),
        'respostaDada': r.resposta,
        'erros': 1,
        'acertosSeguidos': 0,
        'origem': origem,
        'createdAt': now.toIso8601String(),
        'arquivado': false,
      };
      _aplicarRevisao(novo, acertou: false, agora: now);
      itens.add(novo);
      porId[id] = novo;
    }
    await _gravar(itens);
    return novosErros;
  }

  static String _cortar(String s) =>
      s.length > _limiteTexto ? s.substring(0, _limiteTexto) : s;

  /// Agenda a próxima revisão com o FSRS (errou = Again, acertou = Good).
  void _aplicarRevisao(
    Map<String, dynamic> item, {
    required bool acertou,
    required DateTime agora,
  }) {
    final atual = item['srs'] is Map
        ? Map<String, dynamic>.from(item['srs'] as Map)
        : srs.initSrs();
    final novo = srs.reviewSrs(
      {'srs': atual},
      acertou ? 'good' : 'again',
      algoritmo: AlgoritmoSrs.fsrs,
      config: _cfg,
      agora: agora,
    );
    item['srs'] = novo;
    // Errou: revisa de novo amanhã (não minutos depois, como num card).
    final fs = FsrsCard.fromJson(novo['fsrs']);
    var proxima = parseDia(novo['nextReview']) ?? agora;
    final amanha = DateTime(agora.year, agora.month, agora.day + 1);
    if (!acertou || fs?.state != FsrsState.review) {
      if (proxima.isBefore(amanha)) proxima = amanha;
    }
    item['proximaRevisao'] = chaveDia(proxima);
    item['ultimaRevisaoEm'] = agora.toIso8601String();
    if (acertou) {
      final seguidos = ((item['acertosSeguidos'] as num?)?.toInt() ?? 0) + 1;
      item['acertosSeguidos'] = seguidos;
      if (seguidos >= acertosParaArquivar) item['arquivado'] = true;
    } else {
      item['acertosSeguidos'] = 0;
      item['ultimoErroEm'] = agora.toIso8601String();
    }
  }

  Future<void> revisar(
    String id, {
    required bool acertou,
    int? resposta,
    DateTime? agora,
  }) async {
    final itens = await _ler();
    final item = itens.firstWhere(
      (d) => d['id'].toString() == id,
      orElse: () => throw StateError('Item $id não encontrado'),
    );
    if (!acertou) {
      item['erros'] = ((item['erros'] as num?)?.toInt() ?? 1) + 1;
      item['respostaDada'] = resposta;
    }
    _aplicarRevisao(item, acertou: acertou, agora: agora ?? DateTime.now());
    await _gravar(itens);
  }

  Future<void> atualizar(
    String id, {
    MotivoErro? motivo,
    bool limparMotivo = false,
    bool? arquivado,
  }) async {
    final itens = await _ler();
    for (final d in itens) {
      if (d['id'].toString() != id) continue;
      if (limparMotivo) {
        d.remove('motivo');
      } else if (motivo != null) {
        d['motivo'] = motivo.id;
      }
      if (arquivado != null) {
        d['arquivado'] = arquivado;
        if (!arquivado) {
          d['acertosSeguidos'] = 0;
          d['proximaRevisao'] = chaveDia(DateTime.now());
        }
      }
    }
    await _gravar(itens);
  }

  Future<void> remover(String id) async {
    final itens = await _ler();
    itens.removeWhere((d) => d['id'].toString() == id);
    await _gravar(itens);
  }

  /// Converte o item num flashcard de múltipla escolha (baralho "Caderno de
  /// erros" do concurso, criado se preciso). Retorna o id do card.
  Future<String> virarFlashcard(String id, {DateTime? agora}) async {
    final now = agora ?? DateTime.now();
    final s = await _s;
    final itens = await _ler();
    final dados = itens.firstWhere((d) => d['id'].toString() == id);
    final item = ItemCadernoErros(dados);
    if (item.flashcardId != null) return item.flashcardId!;

    List<Map<String, dynamic>> lerLista(String chave) {
      final raw = s.getString(chave);
      if (raw == null || raw.isEmpty) return [];
      final d = jsonDecode(raw);
      return d is List
          ? d.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : [];
    }

    final decks = lerLista('ct_flashcard_decks');
    final deck = decks.where(
      (d) =>
          d['concursoId']?.toString() == item.concursoId &&
          d['origem'] == 'caderno_erros',
    );
    String deckId;
    var deckNoAnki = false;
    if (deck.isEmpty) {
      deckId = 'deck_erros_${item.concursoId}';
      decks.add({
        'id': deckId,
        'concursoId': item.concursoId,
        'nome': 'Caderno de erros',
        'parentId': null,
        'order': decks.length,
        'origem': 'caderno_erros',
      });
      await s.setString('ct_flashcard_decks', jsonEncode(decks));
    } else {
      deckId = deck.first['id'].toString();
      deckNoAnki = AnkiDroidSyncService.deckNoAnkiDroid(deck.first);
    }

    const letras = ['A', 'B', 'C', 'D', 'E', 'F'];
    final alternativas = item.alternativas.take(letras.length).toList();
    final cardId = 'card_erro_${now.microsecondsSinceEpoch}';
    final card = <String, dynamic>{
      'id': cardId,
      'concursoId': item.concursoId,
      'deckId': deckId,
      'createdAt': now.toIso8601String(),
      'srs': srs.initSrs(),
      'origem': 'caderno_erros',
      'cadernoErroId': item.id,
      // Baralho estudado no AnkiDroid: o card vai para a fila de envio.
      if (deckNoAnki) 'estudoExterno': AnkiDroidSyncService.modoAnkiDroid,
    };
    final cabecalho = [
      if (item.banca.isNotEmpty) item.banca,
      if (item.materia.isNotEmpty) item.materia,
    ].join(' · ');
    final frente = cabecalho.isEmpty
        ? item.enunciado
        : '[$cabecalho]\n${item.enunciado}';
    if (alternativas.length >= 2 && item.gabarito < alternativas.length) {
      card['type'] = 'quiz';
      card['front'] = frente;
      card['options'] = alternativas;
      card['answer'] = letras[item.gabarito];
      final coment = (dados['comentario'] ?? '').toString();
      if (coment.isNotEmpty) card['explanation'] = coment;
    } else {
      card['type'] = 'flip';
      card['front'] = frente;
      card['back'] = item.alternativas.isEmpty
          ? (dados['comentario'] ?? '').toString()
          : item.alternativas[item.gabarito.clamp(
              0,
              item.alternativas.length - 1,
            )];
    }
    final cards = lerLista('ct_flashcards')..add(card);
    await s.setString('ct_flashcards', jsonEncode(cards));
    dados['flashcardId'] = cardId;
    await _gravar(itens);
    if (deckNoAnki) {
      AnkiDroidSyncService(storage: s).sincronizarEmSegundoPlano();
    }
    return cardId;
  }
}
