import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../anki/midia_flashcards.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';
import 'ankidroid_gateway.dart';

/// Regras da integração com o AnkiDroid (DOCS/ANKIDROID.md).
///
/// O AnkiDroid é dono do agendamento dos cards dos baralhos marcados
/// `estudarEm: ankidroid`; o app envia os cards e deixa de agendá-los
/// (`estudoExterno`), sem apagar o `srs` que eles tinham.
class AnkiDroidSyncService {
  AnkiDroidSyncService({
    required this.storage,
    AnkiDroidGateway? gateway,
    Future<Uint8List?> Function(String nome)? lerMidia,
  }) : gateway = gateway ?? criarAnkiDroidGateway(),
       _lerMidia = lerMidia ?? _lerMidiaPadrao;

  final AppStorage storage;
  final AnkiDroidGateway gateway;
  final Future<Uint8List?> Function(String nome) _lerMidia;

  static Future<Uint8List?> _lerMidiaPadrao(String nome) async =>
      (await MidiaFlashcards.instancia()).ler(nome);

  /// Envia ao AnkiDroid a mídia usada pelos campos e troca os nomes pelos que
  /// ele devolveu. Mídia ausente fica com o nome original.
  Future<List<String>> _comMidia(
    List<String> campos,
    Map<String, String> enviadas,
  ) async {
    final nomes = {for (final c in campos) ...midiasReferenciadas(c)};
    final trocar = <String, String>{};
    for (final n in nomes) {
      var novo = enviadas[n];
      if (novo == null) {
        final b = await _lerMidia(n);
        if (b == null) continue;
        novo = await gateway.adicionarMidia(n, b);
        if (novo == null) continue;
        enviadas[n] = novo;
      }
      trocar[n] = novo;
    }
    return [for (final c in campos) renomearMidias(c, trocar)];
  }

  static const chaveDecks = 'ct_flashcard_decks';
  static const chaveCards = 'ct_flashcards';
  static const chaveConcursos = 'ct_concursos';
  static const modoApp = 'app';
  static const modoAnkiDroid = 'ankidroid';

  static const nomeTipoNota = 'Cronos Edital';
  static const raizBaralhos = 'Cronos Edital';
  static const campos = ['Frente', 'Verso', 'Extra', 'CronosId'];
  static const templateFrente = '{{Frente}}';
  static const templateVerso =
      '{{FrontSide}}<hr id=answer>{{Verso}}'
      '{{#Extra}}<div class=extra>{{Extra}}</div>{{/Extra}}';
  static const css =
      '.card { font-family: sans-serif; font-size: 20px; text-align: left; '
      'color: black; background-color: white; line-height: 1.4; }\n'
      '.extra { margin-top: 16px; font-size: 16px; color: #555; }\n'
      '.nightMode .extra { color: #bbb; }';

  /// Avisa telas abertas que algo mudou (contagens, vínculos).
  static final ValueNotifier<int> alteracoes = ValueNotifier(0);

  static bool deckNoAnkiDroid(Map deck) => deck['estudarEm'] == modoAnkiDroid;

  // ------------------------------------------------------------ leitura

  List<Map<String, dynamic>> _lista(String chave) {
    final raw = storage.getString(chave);
    if (raw == null || raw.isEmpty) return [];
    try {
      final d = jsonDecode(raw);
      return d is List
          ? d.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : [];
    } catch (e) {
      logErroTratado('AnkiDroidSyncService._lista[$chave]', e);
      return [];
    }
  }

  Future<void> _gravar(String chave, List<Map<String, dynamic>> l) =>
      storage.setString(chave, jsonEncode(l));

  /// Ids do baralho e de todos os subbaralhos.
  static Set<String> idsComDescendentes(
    List<Map<String, dynamic>> decks,
    String deckId,
  ) {
    final ids = <String>{deckId};
    var mudou = true;
    while (mudou) {
      mudou = false;
      for (final d in decks) {
        final pai = d['parentId']?.toString();
        final id = d['id'].toString();
        if (pai != null && ids.contains(pai) && ids.add(id)) mudou = true;
      }
    }
    return ids;
  }

