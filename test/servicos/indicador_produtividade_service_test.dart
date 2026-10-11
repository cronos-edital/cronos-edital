import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/sessao.dart';
import 'package:tracker_editais/servicos/indicador_produtividade_service.dart';

Sessao _sessao({
  required String id,
  required String horaInicio,
  required int duracaoSegundos,
}) => Sessao(
  id: id,
  concursoId: 'concurso-1',
  data: '2026-10-05',
  duracaoSegundos: duracaoSegundos,
  horaInicio: horaInicio,
);

void main() {
  group('IndicadorProdutividadeService.calcular', () {
    test('retorna null quando não há sessões', () {
      expect(IndicadorProdutividadeService.calcular(const []), isNull);
    });

    test(
      'retorna null quando nenhuma sessão tem horaInicio válido ou duração',
      () {
        final sessoes = [
          _sessao(id: '1', horaInicio: '', duracaoSegundos: 600),
          _sessao(id: '2', horaInicio: 'data-invalida', duracaoSegundos: 600),
          _sessao(
            id: '3',
            horaInicio: '2026-10-05T08:00:00.000',
            duracaoSegundos: 0,
          ),
        ];

        expect(IndicadorProdutividadeService.calcular(sessoes), isNull);
      },
    );

    test('identifica manhã como período de maior tempo estudado', () {
      final sessoes = [
        _sessao(
          id: '1',
          horaInicio: '2026-10-05T08:00:00.000',
          duracaoSegundos: 3600,
        ),
        _sessao(
          id: '2',
          horaInicio: '2026-10-06T09:30:00.000',
          duracaoSegundos: 1800,
        ),
        _sessao(
          id: '3',
          horaInicio: '2026-10-05T20:00:00.000',
          duracaoSegundos: 600,
        ),
      ];

      final resultado = IndicadorProdutividadeService.calcular(sessoes);

      expect(resultado, isNotNull);
      expect(resultado!.periodo, PeriodoDia.manha);
      expect(resultado.totalSegundos, 5400);
      expect(resultado.totalSessoes, 2);
    });

    test('identifica tarde e noite corretamente nas bordas das faixas', () {
      final sessoes = [
        // 11:59 ainda é manhã, 12:00 já é tarde, 17:59 ainda é tarde,
        // 18:00 já é noite, 04:59 ainda é noite, 05:00 já é manhã.
        _sessao(
          id: '1',
          horaInicio: '2026-10-05T12:00:00.000',
          duracaoSegundos: 100,
        ),
        _sessao(
          id: '2',
          horaInicio: '2026-10-05T17:59:00.000',
          duracaoSegundos: 100,
        ),
        _sessao(
          id: '3',
          horaInicio: '2026-10-05T18:00:00.000',
          duracaoSegundos: 500,
        ),
        _sessao(
          id: '4',
          horaInicio: '2026-10-05T04:59:00.000',
          duracaoSegundos: 500,
        ),
      ];

      final resultado = IndicadorProdutividadeService.calcular(sessoes);

      // noite (18:00 + 04:59) soma 1000s, maior que tarde (200s).
      expect(resultado!.periodo, PeriodoDia.noite);
      expect(resultado.totalSegundos, 1000);
    });

    test('ignora sessões sem horaInicio sem derrubar o cálculo das demais', () {
      final sessoes = [
        _sessao(id: '1', horaInicio: '', duracaoSegundos: 99999),
        _sessao(
          id: '2',
          horaInicio: '2026-10-05T22:00:00.000',
          duracaoSegundos: 300,
        ),
      ];

      final resultado = IndicadorProdutividadeService.calcular(sessoes);

      expect(resultado!.periodo, PeriodoDia.noite);
      expect(resultado.totalSegundos, 300);
      expect(resultado.totalSessoes, 1);
    });
  });

  group('PeriodoDiaLabel', () {
    test('rótulos em português para cada período', () {
      expect(PeriodoDia.manha.rotulo, 'Manhã');
      expect(PeriodoDia.tarde.rotulo, 'Tarde');
      expect(PeriodoDia.noite.rotulo, 'Noite');
    });
  });
}
