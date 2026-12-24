import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Situação do AnkiDroid no aparelho.
class AnkiDroidStatus {
  const AnkiDroidStatus({
    required this.suportado,
    required this.instalado,
    required this.permissao,
  });

  /// A plataforma tem integração (só Android).
  final bool suportado;
  final bool instalado;
  final bool permissao;

  bool get pronto => suportado && instalado && permissao;

  static const indisponivel = AnkiDroidStatus(
    suportado: false,
    instalado: false,
    permissao: false,
  );
}

/// Próximo card que o AnkiDroid quer revisar num baralho.
class AnkiDroidCardRevisao {
  const AnkiDroidCardRevisao({
    required this.noteId,
    required this.ord,
    required this.botoes,
    required this.intervalos,
    required this.pergunta,
    required this.resposta,
  });

  final int noteId;
  final int ord;
  final int botoes;

  /// Texto do próximo intervalo de cada botão (Errei, Difícil, Bom, Fácil).
  final List<String> intervalos;

  /// HTML renderizado pelo AnkiDroid.
  final String pergunta;
  final String resposta;
}

/// Contagens de um baralho no AnkiDroid.
class AnkiDroidContagem {
  const AnkiDroidContagem(this.aprendendo, this.revisao, this.novos);
  final int aprendendo;
  final int revisao;
  final int novos;
  int get total => aprendendo + revisao + novos;
}

/// Erro vindo do AnkiDroid (permissão retirada, provider desligado, etc.).
class AnkiDroidException implements Exception {
  AnkiDroidException(this.codigo, this.mensagem);
  final String codigo;
  final String mensagem;
  bool get semPermissao => codigo == 'permission';
  @override
  String toString() => 'AnkiDroidException($codigo): $mensagem';
}

/// Operações do provider do AnkiDroid usadas pelo app. Implementações:
/// [AnkiDroidCanal] (Android) e [AnkiDroidIndisponivel] (demais plataformas);
/// os testes usam um falso em memória.
abstract interface class AnkiDroidGateway {
  Future<AnkiDroidStatus> status();
  Future<bool> pedirPermissao();
  Future<bool> abrirAnkiDroid();
  Future<int> garantirTipoDeNota({
    required String nome,
    required List<String> campos,
    required String frente,
    required String verso,
    String? css,
  });
  Future<int> garantirBaralho(String nome);
  Future<bool> baralhoExiste(int deckId);
  Future<List<int>> buscarNotas(String consulta);
  Future<bool> notaExiste(int noteId);
  Future<int> adicionarNota({
    required int modelId,
    required int deckId,
    required List<String> campos,
    required List<String> tags,
  });
  Future<void> moverNota(int noteId, int deckId);

  /// Copia um arquivo de mídia para o AnkiDroid; devolve o nome que ele deu.
  Future<String?> adicionarMidia(String nome, Uint8List bytes);
  Future<Map<int, AnkiDroidContagem>> contagens(List<int> deckIds);
  Future<AnkiDroidCardRevisao?> proximoCard(int deckId);
  Future<bool> responder(int noteId, int ord, int ease, Duration tempo);
  Future<bool> enterrar(int noteId, int ord);
  Future<bool> suspender(int noteId, int ord);

  /// Todos os baralhos do AnkiDroid: (id, nome completo).
  Future<List<(int, String)>> listarBaralhos();

  /// Tipos de nota, notas e cards de um baralho (com subbaralhos).
  Future<Map<Object?, Object?>> lerBaralho(int deckId);
}

AnkiDroidGateway criarAnkiDroidGateway({TargetPlatform? plataforma}) {
  if (kIsWeb) return const AnkiDroidIndisponivel();
  final alvo = plataforma ?? defaultTargetPlatform;
  if (alvo == TargetPlatform.android) return const AnkiDroidCanal();
  return const AnkiDroidIndisponivel();
}

class AnkiDroidCanal implements AnkiDroidGateway {
  const AnkiDroidCanal({MethodChannel canal = _canal}) : _c = canal;
  static const _canal = MethodChannel('com.cronosedital.app/ankidroid');
  final MethodChannel _c;

  Future<T?> _call<T>(String m, [Map<String, Object?>? args]) async {
    try {
      return await _c.invokeMethod<T>(m, args);
    } on PlatformException catch (e) {
      throw AnkiDroidException(e.code, e.message ?? e.code);
    } on MissingPluginException {
      throw AnkiDroidException('unavailable', 'Integração indisponível');
    }
  }

  @override
  Future<AnkiDroidStatus> status() async {
    final m = await _call<Map>('status') ?? const {};
    return AnkiDroidStatus(
      suportado: true,
      instalado: m['installed'] == true,
      permissao: m['permission'] == true,
    );
  }

  @override
  Future<bool> pedirPermissao() async =>
      await _call<bool>('requestPermission') ?? false;

  @override
  Future<bool> abrirAnkiDroid() async =>
      await _call<bool>('openAnkiDroid') ?? false;

  @override
  Future<int> garantirTipoDeNota({
    required String nome,
    required List<String> campos,
    required String frente,
    required String verso,
    String? css,
  }) async => (await _call<num>('ensureNoteType', {
    'name': nome,
    'fields': campos,
    'qfmt': frente,
    'afmt': verso,
    'css': css,
  }))!.toInt();

  @override
  Future<int> garantirBaralho(String nome) async =>
      (await _call<num>('ensureDeck', {'name': nome}))!.toInt();

