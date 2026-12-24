import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/ankidroid/ankidroid_gateway.dart';
import 'package:tracker_editais/ankidroid/ankidroid_sync_service.dart';
import 'package:tracker_editais/db/app_storage.dart';
import 'package:tracker_editais/flashcards_srs.dart' as srs;
import 'package:tracker_editais/srs/revlog.dart';

/// AnkiDroid em memória: imita o provider (ids, baralhos, busca por CronosId).
class FakeAnkiDroid implements AnkiDroidGateway {
  bool instalado = true;
  bool permissao = true;
  bool concedePermissao = true;
  int pedidosPermissao = 0;
  int _seq = 1000;
  final modelos = <int, (String, List<String>)>{};
  final baralhos = <int, String>{};
  final notas =
      <
        int,
        ({int modelId, int deckId, List<String> campos, List<String> tags})
      >{};
  int? falharNaNota; // índice da chamada de adicionarNota que falha
  int chamadasAdicionar = 0;
  final respostas = <(int, int, int)>[];

  @override
  Future<AnkiDroidStatus> status() async => AnkiDroidStatus(
    suportado: true,
    instalado: instalado,
    permissao: instalado && permissao,
  );
  @override
  Future<bool> pedirPermissao() async {
    pedidosPermissao++;
    if (concedePermissao) permissao = true;
    return concedePermissao;
  }

  @override
  Future<bool> abrirAnkiDroid() async => instalado;
  @override
  Future<int> garantirTipoDeNota({
    required String nome,
    required List<String> campos,
    required String frente,
    required String verso,
    String? css,
  }) async {
    for (final e in modelos.entries) {
      if (e.value.$1 == nome && e.value.$2.join() == campos.join()) {
        return e.key;
      }
    }
    final id = _seq++;
    modelos[id] = (nome, campos);
    return id;
  }

  @override
  Future<int> garantirBaralho(String nome) async {
    for (final e in baralhos.entries) {
      if (e.value == nome) return e.key;
    }
    final id = _seq++;
    baralhos[id] = nome;
    return id;
  }

  @override
  Future<bool> baralhoExiste(int deckId) async => baralhos.containsKey(deckId);
  @override
  Future<List<int>> buscarNotas(String consulta) async {
    final m = RegExp(r'^"CronosId:(.*)"$').firstMatch(consulta);
    if (m == null) return const [];
    final alvo = m.group(1)!.replaceAll(r'\_', '_').replaceAll(r'\:', ':');
    return [
      for (final e in notas.entries)
        if (e.value.campos[3] == alvo) e.key,
    ];
  }

  @override
  Future<bool> notaExiste(int noteId) async => notas.containsKey(noteId);
  @override
  Future<int> adicionarNota({
    required int modelId,
    required int deckId,
    required List<String> campos,
    required List<String> tags,
  }) async {
    final n = chamadasAdicionar++;
    if (falharNaNota == n) throw AnkiDroidException('ankidroid', 'ocupado');
    expect(modelos.containsKey(modelId), isTrue);
    expect(campos, hasLength(4));
    final id = _seq++;
    notas[id] = (modelId: modelId, deckId: deckId, campos: campos, tags: tags);
    return id;
  }

  @override
  Future<void> moverNota(int noteId, int deckId) async {
    final n = notas[noteId]!;
    notas[noteId] = (
      modelId: n.modelId,
      deckId: deckId,
      campos: n.campos,
      tags: n.tags,
    );
  }

  final midias = <String, int>{};
  @override
  Future<List<(int, String)>> listarBaralhos() async => [
    for (final e in baralhos.entries) (e.key, e.value),
  ];
  Map<Object?, Object?> leitura = const {};
  @override
  Future<Map<Object?, Object?>> lerBaralho(int deckId) async => leitura;
  @override
  Future<String?> adicionarMidia(String nome, Uint8List bytes) async {
    midias[nome] = bytes.length;
    return 'anki_$nome';
  }

