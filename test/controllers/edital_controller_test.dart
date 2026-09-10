import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/controllers/edital_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('EditalController Regression Tests', () {
    test(
      'Deve processar corretamente os dados vazios ou nulos sem quebrar',
      () async {
        final resultado = await EditalController.processarEdital(
          'concurso_falso_999',
        );

        expect(resultado.materiasDesteConcurso, isEmpty);
        expect(resultado.totalSegundosConcurso, 0);
        expect(resultado.totalResolvidasConcurso, 0);
      },
    );
  });
}
