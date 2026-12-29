import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/servicos/fonte_documentos.dart';
import 'package:cronos_edital/servicos/recursos_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../sync/fonte_falsa.dart';

late AppStorage _s;
late FonteDocumentosFalsa _fonte;

Future<List<Map<String, dynamic>>> _ler() async =>
    (jsonDecode(_s.getString('ct_recursos') ?? '[]') as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _s = await AppStorage.getInstance();
    await _s.setString('ct_recursos', '[]');
    _fonte = FonteDocumentosFalsa();
    RecursosService.fonteDocumentos = _fonte;
  });
  tearDown(() => RecursosService.fonteDocumentos = null);

  test(
    'adicionarRecurso guarda o endereço e o tamanho informado, sem copiar',
    () async {
      await RecursosService.adicionarRecurso(
        nome: 'resumo.pdf',
        tipo: 'pdf',
        caminhoLocal: 'content://docs/a/1',
        tamanhoBytes: 4321,
      );
      final r = (await _ler()).single;
      expect(r['caminhoLocal'], 'content://docs/a/1');
      expect(r['tamanhoBytes'], 4321);
    },
  );

  test(
    'importarApontado cria o item; repetido devolve a duplicidade e não cria',
    () async {
      const doc = DocumentoApontado(
        uri: 'content://docs/a/1',
        nome: 'a.pdf',
        tamanho: 10,
      );
      final d1 = await RecursosService.duplicidadeDe(doc);
      expect(d1, isNull);
      await RecursosService.adicionarRecurso(
        nome: doc.nome,
        tipo: 'pdf',
        caminhoLocal: doc.uri,
        tamanhoBytes: doc.tamanho,
      );
      final d2 = await RecursosService.duplicidadeDe(doc);
      expect(d2!.exata, isTrue);
      expect((await _ler()).length, 1);
    },
  );

  test('reapontar troca só o endereço e mantém vínculos e pasta', () async {
    await _s.setString(
      'ct_recursos',
      jsonEncode([
        {
          'id': 'r1',
          'nome': 'a.pdf',
          'tipo': 'pdf',
          'caminhoLocal': 'content://velho',
          'materiaIds': ['m1'],
          'topicoIds': ['t1'],
          'pastaId': 'p1',
          'tamanhoBytes': 5,
        },
      ]),
    );
    await RecursosService.reapontar(
      'r1',
      const DocumentoApontado(
        uri: 'content://novo',
        nome: 'a.pdf',
        tamanho: 99,
      ),
    );
    final r = (await _ler()).single;
    expect(r['caminhoLocal'], 'content://novo');
    expect(r['tamanhoBytes'], 99);
    expect(r['materiaIds'], ['m1']);
    expect(r['topicoIds'], ['t1']);
    expect(r['pastaId'], 'p1');
    expect(_fonte.liberados, ['content://velho']);
  });

  test('excluir libera a permissão, sem tocar no arquivo original', () async {
    _fonte.por('content://docs/a/1', 'a.pdf', [1, 2, 3]);
    await _s.setString(
      'ct_recursos',
      jsonEncode([
        {
          'id': 'r1',
          'nome': 'a.pdf',
          'tipo': 'pdf',
          'caminhoLocal': 'content://docs/a/1',
        },
      ]),
    );
    await RecursosService.deletarRecurso('r1');
    expect(await _ler(), isEmpty);
    expect(_fonte.liberados, ['content://docs/a/1']);
    expect(_fonte.arquivos.containsKey('content://docs/a/1'), isTrue);
  });

  test('excluir não libera se outro item usa o mesmo endereço', () async {
    await _s.setString(
      'ct_recursos',
      jsonEncode([
        {'id': 'r1', 'nome': 'a', 'tipo': 'pdf', 'caminhoLocal': 'content://x'},
        {'id': 'r2', 'nome': 'b', 'tipo': 'pdf', 'caminhoLocal': 'content://x'},
      ]),
    );
    await RecursosService.deletarRecurso('r1');
    expect(_fonte.liberados, isEmpty);
  });

  test('adicionarRecurso grava a pasta onde o item foi criado', () async {
    await RecursosService.adicionarRecurso(
      nome: 'a.pdf',
      tipo: 'pdf',
      caminhoLocal: 'content://x',
      pastaId: 'pasta_1',
    );
    expect((await _ler()).single['pastaId'], 'pasta_1');
    await RecursosService.adicionarRecurso(
      nome: 'b',
      tipo: 'link',
      caminhoLocal: 'https://x.com',
    );
    expect((await _ler()).last.containsKey('pastaId'), isFalse);
  });

  test('liberarSeNaoUsado só libera endereço sem nenhum item', () async {
    await _s.setString(
      'ct_recursos',
      jsonEncode([
        {
          'id': 'r1',
          'nome': 'a',
          'tipo': 'pdf',
          'caminhoLocal': 'content://usado',
        },
      ]),
    );
    await RecursosService.liberarSeNaoUsado('content://usado');
    await RecursosService.liberarSeNaoUsado('content://livre');
    expect(_fonte.liberados, ['content://livre']);
  });
}
