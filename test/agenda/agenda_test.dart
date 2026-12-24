import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/agenda/agenda_service.dart';
import 'package:tracker_editais/agenda/evento_concurso.dart';
import 'package:tracker_editais/agenda/ics_export.dart';
import 'package:tracker_editais/agenda/planejamento_reverso.dart';
import 'package:tracker_editais/db/app_storage.dart';
import 'package:tracker_editais/telas/tela_agenda.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final hoje = DateTime(2026, 1, 30); // sexta-feira
  final concurso = {
    'id': 'k1',
    'nome': 'TRT 2026',
    'banca': 'FCC',
    'data_prova': '2026-02-15T00:00:00.000',
  };

  group('EventoConcurso (#62)', () {
    test('parseDia aceita ISO e DD/MM/AAAA e rejeita datas inválidas', () {
      expect(parseDia('2026-03-02'), DateTime(2026, 3, 2));
      expect(parseDia('2026-03-02T10:00:00Z'), DateTime(2026, 3, 2));
      expect(parseDia('02/03/2026'), DateTime(2026, 3, 2));
      expect(parseDia('31/02/2026'), isNull);
      expect(parseDia('2026-13-01'), isNull);
      expect(parseDia('amanhã'), isNull);
      expect(parseDia(null), isNull);
    });

    test('JSON de IA: tipos, sinônimos, hora e itens inválidos', () {
      final eventos = EventoConcurso.doJsonIa(
        [
          {'tipo': 'inscricao_inicio', 'data': '2026-03-02'},
          {
            'tipo': 'Término das inscrições',
            'data': '30/03/2026',
            'hora': '23:59',
          },
          {'tipo': 'boleto', 'data': '2026-04-01'},
          {'tipo': 'prova', 'data': 'sem data'},
          {
            'tipo': 'algo',
            'titulo': 'Teste físico',
            'data': '2026-06-01',
            'hora': '9h',
          },
          'lixo',
        ],
        concursoId: 'k1',
        agora: DateTime(2026),
      );
      expect(eventos.map((e) => e.tipo), [
        TipoEvento.inscricaoInicio,
        TipoEvento.inscricaoFim,
        TipoEvento.pagamento,
        TipoEvento.personalizado,
      ]);
      expect(eventos[1].hora, '23:59');
      expect(eventos[3].titulo, 'Teste físico');
      expect(eventos[3].hora, isNull);
      expect(eventos.map((e) => e.id).toSet(), hasLength(4));
      expect(EventoConcurso.doJsonIa(null, concursoId: 'k1'), isEmpty);
    });

    test('toJson/fromJson ida e volta', () {
      final e = EventoConcurso(
        id: 'e1',
        concursoId: 'k1',
        tipo: TipoEvento.gabarito,
        titulo: 'Gabarito preliminar',
        data: DateTime(2026, 5, 20),
        hora: '14:00',
        nota: 'site da banca',
      );
      final volta = EventoConcurso.fromJson(
        jsonDecode(jsonEncode(e.toJson())),
      )!;
      expect(volta.toJson(), e.toJson());
      expect(volta.inicio, DateTime(2026, 5, 20, 14));
      expect(EventoConcurso.fromJson({'id': 'x'}), isNull);
    });
  });

  group('montarAgenda (#61)', () {
    final fontes = AgendaFontes(
      concursos: [concurso],
      materias: [
        {'id': 'm1', 'concursoId': 'k1'},
      ],
      topicos: [
        {'id': 't1', 'materiaId': 'm1', 'nome': 'Crase'},
      ],
      revisoes: [
        {
          'id': 'r1',
          'topicoId': 't1',
          'data': '2026-01-25',
          'concluida': false,
        },
        {
          'id': 'r2',
          'topicoId': 't1',
          'data': '2026-02-02',
          'concluida': false,
        },
        {'id': 'r3', 'topicoId': 't1', 'data': '2026-02-03', 'concluida': true},
      ],
      flashcards: [
        {
          'concursoId': 'k1',
          'srs': {'status': 'new'},
        },
        {
          'concursoId': 'k1',
          'srs': {'status': 'review', 'nextReview': '2026-02-01'},
        },
      ],
      eventos: [
        EventoConcurso(
          id: 'e1',
          concursoId: 'k1',
          tipo: TipoEvento.pagamento,
          titulo: 'Pagar boleto',
          data: DateTime(2026, 2, 1),
        ),
        EventoConcurso(
          id: 'e2',
          concursoId: 'k1',
          tipo: TipoEvento.prova,
          titulo: 'Prova',
          data: DateTime(2026, 2, 15),
        ),
      ],
      cronogramaHorasPorConcurso: {
        'k1': {DateTime.monday: 2, DateTime.saturday: 1.5, DateTime.sunday: 0},
      },
      cadernoErros: [
        {'concursoId': 'k1', 'proximaRevisao': '2026-01-10'},
        {'concursoId': 'k1', 'proximaRevisao': '2026-02-02', 'arquivado': true},
      ],
    );

    test('semana: revisão atrasada vai para hoje, concluídas somem', () {
      final itens = montarAgenda(
        fontes,
        inicio: DateTime(2026, 1, 26),
        fim: DateTime(2026, 2, 1),
        hoje: hoje,
      );
      final revisoes = itens.where((i) => i.tipo == TipoItemAgenda.revisao);
      expect(revisoes, hasLength(1));
      expect(revisoes.first.dia, hoje);
      expect(revisoes.first.atrasado, isTrue);
      expect(revisoes.first.titulo, contains('Crase'));
      expect(revisoes.first.subtitulo, contains('TRT 2026'));

      final flash = itens
          .where((i) => i.tipo == TipoItemAgenda.flashcards)
          .toList();
      expect(flash.map((i) => (i.dia, i.quantidade)), [
        (hoje, 1),
        (DateTime(2026, 2, 1), 1),
      ]);

      final estudo = itens
          .where((i) => i.tipo == TipoItemAgenda.estudo)
          .toList();
      expect(estudo.map((i) => i.dia), [DateTime(2026, 1, 31)]);
      expect(estudo.first.titulo, 'Estudar 1h30');

      final erros = itens.where((i) => i.tipo == TipoItemAgenda.cadernoErros);
      expect(erros.single.dia, hoje);
      expect(erros.single.quantidade, 1);

      expect(
        itens.where((i) => i.tipo == TipoItemAgenda.evento).single.titulo,
        'Pagar boleto',
      );
      // Ordenado por dia.
      for (var i = 1; i < itens.length; i++) {
        expect(itens[i].dia.isBefore(itens[i - 1].dia), isFalse);
      }
    });

    test('mês: prova com contagem e sem duplicar o evento de prova', () {
      final itens = montarAgenda(
        fontes,
        inicio: DateTime(2026, 2, 1),
        fim: DateTime(2026, 2, 28),
        hoje: hoje,
      );
      final provas = itens
          .where((i) => i.tipo == TipoItemAgenda.prova)
          .toList();
      expect(provas, hasLength(1));
      expect(provas.single.subtitulo, 'Faltam 16 dia(s)');
      expect(
        itens.where((i) => i.origemId == 'e2'),
        isEmpty,
        reason: 'evento de prova na mesma data do concurso não duplica',
      );
      // Cronograma para depois da prova.
      final estudo = itens.where((i) => i.tipo == TipoItemAgenda.estudo);
      expect(
        estudo.every((i) => !i.dia.isAfter(DateTime(2026, 2, 15))),
        isTrue,
      );
      // Atrasados não aparecem fora do intervalo que contém hoje.
      expect(
        itens.where((i) => i.atrasado && i.tipo == TipoItemAgenda.revisao),
        isEmpty,
      );
    });

    test('virada de ano e mês (dezembro -> janeiro)', () {
      final f = AgendaFontes(
        concursos: [
          {'id': 'k2', 'nome': 'X', 'data_prova': '2027-01-02'},
        ],
      );
      final itens = montarAgenda(
        f,
        inicio: DateTime(2026, 12, 28),
        fim: DateTime(2027, 1, 3),
        hoje: DateTime(2026, 12, 31),
      );
      expect(itens.single.dia, DateTime(2027, 1, 2));
      expect(itens.single.subtitulo, 'Faltam 2 dia(s)');
    });
  });

  group('IcsExporter (#63)', () {
    final eventos = [
      EventoConcurso(
        id: 'e1',
        concursoId: 'k1',
        tipo: TipoEvento.inscricaoFim,
        titulo: 'Fim das inscrições; taxa, "boleto"',
        data: DateTime(2026, 3, 30),
        hora: '23:59',
        nota: 'Linha 1\nLinha 2',
      ),
      EventoConcurso(
        id: 'e2',
        concursoId: 'k1',
        tipo: TipoEvento.resultado,
        titulo:
            'Resultado final com um título bem comprido para forçar a dobra de linha no arquivo ics',
        data: DateTime(2026, 7, 1),
      ),
    ];
    final ics = const IcsExporter().exportar(
      concursos: [concurso],
      eventos: eventos,
      agora: DateTime.utc(2026, 1, 1, 12),
    );

    test('estrutura, CRLF e dobra de 75 octetos', () {
      expect(ics, startsWith('BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'));
      expect(ics, endsWith('END:VCALENDAR\r\n'));
      for (final linha in ics.split('\r\n')) {
        expect(utf8.encode(linha).length, lessThanOrEqualTo(75), reason: linha);
      }
      expect('BEGIN:VEVENT'.allMatches(ics).length, 3);
    });

    test('dia inteiro, horário com TZID, escape e UID estável', () {
      final desdobrado = ics.replaceAll('\r\n ', '');
      expect(desdobrado, contains('DTSTART;VALUE=DATE:20260215'));
      expect(desdobrado, contains('DTEND;VALUE=DATE:20260216'));
      expect(
        desdobrado,
        contains('DTSTART;TZID=America/Sao_Paulo:20260330T235900'),
      );
      expect(
        desdobrado,
        contains('DTEND;TZID=America/Sao_Paulo:20260331T005900'),
      );
      expect(desdobrado, contains(r'Fim das inscrições\; taxa\, "boleto"'));
      expect(desdobrado, contains(r'Linha 1\nLinha 2'));
      expect(desdobrado, contains('UID:evento-e1@cronos-edital.local'));
      expect(desdobrado, contains('UID:prova-k1@cronos-edital.local'));
      expect(desdobrado, contains('TRIGGER:-P7D'));
      final outro = const IcsExporter().exportar(
        concursos: [concurso],
        eventos: eventos,
        agora: DateTime.utc(2026, 2, 1),
      );
      final uids = RegExp(r'UID:[^\r]+').allMatches(outro).map((m) => m[0]);
      expect(
        uids.toList(),
        RegExp(r'UID:[^\r]+').allMatches(ics).map((m) => m[0]).toList(),
      );
    });
  });

  group('Planejamento reverso (#64)', () {
    List<Map<String, dynamic>> topicos(int total, int estudados) => [
      for (var i = 0; i < total; i++)
        {'id': 't$i', 'materiaId': 'm1', 'estudado': i < estudados},
    ];
    final materias = [
      {'id': 'm1', 'concursoId': 'k1'},
    ];

    test('atrasado com sugestão de minutos/dia', () {
      final p = calcularPlanejamentoReverso(
        concurso: {...concurso, 'data_prova': '2026-03-01'},
        materias: materias,
        topicos: topicos(20, 6),
        sessoes: [
          {
            'concursoId': 'k1',
            'data': '2026-01-20',
            'duracaoSegundos': 3600 * 4,
          },
          {
            'concursoId': 'k1',
            'data': '2025-11-01',
            'duracaoSegundos': 3600 * 50,
          },
        ],
        hoje: hoje,
      );
      expect(p.topicosRestantes, 14);
      expect(p.horasPorTopico, horasPorTopicoPadrao);
      expect(p.horasRestantes, 28);
      expect(p.diasAteProva, 30);
      expect(p.horasSemanaReais, closeTo(1.0, 1e-9));
      expect(p.horasSemanaNecessarias, closeTo(28 / (30 / 7), 1e-9));
      expect(p.status, StatusRitmo.atrasado);
      expect(p.minutosDiaSugeridos, 56);
    });

    test('média real por tópico quando há 3+ tópicos com sessões', () {
      final p = calcularPlanejamentoReverso(
        concurso: concurso,
        materias: materias,
        topicos: topicos(10, 3),
        sessoes: [
          for (var i = 0; i < 3; i++)
            {
              'concursoId': 'k1',
              'topicoId': 't$i',
              'data': '2026-01-29',
              'duracaoSegundos': 3600,
            },
        ],
        hoje: hoje,
      );
      expect(p.horasPorTopico, closeTo(1.0, 1e-9));
      expect(p.horasRestantes, closeTo(7.0, 1e-9));
      expect(p.horasSemanaReais, closeTo(0.75, 1e-9));
      expect(p.status, StatusRitmo.atrasado);
    });

    test('estados sem cálculo', () {
      expect(
        calcularPlanejamentoReverso(
          concurso: concurso,
          materias: materias,
          topicos: const [],
          sessoes: const [],
          hoje: hoje,
        ).status,
        StatusRitmo.semDados,
      );
      expect(
        calcularPlanejamentoReverso(
          concurso: {'id': 'k1'},
          materias: materias,
          topicos: topicos(3, 0),
          sessoes: const [],
          hoje: hoje,
        ).status,
        StatusRitmo.semProva,
      );
      expect(
        calcularPlanejamentoReverso(
          concurso: concurso,
          materias: materias,
          topicos: topicos(3, 3),
          sessoes: const [],
          hoje: hoje,
        ).status,
        StatusRitmo.concluido,
      );
      expect(
        calcularPlanejamentoReverso(
          concurso: {...concurso, 'data_prova': '2025-01-01'},
          materias: materias,
          topicos: topicos(3, 0),
          sessoes: const [],
          hoje: hoje,
        ).status,
        StatusRitmo.provaPassou,
      );
    });
  });

  group('Persistência e tela', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('eventos persistem em ct_eventos e notificam alteração', () async {
      final storage = await AppStorage.getInstance();
      final antes = AgendaService.alteracoes.value;
      final e = EventoConcurso(
        id: 'evt_teste',
        concursoId: 'k_teste',
        tipo: TipoEvento.isencao,
        titulo: 'Isenção',
        data: DateTime(2026, 2, 10),
      );
      await AgendaService.salvarEvento(e, storage);
      expect(AgendaService.alteracoes.value, antes + 1);
      final lidos = await AgendaService.eventos(storage);
      expect(lidos.where((x) => x.id == 'evt_teste'), hasLength(1));
      await AgendaService.salvarEvento(e.copyWith(concluido: true), storage);
      expect(
        (await AgendaService.eventos(
          storage,
        )).singleWhere((x) => x.id == 'evt_teste').concluido,
        isTrue,
      );
      await AgendaService.removerEvento('evt_teste', storage);
      expect(
        (await AgendaService.eventos(
          storage,
        )).where((x) => x.id == 'evt_teste'),
        isEmpty,
      );
    });

    testWidgets('TelaAgenda alterna entre dia, semana e mês', (tester) async {
      await tester.runAsync(() => AppStorage.getInstance());
      await tester.pumpWidget(MaterialApp(home: TelaAgenda(hoje: hoje)));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Agenda'), findsOneWidget);
      expect(find.text('26/01 – 01/02'), findsOneWidget);
      await tester.tap(find.text('Mês'));
      await tester.pumpAndSettle();
      expect(find.text('janeiro de 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Próximo'));
      await tester.pumpAndSettle();
      expect(find.text('fevereiro de 2026'), findsOneWidget);
      await tester.tap(find.text('Dia'));
      await tester.pumpAndSettle();
      expect(find.textContaining('de fevereiro'), findsOneWidget);
    });
  });
}