  @override
  Future<bool> baralhoExiste(int deckId) async =>
      await _call<bool>('deckExists', {'deckId': deckId}) ?? false;

  @override
  Future<List<int>> buscarNotas(String consulta) async {
    final l = await _call<List>('findNotes', {'query': consulta}) ?? const [];
    return [for (final v in l) (v as num).toInt()];
  }

  @override
  Future<bool> notaExiste(int noteId) async =>
      await _call<bool>('noteExists', {'noteId': noteId}) ?? false;

  @override
  Future<int> adicionarNota({
    required int modelId,
    required int deckId,
    required List<String> campos,
    required List<String> tags,
  }) async => (await _call<num>('addNote', {
    'modelId': modelId,
    'deckId': deckId,
    'fields': campos,
    'tags': tags,
  }))!.toInt();

  @override
  Future<void> moverNota(int noteId, int deckId) =>
      _call<int>('moveNoteToDeck', {'noteId': noteId, 'deckId': deckId});

  @override
  Future<String?> adicionarMidia(String nome, Uint8List bytes) =>
      _call<String>('addMedia', {'name': nome, 'bytes': bytes});

  @override
  Future<List<(int, String)>> listarBaralhos() async {
    final l = await _call<List>('listDecks') ?? const [];
    return [
      for (final d in l.whereType<Map>())
        ((d['id'] as num).toInt(), '${d['name'] ?? ''}'),
    ];
  }

  @override
  Future<Map<Object?, Object?>> lerBaralho(int deckId) async =>
      await _call<Map>('readDeck', {'deckId': deckId}) ?? const {};

  @override
  Future<Map<int, AnkiDroidContagem>> contagens(List<int> deckIds) async {
    if (deckIds.isEmpty) return const {};
    final m = await _call<Map>('deckCounts', {'deckIds': deckIds}) ?? const {};
    return {
      for (final e in m.entries)
        int.parse(e.key.toString()): () {
          final l = (e.value as List).map((v) => (v as num).toInt()).toList();
          return AnkiDroidContagem(l[0], l[1], l[2]);
        }(),
    };
  }

  @override
  Future<AnkiDroidCardRevisao?> proximoCard(int deckId) async {
    final m = await _call<Map>('nextCard', {'deckId': deckId});
    if (m == null) return null;
    return AnkiDroidCardRevisao(
      noteId: (m['noteId'] as num).toInt(),
      ord: (m['ord'] as num).toInt(),
      botoes: (m['buttonCount'] as num?)?.toInt() ?? 4,
      intervalos: [
        for (final v in (m['nextReviewTimes'] as List? ?? const [])) '$v',
      ],
      pergunta: (m['question'] ?? '').toString(),
      resposta: (m['answer'] ?? '').toString(),
    );
  }

  @override
  Future<bool> responder(int noteId, int ord, int ease, Duration tempo) async =>
      await _call<bool>('answerCard', {
        'noteId': noteId,
        'ord': ord,
        'ease': ease,
        'timeTaken': tempo.inMilliseconds,
      }) ??
      false;

  @override
  Future<bool> enterrar(int noteId, int ord) async =>
      await _call<bool>('buryCard', {'noteId': noteId, 'ord': ord}) ?? false;

  @override
  Future<bool> suspender(int noteId, int ord) async =>
      await _call<bool>('suspendCard', {'noteId': noteId, 'ord': ord}) ?? false;
}

/// Web, desktop e testes sem AnkiDroid.
class AnkiDroidIndisponivel implements AnkiDroidGateway {
  const AnkiDroidIndisponivel();
  Never _nao() =>
      throw AnkiDroidException('unavailable', 'AnkiDroid só existe no Android');
  @override
  Future<AnkiDroidStatus> status() async => AnkiDroidStatus.indisponivel;
  @override
  Future<bool> pedirPermissao() async => false;
  @override
  Future<bool> abrirAnkiDroid() async => false;
  @override
  Future<int> garantirTipoDeNota({
    required String nome,
    required List<String> campos,
    required String frente,
    required String verso,
    String? css,
  }) async => _nao();
  @override
  Future<int> garantirBaralho(String nome) async => _nao();
  @override
  Future<bool> baralhoExiste(int deckId) async => false;
  @override
  Future<List<int>> buscarNotas(String consulta) async => const [];
  @override
  Future<bool> notaExiste(int noteId) async => false;
  @override
  Future<int> adicionarNota({
    required int modelId,
    required int deckId,
    required List<String> campos,
    required List<String> tags,
  }) async => _nao();
  @override
  Future<void> moverNota(int noteId, int deckId) async => _nao();
  @override
  Future<String?> adicionarMidia(String nome, Uint8List bytes) async => null;
  @override
  Future<List<(int, String)>> listarBaralhos() async => _nao();
  @override
  Future<Map<Object?, Object?>> lerBaralho(int deckId) async => _nao();
  @override
  Future<Map<int, AnkiDroidContagem>> contagens(List<int> deckIds) async =>
      const {};
  @override
  Future<AnkiDroidCardRevisao?> proximoCard(int deckId) async => null;
  @override
  Future<bool> responder(int noteId, int ord, int ease, Duration tempo) async =>
      false;
  @override
  Future<bool> enterrar(int noteId, int ord) async => false;
  @override
  Future<bool> suspender(int noteId, int ord) async => false;
}
