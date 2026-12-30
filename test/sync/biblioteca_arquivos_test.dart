import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cronos_edital/sync/arquivos/biblioteca_arquivos.dart';
import 'package:cronos_edital/sync/arquivos/codec_arquivo.dart';
import 'package:cronos_edital/sync/arquivos/sincronizador_arquivos.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fonte_falsa.dart';
import 'support.dart';

/// Bytes que comprimem bem (texto repetido), como um PDF sem imagens.
Uint8List compressivel(int n) =>
    Uint8List.fromList(List.generate(n, (i) => 65 + (i % 7)));

/// Bytes sem padrão, como um EPUB (já é zip) ou foto: não comprimem.
Uint8List incompressivel(int n) {
  final r = Random(7);
  return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
}

class Celular {
  Celular(this.nome, this.transporte, this.dir) {
    arquivos = BibliotecaArquivos(
      pasta: () async => Directory('${dir.path}/cache'),
      fonte: fonte,
    );
  }
  final fonte = FonteDocumentosFalsa();
  final String nome;
  final MemoriaTransport transporte;
  final Directory dir;
  late final BibliotecaArquivos arquivos;
  final recursos = <Map<String, dynamic>>[];

  SincronizadorArquivos get sinc => SincronizadorArquivos(
    transporte: transporte,
    dispositivoId: nome,
    arquivos: arquivos,
    fonte: fonte,
    lerRecursos: () async => [for (final r in recursos) Map.of(r)],
    atualizarRecurso: (id, campos) async {
      final r = recursos.firstWhere((x) => x['id'] == id);
      campos.forEach((k, v) => v == null ? r.remove(k) : r[k] = v);
    },
  );

  File arquivo(String nome, List<int> bytes) =>
      File('${dir.path}/$nome')..writeAsBytesSync(bytes);

  Map<String, dynamic> recurso(String id, String tipo, File f) {
    final r = <String, dynamic>{
      'id': id,
      'nome': f.uri.pathSegments.last,
      'tipo': tipo,
      'origem': 'arquivo',
      'caminhoLocal': f.path,
    };
    recursos.add(r);
    return r;
  }
}

