import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/controllers/edital_controller.dart';

// Importe mocks ou configure o SharedPreferences / AppStorage se necessário

void main() {
  group('EditalController Regression Tests', () {
    test(
      'Deve processar corretamente os dados vazios ou nulos sem quebrar',
      () async {
        // Simula a chamada para um ID inexistente
        final resultado = await EditalController.processarEdital(
          'concurso_falso_999',
        );

        expect(resultado, isNotNull);
        expect(resultado.materiasDesteConcurso, isEmpty);
        expect(resultado.totalSegundosConcurso, equals(0));
        expect(resultado.totalResolvidasConcurso, equals(0));
      },
    );
  });
}