  /// Nome do baralho no AnkiDroid: `Cronos Edital::<concurso>::<caminho>`.
  static String nomeBaralhoAnki(
    List<Map<String, dynamic>> decks,
    Map<String, dynamic> deck,
    String? nomeConcurso,
  ) {
    final porId = {for (final d in decks) d['id'].toString(): d};
    final caminho = <String>[];
    Map<String, dynamic>? atual = deck;
    final vistos = <String>{};
    while (atual != null && vistos.add(atual['id'].toString())) {
      caminho.insert(0, _limparNome(atual['nome'] ?? atual['name']));
      final pai = atual['parentId']?.toString();
      atual = pai == null ? null : porId[pai];
    }
    final concurso = _limparNome(nomeConcurso ?? 'Concurso');
    return [raizBaralhos, concurso, ...caminho].join('::');
  }

  static String _limparNome(Object? n) {
    final s = (n ?? '').toString().replaceAll('::', ':').trim();
    return s.isEmpty ? 'Baralho' : s;
  }

  // ------------------------------------------------------- formatação

  static final _tagHtml = RegExp(r'<\s*/?\s*[a-zA-Z][^>]*>');

  /// Texto do app → campo do Anki (HTML). HTML existente é mantido.
  static String paraCampo(Object? texto) {
    final s = (texto ?? '').toString();
    if (s.isEmpty) return '';
    if (_tagHtml.hasMatch(s)) return s;
    return const HtmlEscape(
      HtmlEscapeMode.element,
    ).convert(s).replaceAll('\r\n', '\n').replaceAll('\n', '<br>');
  }

  /// Campos [Frente, Verso, Extra, CronosId] de um card do app.
  static List<String> camposDoCard(Map card) {
    final id = card['id'].toString();
    if ((card['type'] ?? 'flip') == 'quiz') {
      final opcoes = (card['options'] as List? ?? const []).map((e) => '$e');
      const letras = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
      final lista = <String>[];
      var i = 0;
      for (final o in opcoes) {
        lista.add('${i < letras.length ? letras[i] : i + 1}) ${paraCampo(o)}');
        i++;
      }
      final frente = [
        paraCampo(card['front']),
        if (lista.isNotEmpty) lista.join('<br>'),
      ].join('<br><br>');
      final resposta = (card['answer'] ?? '').toString();
      final idx = letras.indexOf(resposta.toUpperCase());
      final textoResp = idx >= 0 && idx < opcoes.length
          ? '$resposta) ${paraCampo(opcoes.elementAt(idx))}'
          : paraCampo(resposta);
      return [frente, textoResp, paraCampo(card['explanation']), id];
    }
    return [
      paraCampo(card['front']),
      paraCampo(card['back']),
      paraCampo(card['explanation']),
      id,
    ];
  }

