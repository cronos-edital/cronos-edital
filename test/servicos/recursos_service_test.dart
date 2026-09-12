import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/servicos/recursos_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // O service usa SQLite e SharedPreferences; no CI, ambos precisam de
    // implementações de teste antes da primeira chamada assíncrona.
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('RecursosService Múltiplos Vínculos', () {
    test(
      'Deve suportar conversão retroativa e filtragem por listas de IDs',
      () async {
        // Adiciona um recurso com múltiplos IDs simulados
        await RecursosService.adicionarRecurso(
          nome: 'Manual.pdf',
          tipo: 'pdf',
          caminhoLocal: '/path/manual.pdf',
          materiaIds: ['mat_1', 'mat_2'],
        );

        // Testa a listagem filtrando por uma das matérias vinculadas
        final recursosMat1 = await RecursosService.listarRecursos(
          materiaId: 'mat_1',
        );
        expect(recursosMat1.isNotEmpty, isTrue);

        final recursosMat2 = await RecursosService.listarRecursos(
          materiaId: 'mat_2',
        );
        expect(recursosMat2.isNotEmpty, isTrue);
      },
    );
  });
}
