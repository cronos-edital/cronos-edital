import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/sessao.dart';
import 'package:tracker_editais/domain/models/simulado.dart';
import 'package:tracker_editais/servicos/xp_service.dart';

Sessao _sessao(int duracaoSegundos) => Sessao(
  id: 'sessao-${duracaoSegundos}_${identityHashCode(duracaoSegundos)}',
  concursoId: 'concurso-1',
  data: '2026-10-05',
  duracaoSegundos: duracaoSegundos,
);

Simulado _simulado(String id) => Simulado(
  id: id,
  concursoId: 'concurso-1',
  nome: 'Simulado $id',
  criadoEm: DateTime(2026, 10, 5),
  notaGeral: 7.5,
);

void main() {
  group('XpService.calcular', () {
    test('zero sessões e zero simulados dá XP zero', () {
      expect(XpService.calcular(sessoes: const [], simulados: const []), 0);
    });

    test('1 XP por minuto completo de estudo, arredondado para baixo', () {
      // 125 segundos = 2 minutos completos (resto de 5s descartado).
      final xp = XpService.calcular(
        sessoes: [_sessao(125)],
        simulados: const [],
      );

      expect(xp, 2);
    });

    test('soma múltiplas sessões antes de converter em minutos', () {
      final xp = XpService.calcular(
        sessoes: [_sessao(60), _sessao(60), _sessao(30)],
        simulados: const [],
      );

      // 150s totais = 2 minutos completos = 2 XP.
      expect(xp, 2);
    });

    test('ignora sessões com duração zero ou negativa', () {
      final xp = XpService.calcular(
        sessoes: [_sessao(0), _sessao(-10), _sessao(60)],
        simulados: const [],
      );

      expect(xp, 1);
    });

    test('50 XP por simulado concluído, somado ao XP de estudo', () {
      final xp = XpService.calcular(
        sessoes: [_sessao(60)],
        simulados: [_simulado('s1'), _simulado('s2')],
      );

      expect(xp, 1 + 50 * 2);
    });

    test('é determinístico: mesma entrada produz mesmo resultado', () {
      final sessoes = [_sessao(600), _sessao(300)];
      final simulados = [_simulado('s1')];

      final primeiro = XpService.calcular(
        sessoes: sessoes,
        simulados: simulados,
      );
      final segundo = XpService.calcular(
        sessoes: sessoes,
        simulados: simulados,
      );

      expect(primeiro, segundo);
    });
  });
}
