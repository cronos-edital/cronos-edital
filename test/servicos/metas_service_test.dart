import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/app_storage.dart';
import 'package:tracker_editais/servicos/metas_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hoje = DateTime(2026, 6, 10, 15); // quarta
  final atividade = AtividadeEstudo(
    sessoes: [
      {'concursoId': 'k1', 'data': '2026-06-10', 'duracaoSegundos': 3600},
      {
        'concursoId': 'k2',
        'data': '2026-06-10T08:00:00',
        'duracaoSegundos': 1800,
      },
      {'concursoId': 'k1', 'data': '2026-06-08', 'duracaoSegundos': 7200},
      {'concursoId': 'k1', 'data': '2026-06-07', 'duracaoSegundos': 7200},
    ],
    questoes: [
      {'concursoId': 'k1', 'data': '2026-06-10', 'resolvidas': 12},
    ],
    simulados: [
      {'concursoId': 'k1', 'criadoEm': '2026-06-09', 'total': 30},
    ],
    flashcardLog: [
      for (var i = 0; i < 25; i++) {'concursoId': 'k1', 'data': '2026-06-10'},
      {'concursoId': 'k1', 'data': '2026-06-09'},
    ],
  );

  test('progresso diário e semanal (semana começa na segunda)', () {
    MetaEstudo m(TipoMeta t, PeriodoMeta p, double alvo, [String? c]) =>
        MetaEstudo(id: 'x', tipo: t, periodo: p, alvo: alvo, concursoId: c);
    expect(
      calcularProgresso(
        m(TipoMeta.horas, PeriodoMeta.diaria, 2),
        atividade,
        hoje: hoje,
      ).feito,
      1.5,
    );
    expect(
      calcularProgresso(
        m(TipoMeta.horas, PeriodoMeta.diaria, 2, 'k1'),
        atividade,
        hoje: hoje,
      ).feito,
      1.0,
    );
    expect(
      calcularProgresso(
        m(TipoMeta.horas, PeriodoMeta.semanal, 10),
        atividade,
        hoje: hoje,
      ).feito,
      3.5,
      reason: 'domingo 07/06 é da semana anterior',
    );
    expect(
      calcularProgresso(
        m(TipoMeta.questoes, PeriodoMeta.semanal, 40),
        atividade,
        hoje: hoje,
      ).feito,
      42,
    );
    final cards = calcularProgresso(
      m(TipoMeta.cards, PeriodoMeta.diaria, 20),
      atividade,
      hoje: hoje,
    );
    expect(cards.feito, 25);
    expect(cards.cumprida, isTrue);
    expect(cards.fracao, 1);
    expect(inicioSemana(DateTime(2026, 6, 14)), DateTime(2026, 6, 8));
  });

  test('textos e JSON', () {
    const meta = MetaEstudo(
      id: 'm',
      tipo: TipoMeta.horas,
      periodo: PeriodoMeta.diaria,
      alvo: 1.5,
    );
    expect(meta.descricao, '1h30 por dia');
    expect(MetaEstudo.fromJson(meta.toJson())!.toJson(), meta.toJson());
    expect(MetaEstudo.fromJson({'id': 'x', 'alvo': 0}), isNull);
    expect(ProgressoMeta(meta, 0.5).texto, '30min / 1h30');
    expect(
      MetasService.textoPendentes([ProgressoMeta(meta, 0.5)]),
      'Meta: horas de estudo 30min / 1h30',
    );
    expect(MetasService.textoPendentes([ProgressoMeta(meta, 2)]), isNull);
  });

  group('persistência e sequência', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('metas diárias cumpridas marcam o dia', () async {
      final s = await AppStorage.getInstance();
      final servico = MetasService(storage: s);
      await s.setString(MetaEstudo.colecao, '[]');
      final agora = DateTime.now();
      final hojeKey = agora.toIso8601String().substring(0, 10);
      await servico.salvar(
        const MetaEstudo(
          id: 'm1',
          tipo: TipoMeta.cards,
          periodo: PeriodoMeta.diaria,
          alvo: 1,
        ),
      );
      expect((await servico.listar()).single.id, 'm1');
      var p = await servico.progressoAtual();
      final antes = p.single.feito;
      expect((await servico.diasCumpridos()).contains(hojeKey), antes >= 1);
      final log = await s.lerListaJsonProtegida(
        'ct_flashcard_log',
        origem: 't',
      );
      await s.setString(
        'ct_flashcard_log',
        jsonEncode([
          ...log,
          {'id': 'l_meta', 'concursoId': 'k', 'data': hojeKey},
        ]),
      );
      p = await servico.progressoAtual();
      expect(p.single.cumprida, isTrue);
      expect(await servico.diasCumpridos(), contains(hojeKey));
      await servico.remover('m1');
      expect(await servico.listar(), isEmpty);
    });
  });
}