  @override
  Future<Map<int, AnkiDroidContagem>> contagens(List<int> deckIds) async => {
    for (final d in deckIds)
      d: AnkiDroidContagem(
        0,
        0,
        notas.values.where((n) => n.deckId == d).length,
      ),
  };
  @override
  Future<AnkiDroidCardRevisao?> proximoCard(int deckId) async => null;
  @override
  Future<bool> responder(int noteId, int ord, int ease, Duration tempo) async {
    respostas.add((noteId, ord, ease));
    return true;
  }

  @override
  Future<bool> enterrar(int noteId, int ord) async => true;
  @override
  Future<bool> suspender(int noteId, int ord) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  late AppStorage storage;
  late FakeAnkiDroid anki;
  late AnkiDroidSyncService servico;

  List<Map<String, dynamic>> ler(String k) =>
      (jsonDecode(storage.getString(k) ?? '[]') as List)
          .cast<Map>()
          .map(Map<String, dynamic>.from)
          .toList();

  Map<String, dynamic> card(String id, String deck, {Map? extra}) => {
    'id': id,
    'concursoId': 'c1',
    'deckId': deck,
    'type': 'flip',
    'front': 'Frente $id',
    'back': 'Verso $id\nlinha 2',
    'createdAt': '2026-12-01T10:00:00.000',
    'srs': {'status': 'review', 'nextReview': '2026-12-01', 'interval': 3},
    ...?extra,
  };

  setUp(() async {
    storage = await AppStorage.getInstance();
    await storage.setString(
      'ct_concursos',
      jsonEncode([
        {'id': 'c1', 'nome': 'TRT 2ª Região'},
      ]),
    );
    await storage.setString(
      'ct_flashcard_decks',
      jsonEncode([
        {'id': 'd1', 'concursoId': 'c1', 'nome': 'Português', 'parentId': null},
        {'id': 'd2', 'concursoId': 'c1', 'nome': 'Crase', 'parentId': 'd1'},
        {'id': 'd3', 'concursoId': 'c1', 'nome': 'Direito', 'parentId': null},
      ]),
    );
    await storage.setString(
      'ct_flashcards',
      jsonEncode([
        card('card_1', 'd1'),
        card('card_2', 'd2'),
        card('card_3', 'd3'),
        {
          ...card('card_q', 'd1'),
          'type': 'quiz',
          'front': 'Qual?',
          'options': ['um', '2 < 3', 'três'],
          'answer': 'B',
          'explanation': 'porque sim',
        },
      ]),
    );
    anki = FakeAnkiDroid();
    servico = AnkiDroidSyncService(storage: storage, gateway: anki);
  });

  test(
    'mover baralho envia ele e os subbaralhos, cria tipo de nota e baralhos aninhados',
    () async {
      final r = await servico.moverParaAnkiDroid('d1');
      expect(r.enviados, 3);
      expect(r.pendentes, 0);
      expect(anki.modelos.values.single.$1, 'Cronos Edital');
      expect(anki.modelos.values.single.$2, [
        'Frente',
        'Verso',
        'Extra',
        'CronosId',
      ]);
      expect(anki.baralhos.values.toSet(), {
        'Cronos Edital::TRT 2ª Região::Português',
        'Cronos Edital::TRT 2ª Região::Português::Crase',
      });
      final decks = ler('ct_flashcard_decks');
      expect(
        decks.where((d) => d['estudarEm'] == 'ankidroid').map((d) => d['id']),
        ['d1', 'd2'],
      );
      final cards = ler('ct_flashcards');
      final c1 = cards.firstWhere((c) => c['id'] == 'card_1');
      expect(c1['estudoExterno'], 'ankidroid');
      expect(c1['ankidroid']['noteId'], isA<int>());
      expect(c1['srs']['interval'], 3, reason: 'agendamento do app preservado');
      expect(srs.isDue(c1), isFalse, reason: 'app não agenda mais');
      final c3 = cards.firstWhere((c) => c['id'] == 'card_3');
      expect(c3.containsKey('ankidroid'), isFalse);
      expect(srs.isDue(c3), isTrue);
      final carga = projetarCargaFlashcards(
        cards,
        dias: 1,
        hoje: DateTime(2026, 12, 2),
      );
      expect(
        carga.values.single,
        1,
        reason: 'agenda só conta o baralho do app',
      );
    },
  );