void main() {
  late Directory raiz;
  late MemoriaTransport nuvem;
  late Celular a;
  late Celular b;

  setUp(() {
    raiz = Directory.systemTemp.createTempSync('bib_test');
    nuvem = MemoriaTransport();
    a = Celular('A', nuvem, Directory('${raiz.path}/a')..createSync());
    b = Celular('B', nuvem, Directory('${raiz.path}/b')..createSync());
  });
  tearDown(() => raiz.deleteSync(recursive: true));

  group('CodecArquivo', () {
    test(
      'ida e volta preserva cada byte (comprimível e não comprimível)',
      () async {
        for (final dados in [
          compressivel(200000),
          incompressivel(50000),
          Uint8List(0),
          Uint8List.fromList([1]),
        ]) {
          final enc = await CodecArquivo.codificar(dados);
          expect(await CodecArquivo.decodificar(enc), dados);
        }
      },
    );

    test('comprime o que compensa e não mexe no que não compensa', () async {
      final bom = compressivel(200000);
      final encBom = await CodecArquivo.codificar(bom);
      expect(encBom[0], 1);
      expect(encBom.length, lessThan(bom.length * 0.1));

      final ruim = incompressivel(50000);
      final encRuim = await CodecArquivo.codificar(ruim);
      expect(encRuim[0], 0);
      expect(encRuim.length, ruim.length + 1);
    });

    test('rejeita formato desconhecido e arquivo vazio', () async {
      await expectLater(
        CodecArquivo.decodificar(Uint8List.fromList([9, 1, 2])),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        CodecArquivo.decodificar(Uint8List(0)),
        throwsA(isA<FormatException>()),
      );
    });

    test('hashValido só aceita SHA-256 em minúsculas', () {
      expect(CodecArquivo.hashValido('a' * 64), isTrue);
      expect(CodecArquivo.hashValido('A' * 64), isFalse);
      expect(CodecArquivo.hashValido('../../x'), isFalse);
      expect(CodecArquivo.hashValido('a' * 63), isFalse);
    });
  });

  group('sincronização de arquivos', () {
    test(
      'A envia (comprimido), B baixa ao abrir e o conteúdo é idêntico',
      () async {
        final dados = compressivel(300000);
        final f = a.arquivo('Aula 01.pdf', dados);
        final ra = a.recurso('r1', 'pdf', f);

        final r = await a.sinc.enviarPendentes();
        expect(r.enviados, 1);
        expect(r.bytesOriginais, 300000);
        expect(r.bytesEnviados, lessThan(30000));
        expect(r.economia, greaterThan(0.9));
        expect(ra['arquivoHash'], CodecArquivo.sha256Hex(dados));
        expect(ra['arquivoTamanho'], 300000);

        // O registro chega ao B pela sincronização normal (caminho é do A).
        final noB =
            b.recurso('r1', 'pdf', File('/caminho/que/so/existe/no/A.pdf'))
              ..['arquivoHash'] = ra['arquivoHash']
              ..['arquivoTamanho'] = ra['arquivoTamanho'];
        final rb = await b.sinc.enviarPendentes();
        expect(rb.aguardandoDownload, 1);
        expect(rb.enviados, 0);

        final baixado = await b.sinc.obter(noB);
        expect(baixado.readAsBytesSync(), dados);
        expect(baixado.path, endsWith('${ra['arquivoHash']}.pdf'));
        expect((await b.sinc.enviarPendentes()).aguardandoDownload, 0);
      },
    );

    test('EPUB que não comprime vai sem compressão e chega igual', () async {
      final dados = incompressivel(80000);
      final f = a.arquivo('livro.epub', dados);
      a.recurso('r1', 'epub', f);
      final r = await a.sinc.enviarPendentes();
      expect(r.enviados, 1);
      expect(nuvem.arquivos.values.single[0], 0);
      expect(r.economia, lessThan(0.01));
      final hash = a.recursos.single['arquivoHash'] as String;
      final noB = b.recurso('r1', 'epub', File('/x/livro.epub'))
        ..['arquivoHash'] = hash;
      expect((await b.sinc.obter(noB)).readAsBytesSync(), dados);
    });

    test('mesmo arquivo em dois recursos é enviado uma vez só', () async {
      final f = a.arquivo('x.pdf', compressivel(50000));
      final g = a.arquivo('y.pdf', compressivel(50000));
      a.recurso('r1', 'pdf', f);
      a.recurso('r2', 'pdf', g);
      final r = await a.sinc.enviarPendentes();
      expect(r.enviados, 1);
      expect(nuvem.arquivos, hasLength(1));
    });

    test('segunda rodada não reenvia nada', () async {
      a.recurso('r1', 'pdf', a.arquivo('x.pdf', compressivel(50000)));
      await a.sinc.enviarPendentes();
      final r = await a.sinc.enviarPendentes();
      expect(r.enviados, 0);
      expect(r.vazio, isTrue);
    });

    test(
      'vídeo do aparelho, YouTube, link e versão web não vão para a nuvem',
      () async {
        final v = a.arquivo('aula.mp4', compressivel(1000));
        a.recurso('v1', 'video', v);
        a.recursos.add({
          'id': 'y1',
          'tipo': 'video',
          'origem': 'youtube',
          'caminhoLocal': 'https://youtu.be/x',
        });
        a.recursos.add({
          'id': 'l1',
          'tipo': 'link',
          'origem': 'web',
          'caminhoLocal': 'https://site.com',
        });
        a.recursos.add({
          'id': 'w1',
          'tipo': 'pdf',
          'origem': 'arquivo',
          'caminhoLocal': 'x.pdf',
          'conteudoBase64': 'AAAA',
        });
        final r = await a.sinc.enviarPendentes();
        expect(r.enviados, 0);
        expect(nuvem.arquivos, isEmpty);
        expect(a.recursos.every((x) => !x.containsKey('arquivoHash')), isTrue);
      },
    );

    test('arquivo acima do limite é ignorado e contado', () async {
      final f = a.arquivo('enorme.pdf', const []);
      final raf = f.openSync(mode: FileMode.write);
      raf.truncateSync(BibliotecaArquivos.limiteBytes + 1);
      raf.closeSync();
      a.recurso('r1', 'pdf', f);
      final r = await a.sinc.enviarPendentes();
      expect(r.grandes, 1);
      expect(r.enviados, 0);
      expect(nuvem.arquivos, isEmpty);
    });

    test('arquivo apagado do aparelho não quebra a rodada', () async {
      a.recurso('r1', 'pdf', File('${a.dir.path}/sumiu.pdf'));
      final r = await a.sinc.enviarPendentes();
      expect(r.enviados, 0);
      expect(r.falhas, 0);
    });

    test(
      'original apagado depois: o aparelho baixa de volta da nuvem',
      () async {
        final dados = compressivel(40000);
        final f = a.arquivo('x.pdf', dados);
        final rec = a.recurso('r1', 'pdf', f);
        await a.sinc.enviarPendentes();
        f.deleteSync();
        final novo = Map<String, dynamic>.of(a.recursos.single);
        expect((await a.sinc.obter(novo)).readAsBytesSync(), dados);
        expect(rec['arquivoHash'], isNotNull);
      },
    );

    test(
      'original substituído no aparelho de origem: novo conteúdo é enviado',
      () async {
        final f = a.arquivo('x.pdf', compressivel(40000));
        a.recurso('r1', 'pdf', f);
        await a.sinc.enviarPendentes();
        final hashAntigo = a.recursos.single['arquivoHash'];

        f.writeAsBytesSync(compressivel(41000)); // versão nova, mesmo caminho
        final r = await a.sinc.enviarPendentes();
        expect(r.enviados, 1);
        expect(a.recursos.single['arquivoHash'], isNot(hashAntigo));
        expect(a.recursos.single['arquivoTamanho'], 41000);
        expect(nuvem.arquivos, hasLength(2));
      },
    );

    test(
      'outro aparelho nunca re-registra: só quem adicionou o arquivo',
      () async {
        final f = a.arquivo('x.pdf', compressivel(40000));
        a.recurso('r1', 'pdf', f);
        await a.sinc.enviarPendentes();
        final hash = a.recursos.single['arquivoHash'];
        final fb = b.arquivo(
          'x.pdf',
          compressivel(123),
        ); // outro arquivo, outro aparelho
        b.recursos.add({...a.recursos.single, 'caminhoLocal': fb.path});
        final r = await b.sinc.enviarPendentes();
        expect(r.enviados, 0);
        expect(b.recursos.single['arquivoHash'], hash);
        expect(nuvem.arquivos, hasLength(1));
      },
    );

    test(
      'mesmo tamanho, conteúdo diferente: não publica bytes errados',
      () async {
        final f = a.arquivo('x.pdf', compressivel(40000));
        a.recurso('r1', 'pdf', f);
        final quebrada = MemoriaTransport();
        final cel = Celular('A', quebrada, a.dir)..recursos.addAll(a.recursos);
        await cel.sinc.enviarPendentes();
        expect(quebrada.arquivos, hasLength(1));

        // mesmo tamanho, conteúdo trocado, e o arquivo some da nuvem
        f.writeAsBytesSync(List.filled(40000, 66));
        quebrada.arquivos.clear();
        final r = await cel.sinc.enviarPendentes();
        expect(r.enviados, 0);
        expect(r.falhas, 1);
        expect(quebrada.arquivos, isEmpty);
        expect(cel.recursos.single.containsKey('arquivoHash'), isFalse);

        // na rodada seguinte registra o conteúdo novo e envia
        final r2 = await cel.sinc.enviarPendentes();
        expect(r2.enviados, 1);
        expect(
          quebrada.arquivos.keys.single,
          CodecArquivo.sha256Hex(List.filled(40000, 66)),
        );
      },
    );

    test('download corrompido ou adulterado é descartado', () async {
      final dados = compressivel(20000);
      final f = a.arquivo('x.pdf', dados);
      a.recurso('r1', 'pdf', f);
      await a.sinc.enviarPendentes();
      final hash = a.recursos.single['arquivoHash'] as String;
      final noB = b.recurso('r1', 'pdf', File('/x/x.pdf'))
        ..['arquivoHash'] = hash;

      // adulterado: bytes válidos, mas de outro conteúdo
      nuvem.arquivos[hash] = await CodecArquivo.codificar(compressivel(20001));
      await expectLater(b.sinc.obter(noB), throwsA(isA<ArquivoIndisponivel>()));
      expect(
        Directory('${b.dir.path}/cache').existsSync() &&
            Directory('${b.dir.path}/cache').listSync().isNotEmpty,
        isFalse,
      );

      // corrompido
      nuvem.arquivos[hash] = Uint8List.fromList([1, 0, 0, 0]);
      await expectLater(b.sinc.obter(noB), throwsA(isA<ArquivoIndisponivel>()));
    });

    test('arquivo ainda não enviado: mensagem clara', () async {
      final noB = b.recurso('r1', 'pdf', File('/x/x.pdf'))
        ..['arquivoHash'] = 'b' * 64;
      await expectLater(
        b.sinc.obter(noB),
        throwsA(
          isA<ArquivoIndisponivel>().having(
            (e) => e.motivo,
            'motivo',
            contains('ainda não chegou'),
          ),
        ),
      );
    });

    test(
      'mesmo caminho com arquivo diferente em outro aparelho não é confundido',
      () async {
        final dadosA = compressivel(10000);
        final fa = a.arquivo('apostila.pdf', dadosA);
        a.recurso('r1', 'pdf', fa);
        await a.sinc.enviarPendentes();
        final hash = a.recursos.single['arquivoHash'] as String;

        // no B existe um arquivo com o MESMO caminho, mas outro conteúdo
        final fb = b.arquivo('apostila.pdf', compressivel(777));
        final noB = b.recurso('r1', 'pdf', fb)
          ..['arquivoHash'] = hash
          ..['arquivoTamanho'] = 10000;
        expect((await b.sinc.obter(noB)).readAsBytesSync(), dadosA);
      },
    );

    test('baixarTodos traz só o que falta', () async {
      for (final n in ['1', '2', '3']) {
        a.recurso(
          'r$n',
          'pdf',
          a.arquivo('$n.pdf', compressivel(1000 * int.parse(n) + 5000)),
        );
      }
      await a.sinc.enviarPendentes();
      for (final r in a.recursos) {
        b.recursos.add({...r, 'caminhoLocal': '/outro/${r['nome']}'});
      }
      final progresso = <int>[];
      final baixados = await b.sinc.baixarTodos(
        aoAvancar: (f, t) => progresso.add(f),
      );
      expect(baixados, 3);
      expect(progresso, [1, 2, 3]);
      expect(await b.sinc.baixarTodos(), 0);
    });

    test('extensão do cache é restrita (sem path traversal)', () {
      expect(BibliotecaArquivos.extensaoSegura('a.PDF'), 'pdf');
      expect(BibliotecaArquivos.extensaoSegura('../../etc/passwd'), 'bin');
      expect(BibliotecaArquivos.extensaoSegura('x.sh'), 'bin');
      expect(BibliotecaArquivos.extensaoSegura('livro.epub'), 'epub');
    });
  });

  group('documento apontado (content://)', () {
    const uri = 'content://docs/a/1';

    Map<String, dynamic> apontado(Celular c, String id, String nome) {
      final r = <String, dynamic>{
        'id': id,
        'nome': nome,
        'tipo': 'pdf',
        'origem': 'arquivo',
        'caminhoLocal': uri,
      };
      c.recursos.add(r);
      return r;
    }

    test(
      'envia para a nuvem lendo pelo apontamento, sem criar cópia',
      () async {
        a.fonte.por(uri, 'resumo.pdf', compressivel(5000));
        final r = apontado(a, 'r1', 'resumo.pdf');

        final res = await a.sinc.enviarPendentes();

        expect(res.enviados, 1);
        expect(res.falhas, 0);
        expect(
          r['arquivoHash'],
          CodecArquivo.sha256Hex(a.fonte.arquivos[uri]!),
        );
        expect(Directory('${a.dir.path}/cache').existsSync(), isFalse);
      },
    );

    test(
      'original apagado: não conta como falha nem como aguardando',
      () async {
        apontado(a, 'r1', 'resumo.pdf');
        final res = await a.sinc.enviarPendentes();
        expect(res.enviados, 0);
        expect(res.falhas, 0);
      },
    );

    test(
      'outro aparelho baixa da nuvem e guarda só no cache de sincronização',
      () async {
        a.fonte.por(uri, 'resumo.pdf', compressivel(5000));
        apontado(a, 'r1', 'resumo.pdf');
        await a.sinc.enviarPendentes();

        // B recebe o mesmo registro (o endereço não existe no aparelho B).
        final rb = Map<String, dynamic>.from(a.recursos.single);
        b.recursos.add(rb);
        final f = await b.sinc.obter(rb);
        expect(f.readAsBytesSync(), a.fonte.arquivos[uri]);
        expect(f.path, contains('/b/cache/'));
      },
    );

    test(
      'arquivo disponível pelo apontamento não conta como aguardando download',
      () async {
        a.fonte.por(uri, 'resumo.pdf', compressivel(5000));
        apontado(a, 'r1', 'resumo.pdf');
        final res = await a.sinc.enviarPendentes();
        expect(res.aguardandoDownload, 0);
      },
    );
  });
}
