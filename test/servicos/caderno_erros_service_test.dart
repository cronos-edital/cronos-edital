import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/agenda/agenda_service.dart';
import 'package:tracker_editais/db/app_storage.dart';
import 'package:tracker_editais/modelos/questao.dart';
import 'package:tracker_editais/servicos/caderno_erros_service.dart';
import 'package:tracker_editais/srs/srs_config.dart';

Questao _q(String id, {int gabarito = 1, List<String>? alt}) => Questao(
  id: id,
  enunciado: 'Enunciado $id',
  alternativas: alt ?? const ['a', 'b', 'c', 'd'],
  gabarito: gabarito,
  banca: 'FGV',
  materia: 'Português',
  topico: 'Crase',
  comentario: 'porque sim',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  late AppStorage storage;
  late CadernoErrosService servico;
  const concurso = 'k_erros';

  setUp(() async {
    storage = await AppStorage.getInstance();
    await storage.setString(CadernoErrosService.colecao, '[]');
    servico = CadernoErrosService(
      storage: storage,
      config: const SrsConfig(algoritmo: AlgoritmoSrs.fsrs),
    );
  });

  test('erros e brancos entram; acertos não; reincidência soma', () async {
    final t0 = DateTime(2026, 4, 1, 10);
    final n = await servico.registrarResultados(
      concursoId: concurso,
      respostas: [
        (questao: _q('q1'), materiaId: 'm1', resposta: 0, banca: 'FGV'),
        (questao: _q('q2'), materiaId: 'm1', resposta: null, banca: ''),
        (questao: _q('q3'), materiaId: 'm1', resposta: 1, banca: 'FGV'),
      ],
      agora: t0,
    );
    expect(n, 2);
    var itens = await servico.listar(concursoId: concurso);
    expect(itens.map((i) => i.questaoId).toSet(), {'q1', 'q2'});
    final q1 = itens.firstWhere((i) => i.questaoId == 'q1');
    expect(q1.respostaDada, 0);
    expect(q1.banca, 'FGV');
    expect(q1.alternativas, ['a', 'b', 'c', 'd']);
    expect(q1.proximaRevisao, DateTime(2026, 4, 2), reason: 'errou: amanhã');
    expect(q1.vencido(DateTime(2026, 4, 1)), isFalse);
    expect(q1.vencido(DateTime(2026, 4, 2)), isTrue);
    expect(
      itens.firstWhere((i) => i.questaoId == 'q2').banca,
      'FGV',
      reason: 'sem banca no simulado usa a da questão',
    );

    await servico.registrarResultados(
      concursoId: concurso,
      respostas: [
        (questao: _q('q1'), materiaId: 'm1', resposta: 2, banca: 'FGV'),
      ],
      agora: t0.add(const Duration(days: 2)),
    );
    itens = await servico.listar(concursoId: concurso);
    expect(itens.firstWhere((i) => i.questaoId == 'q1').erros, 2);
    expect(itens, hasLength(2), reason: 'mesma questão não duplica');
  });

  test(
    'revisão com FSRS: acertos espaçam e arquivam após 3 seguidos',
    () async {
      var t = DateTime(2026, 4, 1, 10);
      await servico.registrarResultados(
        concursoId: concurso,
        respostas: [
          (questao: _q('q1'), materiaId: 'm1', resposta: 0, banca: 'FGV'),
        ],
        agora: t,
      );
      final id = CadernoErrosService.idPara(concurso, 'q1');
      DateTime? anterior;
      for (var i = 0; i < acertosParaArquivar; i++) {
        final item = (await servico.listar()).firstWhere((x) => x.id == id);
        t = item.proximaRevisao!.add(const Duration(hours: 10));
        await servico.revisar(id, acertou: true, agora: t);
        final depois = (await servico.listar()).firstWhere((x) => x.id == id);
        if (anterior != null && !depois.arquivado) {
          expect(depois.proximaRevisao!.isAfter(anterior), isTrue);
        }
        anterior = depois.proximaRevisao;
      }
      final fim = (await servico.listar()).firstWhere((x) => x.id == id);
      expect(fim.arquivado, isTrue);
      expect(fim.acertosSeguidos, acertosParaArquivar);

      await servico.atualizar(id, arquivado: false);
      final volta = (await servico.listar()).firstWhere((x) => x.id == id);
      expect(volta.arquivado, isFalse);
      expect(volta.acertosSeguidos, 0);
    },
  );

  test('motivo e conversão em flashcard (quiz) sem duplicar', () async {
    await servico.registrarResultados(
      concursoId: concurso,
      respostas: [
        (
          questao: _q('q9', gabarito: 2),
          materiaId: 'm1',
          resposta: 0,
          banca: 'FGV',
        ),
      ],
    );
    final id = CadernoErrosService.idPara(concurso, 'q9');
    await servico.atualizar(id, motivo: MotivoErro.atencao);
    expect((await servico.listar()).single.motivo, MotivoErro.atencao);

    final cardId = await servico.virarFlashcard(id);
    expect(await servico.virarFlashcard(id), cardId);
    final cards = (jsonDecode(storage.getString('ct_flashcards')!) as List)
        .cast<Map>()
        .where((c) => c['id'] == cardId)
        .toList();
    expect(cards, hasLength(1));
    expect(cards.single['type'], 'quiz');
    expect(cards.single['answer'], 'C');
    expect(cards.single['options'], ['a', 'b', 'c', 'd']);
    expect(cards.single['front'], contains('[FGV · Português]'));
    final decks = (jsonDecode(storage.getString('ct_flashcard_decks')!) as List)
        .cast<Map>()
        .where((d) => d['id'] == cards.single['deckId']);
    expect(decks.single['nome'], 'Caderno de erros');
  });

  test(
    'baralho do caderno no AnkiDroid: card novo já sai da fila do app',
    () async {
      await servico.registrarResultados(
        concursoId: concurso,
        respostas: [
          (questao: _q('q10'), materiaId: 'm1', resposta: 0, banca: 'FGV'),
          (questao: _q('q11'), materiaId: 'm1', resposta: 0, banca: 'FGV'),
        ],
      );
      final primeiro = await servico.virarFlashcard(
        CadernoErrosService.idPara(concurso, 'q10'),
      );
      final decks =
          (jsonDecode(storage.getString('ct_flashcard_decks')!) as List)
              .cast<Map>()
              .map(Map<String, dynamic>.from)
              .toList();
      final cards = (jsonDecode(storage.getString('ct_flashcards')!) as List)
          .cast<Map>();
      final deckId = cards.firstWhere((c) => c['id'] == primeiro)['deckId'];
      decks.firstWhere((d) => d['id'] == deckId)['estudarEm'] = 'ankidroid';
      await storage.setString('ct_flashcard_decks', jsonEncode(decks));

      final segundo = await servico.virarFlashcard(
        CadernoErrosService.idPara(concurso, 'q11'),
      );
      final card = (jsonDecode(storage.getString('ct_flashcards')!) as List)
          .cast<Map>()
          .firstWhere((c) => c['id'] == segundo);
      expect(card['estudoExterno'], 'ankidroid');
      expect(card['deckId'], deckId);
    },
  );

  test('itens vencidos aparecem na Agenda (#61)', () async {
    await servico.registrarResultados(
      concursoId: concurso,
      respostas: [
        (questao: _q('q5'), materiaId: 'm1', resposta: 0, banca: 'FGV'),
      ],
      agora: DateTime(2026, 4, 1),
    );
    final fontes = await AgendaService.carregarFontes(storage);
    final itens = montarAgenda(
      fontes,
      inicio: DateTime(2026, 4, 5),
      fim: DateTime(2026, 4, 5),
      hoje: DateTime(2026, 4, 5),
    );
    final erros = itens.where((i) => i.tipo == TipoItemAgenda.cadernoErros);
    expect(erros.single.quantidade, 1);
    expect(erros.single.concursoId, concurso);
  });
}
