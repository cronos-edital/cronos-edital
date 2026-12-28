import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:cronos_edital/servicos/recursos_service.dart';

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
        expect(video['caminhoLocal'], 'https://www.youtube.com/watch?v=abc123');
        expect(
          List<String>.from(video['materiaIds'] ?? []),
          contains('mat_portugues'),
        );
      },
    );

    test(
      'Vídeo do dispositivo é salvo com origem=arquivo por padrão',
      () async {
        await RecursosService.adicionarRecurso(
          nome: 'gravacao.mp4',
          tipo: 'video',
          caminhoLocal: '/storage/videos/gravacao.mp4',
        );

        final recursos = await RecursosService.listarRecursos(tipo: 'video');
        final video = recursos.firstWhere((r) => r['nome'] == 'gravacao.mp4');

        expect(video['origem'], 'arquivo');
      },
    );

    test('obterIconeTipo reconhece o tipo video', () {
      expect(RecursosService.obterIconeTipo('video'), Icons.video_file);
    });
  });

  group('RecursosService Conteúdo em bytes (visualização na web)', () {
    test(
      'Recurso com conteudoBase64 e mimeType salva ambos os campos',
      () async {
        await RecursosService.adicionarRecurso(
          nome: 'resumo.pdf',
          tipo: 'pdf',
          caminhoLocal: 'resumo.pdf',
          conteudoBase64: 'QUJD', // "ABC" em base64
          mimeType: 'application/pdf',
        );

        final recursos = await RecursosService.listarRecursos(tipo: 'pdf');
        final recurso = recursos.firstWhere((r) => r['nome'] == 'resumo.pdf');

        expect(recurso['conteudoBase64'], 'QUJD');
        expect(recurso['mimeType'], 'application/pdf');
      },
    );

    test(
      'Recurso sem conteudoBase64 não grava a chave (compatível com dados antigos)',
      () async {
        await RecursosService.adicionarRecurso(
          nome: 'legado.pdf',
          tipo: 'pdf',
          caminhoLocal: '/storage/legado.pdf',
        );

        final recursos = await RecursosService.listarRecursos(tipo: 'pdf');
        final recurso = recursos.firstWhere((r) => r['nome'] == 'legado.pdf');

        expect(recurso.containsKey('conteudoBase64'), isFalse);
      },
    );
  });

  group('RecursosService links e campos técnicos', () {
    test('linkSeguro só aceita http/https com host', () {
      expect(
        RecursosService.linkSeguro('https://planalto.gov.br/lei'),
        isNotNull,
      );
      expect(RecursosService.linkSeguro(' http://a.com '), isNotNull);
      expect(RecursosService.linkSeguro('javascript:alert(1)'), isNull);
      expect(RecursosService.linkSeguro('file:///etc/passwd'), isNull);
      expect(RecursosService.linkSeguro('intent://x#Intent;end'), isNull);
      expect(RecursosService.linkSeguro('content://media/x'), isNull);
      expect(RecursosService.linkSeguro('https://'), isNull);
      expect(RecursosService.linkSeguro(''), isNull);
      expect(RecursosService.linkSeguro(null), isNull);
    });

    test('link é salvo com origem web, sem tentar ler arquivo', () async {
      await RecursosService.adicionarRecurso(
        nome: 'Lei 8.112',
        tipo: 'link',
        caminhoLocal:
            'https://www.planalto.gov.br/ccivil_03/leis/l8112cons.htm',
        origem: 'web',
      );
      final l = (await RecursosService.listarRecursos(
        tipo: 'link',
      )).firstWhere((r) => r['nome'] == 'Lei 8.112');
      expect(l['origem'], 'web');
      expect(l['tamanhoBytes'], 0);
    });

    test('atualizarCampos grava, remove com nulo e preserva o resto', () async {
      await RecursosService.adicionarRecurso(
        nome: 'Apostila.pdf',
        tipo: 'pdf',
        caminhoLocal: '/x/apostila.pdf',
        descricao: 'resumo',
      );
      final id =
          (await RecursosService.listarRecursos(
                tipo: 'pdf',
              )).firstWhere((r) => r['nome'] == 'Apostila.pdf')['id']
              as String;

      await RecursosService.atualizarCampos(id, {
        'arquivoHash': 'a' * 64,
        'arquivoTamanho': 10,
      });
      var r = (await RecursosService.listarRecursos(
        tipo: 'pdf',
      )).firstWhere((x) => x['id'] == id);
      expect(r['arquivoHash'], 'a' * 64);
      expect(r['descricao'], 'resumo');

      await RecursosService.atualizarCampos(id, {'arquivoHash': null});
      r = (await RecursosService.listarRecursos(
        tipo: 'pdf',
      )).firstWhere((x) => x['id'] == id);
      expect(r.containsKey('arquivoHash'), isFalse);
      expect(r['arquivoTamanho'], 10);

      await RecursosService.atualizarCampos('nao-existe', {
        'x': 1,
      }); // não quebra
    });
  });
}
