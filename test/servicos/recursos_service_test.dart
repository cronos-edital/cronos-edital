import 'package:flutter/material.dart';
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

  group('RecursosService Vídeos (YouTube e arquivo local)', () {
    test(
      'Vídeo do YouTube é salvo com origem=youtube e sem ler tamanho de arquivo',
      () async {
        await RecursosService.adicionarRecurso(
          nome: 'Aula 03 - Crase',
          tipo: 'video',
          caminhoLocal: 'https://www.youtube.com/watch?v=abc123',
          origem: 'youtube',
          materiaIds: ['mat_portugues'],
        );

        final recursos = await RecursosService.listarRecursos(tipo: 'video');
        final video = recursos.firstWhere(
          (r) => r['nome'] == 'Aula 03 - Crase',
        );

        expect(video['origem'], 'youtube');
        expect(video['tamanhoBytes'], 0);
        expect(
          video['caminhoLocal'],
          'https://www.youtube.com/watch?v=abc123',
        );
        expect(
          List<String>.from(video['materiaIds'] ?? []),
          contains('mat_portugues'),
        );
      },
    );

    test('Vídeo do dispositivo é salvo com origem=arquivo por padrão', () async {
      await RecursosService.adicionarRecurso(
        nome: 'gravacao.mp4',
        tipo: 'video',
        caminhoLocal: '/storage/videos/gravacao.mp4',
      );

      final recursos = await RecursosService.listarRecursos(tipo: 'video');
      final video = recursos.firstWhere((r) => r['nome'] == 'gravacao.mp4');

      expect(video['origem'], 'arquivo');
    });

    test('obterIconeTipo reconhece o tipo video', () {
      expect(RecursosService.obterIconeTipo('video'), Icons.video_file);
    });
  });
}