  /// Busca do Anki pela nota de um card (escapa curingas `_` e `*`).
  static String consultaPorId(String id) {
    final v = id
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '')
        .replaceAll('_', r'\_')
        .replaceAll('*', r'\*')
        .replaceAll(':', r'\:');
    return '"CronosId:$v"';
  }

  static List<String> tagsDoCard(Map card) {
    final origem = (card['origem'] ?? 'manual').toString().replaceAll(
      RegExp(r'\s+'),
      '_',
    );
    final proprias = [
      for (final t in (card['tags'] as List? ?? const []))
        '$t'.trim().replaceAll(RegExp(r'\s+'), '_'),
    ].where((t) => t.isNotEmpty);
    return {'cronos_edital', 'cronos::$origem', ...proprias}.toList();
  }

  // ----------------------------------------------------------- status

  Future<AnkiDroidStatus> status() async {
    try {
      return await gateway.status();
    } catch (e) {
      logErroTratado('AnkiDroidSyncService.status', e);
      return AnkiDroidStatus.indisponivel;
    }
  }

  // ---------------------------------------------------- troca de modo

  /// Passa o baralho (e subbaralhos) para o AnkiDroid e envia os cards.
  /// Retorna o resultado do envio. Lança [AnkiDroidException] se o AnkiDroid
  /// não estiver pronto.
  Future<ResultadoEnvio> moverParaAnkiDroid(String deckId) async {
    var st = await gateway.status();
    if (!st.suportado || !st.instalado) {
      throw AnkiDroidException('not_installed', 'AnkiDroid não instalado');
    }
    if (!st.permissao) {
      final ok = await gateway.pedirPermissao();
      if (!ok) {
        throw AnkiDroidException('permission', 'Permissão negada');
      }
      st = await gateway.status();
    }
    final decks = _lista(chaveDecks);
    final ids = idsComDescendentes(decks, deckId);
    for (final d in decks) {
      if (ids.contains(d['id'].toString())) d['estudarEm'] = modoAnkiDroid;
    }
    await _gravar(chaveDecks, decks);
    final cards = _lista(chaveCards);
    for (final c in cards) {
      if (ids.contains(c['deckId']?.toString())) {
        c['estudoExterno'] = modoAnkiDroid;
      }
    }
    await _gravar(chaveCards, cards);
    final r = await sincronizar();
    alteracoes.value++;
    return r;
  }

  /// Volta o baralho (e subbaralhos) para o agendamento do app. Nada é
  /// apagado no AnkiDroid; os vínculos ficam para não duplicar depois.
  Future<int> voltarParaApp(String deckId) async {
    final decks = _lista(chaveDecks);
    final ids = idsComDescendentes(decks, deckId);
    for (final d in decks) {
      if (ids.contains(d['id'].toString())) d['estudarEm'] = modoApp;
    }
    await _gravar(chaveDecks, decks);
    final cards = _lista(chaveCards);
    var n = 0;
    for (final c in cards) {
      if (ids.contains(c['deckId']?.toString()) &&
          c.remove('estudoExterno') != null) {
        n++;
      }
    }
    await _gravar(chaveCards, cards);
    alteracoes.value++;
    return n;
  }

  // ---------------------------------------------------- sincronização

  Future<ResultadoEnvio>? _emAndamento;

  /// Envia ao AnkiDroid os cards pendentes de todos os baralhos marcados.
  /// Seguro para chamar várias vezes (uma execução por vez; idempotente).
  Future<ResultadoEnvio> sincronizar() {
    return _emAndamento ??= _sincronizar().whenComplete(
      () => _emAndamento = null,
    );
  }

  /// Versão "dispare e esqueça" para depois de criar cards.
  void sincronizarEmSegundoPlano() {
    unawaited(
      sincronizar().catchError((Object e) {
        logErroTratado('AnkiDroidSyncService.sincronizarEmSegundoPlano', e);
        return const ResultadoEnvio();
      }),
    );
  }

  Future<ResultadoEnvio> _sincronizar() async {
    final decks = _lista(chaveDecks);
    final alvo = decks.where(deckNoAnkiDroid).toList();
    if (alvo.isEmpty) return const ResultadoEnvio();
    final st = await status();
    if (!st.pronto) {
      return ResultadoEnvio(pendentes: _contarPendentes(alvo), semAcesso: true);
    }
    final concursos = {
      for (final c in _lista(chaveConcursos))
        c['id'].toString(): (c['nome'] ?? c['name'] ?? '').toString(),
    };
    final modelId = await gateway.garantirTipoDeNota(
      nome: nomeTipoNota,
      campos: campos,
      frente: templateFrente,
      verso: templateVerso,
      css: css,
    );
    final cards = _lista(chaveCards);
    var enviados = 0, vinculados = 0, falhas = 0;
    final porDeck = <String, int>{};
    var mudouDecks = false;
    for (final d in alvo) {
      var ankiDeck = (d['ankidroidDeckId'] as num?)?.toInt();
      if (ankiDeck == null || !await gateway.baralhoExiste(ankiDeck)) {
        ankiDeck = await gateway.garantirBaralho(
          nomeBaralhoAnki(decks, d, concursos[d['concursoId']?.toString()]),
        );
        d['ankidroidDeckId'] = ankiDeck;
        mudouDecks = true;
      }
      porDeck[d['id'].toString()] = ankiDeck;
    }
    if (mudouDecks) await _gravar(chaveDecks, decks);

    var desdeGravacao = 0;
    final midiasEnviadas = <String, String>{};
    for (final c in cards) {
      final deckAnki = porDeck[c['deckId']?.toString()];
      if (deckAnki == null) continue;
      c['estudoExterno'] = modoAnkiDroid;
      final vinc = c['ankidroid'];
      if (vinc is Map && vinc['noteId'] != null) {
        final noteId = (vinc['noteId'] as num).toInt();
        if (await gateway.notaExiste(noteId)) {
          if ((vinc['deckId'] as num?)?.toInt() != deckAnki) {
            await gateway.moverNota(noteId, deckAnki);
            c['ankidroid'] = {...vinc, 'deckId': deckAnki};
          }
          continue;
        }
        // Nota apagada no AnkiDroid: reenvia.
      }
      try {
        final id = c['id'].toString();
        final existentes = await gateway.buscarNotas(consultaPorId(id));
        int noteId;
        if (existentes.isNotEmpty) {
          noteId = existentes.first;
          await gateway.moverNota(noteId, deckAnki);
          vinculados++;
        } else {
          noteId = await gateway.adicionarNota(
            modelId: modelId,
            deckId: deckAnki,
            campos: await _comMidia(camposDoCard(c), midiasEnviadas),
            tags: tagsDoCard(c),
          );
          enviados++;
        }
        c['ankidroid'] = {
          'noteId': noteId,
          'deckId': deckAnki,
          'enviadoEm': DateTime.now().toIso8601String(),
        };
        // Grava aos poucos: uma falha no meio não perde o que já foi enviado.
        if (++desdeGravacao >= 20) {
          await _gravar(chaveCards, cards);
          desdeGravacao = 0;
        }
      } on AnkiDroidException catch (e) {
        falhas++;
        logErroTratado('AnkiDroidSyncService.enviar', e);
        if (e.semPermissao) break;
      }
    }
    await _gravar(chaveCards, cards);
    alteracoes.value++;
    return ResultadoEnvio(
      enviados: enviados,
      vinculados: vinculados,
      falhas: falhas,
      pendentes: _contarPendentes(alvo, cards),
    );
  }

  int _contarPendentes(
    List<Map<String, dynamic>> decksAlvo, [
    List<Map<String, dynamic>>? cards,
  ]) {
    final ids = {for (final d in decksAlvo) d['id'].toString()};
    return (cards ?? _lista(chaveCards))
        .where(
          (c) =>
              ids.contains(c['deckId']?.toString()) &&
              !(c['ankidroid'] is Map && c['ankidroid']['noteId'] != null),
        )
        .length;
  }

  /// Contagens do AnkiDroid por baralho do app (id do app → contagem).
  Future<Map<String, AnkiDroidContagem>> contagens(
    List<Map<String, dynamic>> decks,
  ) async {
    final mapa = <int, String>{
      for (final d in decks)
        if (deckNoAnkiDroid(d) && d['ankidroidDeckId'] is num)
          (d['ankidroidDeckId'] as num).toInt(): d['id'].toString(),
    };
    if (mapa.isEmpty) return const {};
    try {
      final st = await status();
      if (!st.pronto) return const {};
      final c = await gateway.contagens(mapa.keys.toList());
      return {
        for (final e in c.entries)
          if (mapa[e.key] != null) mapa[e.key]!: e.value,
      };
    } catch (e) {
      logErroTratado('AnkiDroidSyncService.contagens', e);
      return const {};
    }
  }
}

class ResultadoEnvio {
  const ResultadoEnvio({
    this.enviados = 0,
    this.vinculados = 0,
    this.falhas = 0,
    this.pendentes = 0,
    this.semAcesso = false,
  });

  final int enviados;

  /// Notas que já existiam no AnkiDroid (mesmo CronosId) e só foram ligadas.
  final int vinculados;
  final int falhas;
  final int pendentes;

  /// AnkiDroid ausente ou sem permissão: nada foi enviado.
  final bool semAcesso;

  String get resumo {
    if (semAcesso) {
      return pendentes == 0
          ? 'AnkiDroid indisponível.'
          : '$pendentes card(s) aguardando o AnkiDroid.';
    }
    final partes = <String>[
      if (enviados > 0) '$enviados card(s) enviados ao AnkiDroid',
      if (vinculados > 0) '$vinculados já estavam lá',
      if (falhas > 0) '$falhas com erro (tentaremos de novo)',
    ];
    return partes.isEmpty
        ? 'Tudo em dia com o AnkiDroid.'
        : '${partes.join(', ')}.';
  }
}