  test(
    'campos: texto escapado com <br>, quiz com alternativas e explicação',
    () async {
      await servico.moverParaAnkiDroid('d1');
      final porId = {for (final n in anki.notas.values) n.campos[3]: n};
      expect(porId['card_1']!.campos[1], 'Verso card_1<br>linha 2');
      final q = porId['card_q']!.campos;
      expect(q[0], 'Qual?<br><br>A) um<br>B) 2 &lt; 3<br>C) três');
      expect(q[1], 'B) 2 &lt; 3');
      expect(
        AnkiDroidSyncService.paraCampo('<b>negrito</b>'),
        '<b>negrito</b>',
      );
      expect(q[2], 'porque sim');
      expect(porId['card_1']!.tags, ['cronos_edital', 'cronos::manual']);
    },
  );

  test(
    'sincronizar de novo não duplica; nota apagada no AnkiDroid é reenviada',
    () async {
      await servico.moverParaAnkiDroid('d1');
      expect(anki.notas, hasLength(3));
      final r2 = await servico.sincronizar();
      expect(r2.enviados, 0);
      expect(anki.notas, hasLength(3));
      final apagada = anki.notas.keys.first;
      anki.notas.remove(apagada);
      final r3 = await servico.sincronizar();
      expect(r3.enviados, 1);
      expect(anki.notas, hasLength(3));
    },
  );

  test(
    'vínculo perdido no app (ex.: backup antigo) acha a nota pelo CronosId',
    () async {
      await servico.moverParaAnkiDroid('d1');
      final cards = ler('ct_flashcards');
      for (final c in cards) {
        c.remove('ankidroid');
      }
      await storage.setString('ct_flashcards', jsonEncode(cards));
      final r = await servico.sincronizar();
      expect(r.enviados, 0);
      expect(r.vinculados, 3);
      expect(anki.notas, hasLength(3));
    },
  );

  test(
    'falha no meio do envio: o que foi enviado fica gravado e o resto é reenviado',
    () async {
      anki.falharNaNota = 1;
      final r = await servico.moverParaAnkiDroid('d1');
      expect(r.enviados, 2);
      expect(r.falhas, 1);
      expect(r.pendentes, 1);
      final r2 = await servico.sincronizar();
      expect(r2.enviados, 1);
      expect(r2.pendentes, 0);
      expect(anki.notas, hasLength(3));
    },
  );

  test(
    'card novo em baralho do AnkiDroid entra na fila e é enviado; sem AnkiDroid fica pendente',
    () async {
      await servico.moverParaAnkiDroid('d3');
      anki.instalado = false;
      final cards = ler('ct_flashcards')..add(card('card_novo', 'd3'));
      await storage.setString('ct_flashcards', jsonEncode(cards));
      final r = await servico.sincronizar();
      expect(r.semAcesso, isTrue);
      expect(r.pendentes, 1);
      anki.instalado = true;
      final r2 = await servico.sincronizar();
      expect(r2.enviados, 1);
      final novo = ler(
        'ct_flashcards',
      ).firstWhere((c) => c['id'] == 'card_novo');
      expect(novo['estudoExterno'], 'ankidroid');
    },
  );

  test('baralho apagado no AnkiDroid é recriado', () async {
    await servico.moverParaAnkiDroid('d3');
    anki.baralhos.clear();
    final cards = ler('ct_flashcards')..add(card('card_x', 'd3'));
    await storage.setString('ct_flashcards', jsonEncode(cards));
    await servico.sincronizar();
    expect(anki.baralhos.values, ['Cronos Edital::TRT 2ª Região::Direito']);
    final d3 = ler('ct_flashcard_decks').firstWhere((d) => d['id'] == 'd3');
    expect(anki.baralhos.containsKey(d3['ankidroidDeckId']), isTrue);
  });

