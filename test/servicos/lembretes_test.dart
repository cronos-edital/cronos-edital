import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/agenda/agenda_service.dart';
import 'package:tracker_editais/agenda/evento_concurso.dart';
import 'package:tracker_editais/servicos/notificacoes/lembrete.dart';
import 'package:tracker_editais/servicos/notificacoes/lembretes_service.dart';
import 'package:tracker_editais/servicos/notificacoes/planejador_lembretes.dart';
import 'package:tracker_editais/servicos/notificacoes/reminder_scheduler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final agora = DateTime(2026, 3, 10, 6, 30); // terça, antes do resumo
  const ativo = PreferenciasLembretes(ativo: true);
  final fontes = AgendaFontes(
    concursos: [
      {'id': 'k1', 'nome': 'TRF', 'data_prova': '2026-03-17'},
    ],
    materias: [
      {'id': 'm1', 'concursoId': 'k1'},
    ],
    topicos: [
      {'id': 't1', 'materiaId': 'm1', 'nome': 'Atos'},
    ],
    revisoes: [
      {'id': 'r1', 'topicoId': 't1', 'data': '2026-03-08'},
      {'id': 'r2', 'topicoId': 't1', 'data': '2026-03-12'},
    ],
    flashcards: [
      {
        'concursoId': 'k1',
        'srs': {'status': 'new'},
      },
    ],
    eventos: [
      EventoConcurso(
        id: 'e1',
        concursoId: 'k1',
        tipo: TipoEvento.pagamento,
        titulo: 'Pagar taxa',
        data: DateTime(2026, 3, 13),
        hora: '18:00',
      ),
      EventoConcurso(
        id: 'e2',
        concursoId: 'k1',
        tipo: TipoEvento.isencao,
        titulo: 'Isenção',
        data: DateTime(2026, 3, 11),
        concluido: true,
      ),
    ],
  );

  group('planejarLembretes (#65)', () {
    test('desligado não agenda nada', () {
      expect(
        planejarLembretes(
          fontes: fontes,
          prefs: const PreferenciasLembretes(),
          agora: agora,
        ),
        isEmpty,
      );
    });

    test('gera resumo, atrasadas, prazos, prova e streak', () {
      final l = planejarLembretes(
        fontes: fontes,
        prefs: ativo,
        agora: agora,
        diasEstudados: {'2026-03-11'},
      );
      final porTipo = <TipoLembrete, List<Lembrete>>{};
      for (final x in l) {
        porTipo.putIfAbsent(x.tipo, () => []).add(x);
      }
      final resumoHoje = porTipo[TipoLembrete.resumoDiario]!.first;
      expect(resumoHoje.quando, DateTime(2026, 3, 10, 8));
      expect(resumoHoje.corpo, contains('1 revisão(ões)'));
      expect(resumoHoje.corpo, contains('1 flashcard(s)'));

      expect(
        porTipo[TipoLembrete.revisoesAtrasadas]!.single.quando,
        DateTime(2026, 3, 10, 8, 1),
      );

      final prazos = porTipo[TipoLembrete.prazos]!;
      expect(prazos.map((p) => p.quando), [
        DateTime(2026, 3, 10, 8), // D-3
        DateTime(2026, 3, 12, 8), // D-1
        DateTime(2026, 3, 13, 16), // dia, 2h antes das 18:00
      ]);
      expect(
        prazos.every((p) => !p.titulo.contains('Isenção')),
        isTrue,
        reason: 'evento concluído não lembra',
      );

      final prova = porTipo[TipoLembrete.prova]!;
      expect(prova.map((p) => p.titulo), [
        'Faltam 7 dias para a prova',
        'A prova é amanhã!',
      ]);

      final streak = porTipo[TipoLembrete.streak]!;
      expect(streak.first.quando, DateTime(2026, 3, 10, 20));
      expect(
        streak.where((s) => s.quando.day == 11),
        isEmpty,
        reason: 'dia já estudado não recebe aviso',
      );

      // Ordenado, sem ids repetidos e dentro do limite.
      expect(l.map((x) => x.id).toSet().length, l.length);
      for (var i = 1; i < l.length; i++) {
        expect(l[i].quando.isBefore(l[i - 1].quando), isFalse);
      }
      expect(l.length, lessThanOrEqualTo(maxLembretesAgendados));
    });

    test('tipos desligados e horário de silêncio (#66)', () {
      final prefs = ativo.copyWith(
        tiposAtivos: {TipoLembrete.resumoDiario},
        horaResumo: const HoraDoDia(6, 0),
        silencioInicio: const HoraDoDia(22, 0),
        silencioFim: const HoraDoDia(7, 30),
      );
      final l = planejarLembretes(fontes: fontes, prefs: prefs, agora: agora);
      expect(l.map((x) => x.tipo).toSet(), {TipoLembrete.resumoDiario});
      expect(l.first.quando, DateTime(2026, 3, 10, 7, 30));
    });

    test('janela de silêncio que cruza a meia-noite', () {
      const p = PreferenciasLembretes(
        silencioInicio: HoraDoDia(22, 0),
        silencioFim: HoraDoDia(7, 0),
      );
      expect(p.emSilencio(DateTime(2026, 1, 1, 23)), isTrue);
      expect(p.emSilencio(DateTime(2026, 1, 1, 3)), isTrue);
      expect(p.emSilencio(DateTime(2026, 1, 1, 12)), isFalse);
      expect(
        p.respeitarSilencio(DateTime(2026, 1, 1, 23)),
        DateTime(2026, 1, 2, 7),
      );
      expect(
        p.respeitarSilencio(DateTime(2026, 1, 1, 3)),
        DateTime(2026, 1, 1, 7),
      );
      expect(
        p.copyWith(silencioAtivo: false).emSilencio(DateTime(2026, 1, 1, 23)),
        isFalse,
      );
    });

    test('ids estáveis entre execuções (sem duplicar no reagendamento)', () {
      final a = planejarLembretes(fontes: fontes, prefs: ativo, agora: agora);
      final b = planejarLembretes(
        fontes: fontes,
        prefs: ativo,
        agora: agora.add(const Duration(minutes: 5)),
      );
      expect(b.map((x) => x.id).toSet(), a.map((x) => x.id).toSet());
    });

    test('web: "desde" inclui o resumo de hoje que já passou (#67)', () {
      final tarde = DateTime(2026, 3, 10, 10);
      final semDesde = planejarLembretes(
        fontes: fontes,
        prefs: ativo,
        agora: tarde,
      );
      expect(
        semDesde.where((l) => l.quando == DateTime(2026, 3, 10, 8)),
        isEmpty,
      );
      final comDesde = planejarLembretes(
        fontes: fontes,
        prefs: ativo,
        agora: tarde,
        desde: DateTime(2026, 3, 10),
      );
      expect(
        comDesde.where(
          (l) => l.tipo == TipoLembrete.resumoDiario && l.quando.day == 10,
        ),
        hasLength(1),
      );
    });
  });

  group('PreferenciasLembretes', () {
    test('JSON ida e volta e valores inválidos', () {
      final p = ativo.copyWith(
        tiposAtivos: {TipoLembrete.prova},
        horaResumo: const HoraDoDia(9, 15),
        antecedenciaProvaDias: [15, 1],
      );
      final volta = PreferenciasLembretes.fromJson(p.toJson());
      expect(volta.toJson(), p.toJson());
      final ruim = PreferenciasLembretes.fromJson({
        'ativo': 'sim',
        'horaResumo': '25:99',
        'prazos': [-1, 3, 'x', 400],
      });
      expect(ruim.ativo, isFalse);
      expect(ruim.horaResumo, const HoraDoDia(8, 0));
      expect(ruim.antecedenciaPrazosDias, [3]);
    });

    test('Lembrete serializa para o canal nativo', () {
      final l = Lembrete(
        id: 7,
        tipo: TipoLembrete.prova,
        quando: DateTime.utc(2026, 1, 1, 11),
        titulo: 't',
        corpo: 'c',
      );
      expect(l.toNativeJson(), {
        'id': 7,
        'at': DateTime.utc(2026, 1, 1, 11).millisecondsSinceEpoch,
        'title': 't',
        'body': 'c',
        'kind': 'prova',
      });
      expect(idLembrete('a'), isNot(idLembrete('b')));
      expect(idLembrete('a'), lessThan(1 << 30));
    });
  });

  group('LembretesService', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('reagenda ao ativar e cancela ao desligar', () async {
      final memoria = ReminderSchedulerMemoria();
      final servico = LembretesService(scheduler: memoria);
      final c = {
        'id': 'k_lemb',
        'nome': 'Concurso X',
        'data_prova': DateTime.now()
            .add(const Duration(days: 8))
            .toIso8601String(),
      };
      // Sem preferências ativas: nada.
      await servico.reagendar();
      expect(memoria.agendados, isEmpty);

      await const PreferenciasLembretes(ativo: true).salvar();
      await AgendaService.salvarEvento(
        EventoConcurso(
          id: 'ev_lemb',
          concursoId: c['id']!,
          tipo: TipoEvento.inscricaoFim,
          titulo: 'Fim inscrição',
          data: DateTime.now().add(const Duration(days: 3)),
        ),
      );
      await servico.reagendar();
      expect(
        memoria.agendados.where((l) => l.tipo == TipoLembrete.prazos),
        isNotEmpty,
      );
      expect(servico.ultimos.value, memoria.agendados);

      memoria.permissao = false;
      await servico.reagendar();
      expect(servico.ultimos.value, isEmpty);

      await const PreferenciasLembretes(ativo: false).salvar();
      await servico.reagendar();
      expect(memoria.agendados, isEmpty);
      await AgendaService.removerEvento('ev_lemb');
    });

    test('plataforma sem suporte informa a limitação', () {
      final s = criarReminderScheduler(plataforma: TargetPlatform.linux);
      expect(s.suportado, isFalse);
      expect(s.capacidade, contains('.ics'));
      expect(
        criarReminderScheduler(plataforma: TargetPlatform.android).suportado,
        isTrue,
      );
    });
  });
}
