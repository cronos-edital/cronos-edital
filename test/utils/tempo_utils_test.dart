import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/utils/tempo_utils.dart';

void main() {
  group('TempoUtils.formatarDuracao', () {
    test('formata zero e valores negativos como zero minutos', () {
      expect(TempoUtils.formatarDuracao(0), '0min');
      expect(TempoUtils.formatarDuracao(-10), '0min');
    });

    test('formata minutos sem horas', () {
      expect(TempoUtils.formatarDuracao(59 * 60), '59min');
    });

    test('formata horas exatas', () {
      expect(TempoUtils.formatarDuracao(2 * 60 * 60), '2h');
    });

    test('formata horas e minutos', () {
      expect(TempoUtils.formatarDuracao((2 * 60 + 15) * 60), '2h15min');
    });
  });
}