  test(
    'voltar ao app devolve o agendamento antigo e não apaga nada no AnkiDroid',
    () async {
      await servico.moverParaAnkiDroid('d1');
      final n = await servico.voltarParaApp('d1');
      expect(n, 3);
      final c1 = ler('ct_flashcards').firstWhere((c) => c['id'] == 'card_1');
      expect(c1.containsKey('estudoExterno'), isFalse);
      expect(c1['ankidroid'], isNotNull, reason: 'vínculo guardado');
      expect(srs.isDue(c1), isTrue);
      expect(anki.notas, hasLength(3));
      // Voltar para o AnkiDroid não duplica.
      final r = await servico.moverParaAnkiDroid('d1');
      expect(r.enviados, 0);
      expect(anki.notas, hasLength(3));
    },
  );

  test('permissão: pede uma vez; negada lança erro sem mudar nada', () async {
    anki.permissao = false;
    anki.concedePermissao = false;
    await expectLater(
      servico.moverParaAnkiDroid('d1'),
      throwsA(
        isA<AnkiDroidException>().having(
          (e) => e.semPermissao,
          'semPermissao',
          isTrue,
        ),
      ),
    );
    expect(anki.pedidosPermissao, 1);
    expect(
      ler('ct_flashcard_decks').any((d) => d['estudarEm'] == 'ankidroid'),
      isFalse,
    );
    anki.concedePermissao = true;
    final r = await servico.moverParaAnkiDroid('d1');
    expect(r.enviados, 3);
  });

  test('AnkiDroid não instalado', () async {
    anki.instalado = false;
    await expectLater(
      servico.moverParaAnkiDroid('d1'),
      throwsA(
        isA<AnkiDroidException>().having(
          (e) => e.codigo,
          'codigo',
          'not_installed',
        ),
      ),
    );
  });

  test('contagens mapeiam para os baralhos do app', () async {
    await servico.moverParaAnkiDroid('d1');
    final c = await servico.contagens(ler('ct_flashcard_decks'));
    expect(c['d1']!.novos, 2);
    expect(c['d2']!.novos, 1);
    expect(c.containsKey('d3'), isFalse);
  });

  test('consulta escapa curingas do Anki', () {
    expect(
      AnkiDroidSyncService.consultaPorId('card_erro_1'),
      r'"CronosId:card\_erro\_1"',
    );
    expect(AnkiDroidSyncService.consultaPorId('a*b:c'), r'"CronosId:a\*b\:c"');
  });

  test('nome de baralho sem "::" vindo do usuário', () {
    final decks = [
      {'id': 'x', 'nome': 'A::B', 'parentId': null},
    ];
    expect(
      AnkiDroidSyncService.nomeBaralhoAnki(decks, decks.first, 'C::D'),
      'Cronos Edital::C:D::A:B',
    );
  });

  test(
    'mídia do card vai junto e o HTML aponta para o nome do AnkiDroid',
    () async {
      final cards = ler('ct_flashcards')
        ..add({
          ...card('card_m', 'd3'),
          'front': 'Mapa <img src="m_1.png">',
          'back': 'Som [sound:m_2.mp3] e [sound:sumiu.mp3]',
          'tags': ['geo grafia', 'anki'],
        });
      await storage.setString('ct_flashcards', jsonEncode(cards));
      servico = AnkiDroidSyncService(
        storage: storage,
        gateway: anki,
        lerMidia: (n) async =>
            n == 'sumiu.mp3' ? null : Uint8List.fromList([1, 2, 3]),
      );
      await servico.moverParaAnkiDroid('d3');
      final n = anki.notas.values.firstWhere((n) => n.campos[3] == 'card_m');
      expect(n.campos[0], 'Mapa <img src="anki_m_1.png">');
      expect(n.campos[1], 'Som [sound:anki_m_2.mp3] e [sound:sumiu.mp3]');
      expect(anki.midias.keys.toSet(), {'m_1.png', 'm_2.mp3'});
      expect(n.tags, containsAll(['cronos_edital', 'geo_grafia', 'anki']));
    },
  );

  test('plataformas sem AnkiDroid', () async {
    const g = AnkiDroidIndisponivel();
    expect((await g.status()).suportado, isFalse);
    final s = AnkiDroidSyncService(storage: storage, gateway: g);
    expect((await s.sincronizar()).enviados, 0);
  });
}
