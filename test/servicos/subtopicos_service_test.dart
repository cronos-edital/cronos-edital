import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/servicos/subtopicos_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late AppStorage _s;

Map<String, dynamic> _sub(String id, String topico, String nome, bool? e) => {
  'id': id,
  'topicoId': topico,
  'nome': nome,
  'estudado': ?e,
};

Future<List<Map<String, dynamic>>> _lerSubs() async =>
    (jsonDecode(_s.getString('ct_subtopicos')!) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _s = await AppStorage.getInstance();
    await _s.setString(
      'ct_subtopicos',
      jsonEncode([
        _sub('s1', 't1', 'Crase', true),
        _sub('s2', 't1', 'Pontuação', false),
        _sub('s3', 't1', 'Regência', null),
        _sub('s4', 't2', 'Outro tópico', false),
      ]),
    );
  });

  group('SubtopicosService.doTopico', () {
    test(
      'devolve só os do tópico, pendentes primeiro, mantendo a ordem',
      () async {
        final r = await SubtopicosService.doTopico('t1');
        expect(r.map((s) => s['id']), ['s2', 's3', 's1']);
      },
    );

    test('tópico sem subtópicos ou desconhecido: lista vazia', () async {
      expect(await SubtopicosService.doTopico('nao-existe'), isEmpty);
      expect(await SubtopicosService.doTopico(''), isEmpty);
    });

    test('estudado ausente (null) conta como pendente', () async {
      final r = await SubtopicosService.doTopico('t1');
      expect(SubtopicosService.estaEstudado(r[1]), isFalse); // s3
      expect(SubtopicosService.estaEstudado(r[2]), isTrue); // s1
    });
  });

  group('SubtopicosService.resumo', () {
    test('conta estudados e total', () async {
      final r = await SubtopicosService.doTopico('t1');
      final (estudados, total) = SubtopicosService.resumo(r);
      expect(estudados, 1);
      expect(total, 3);
    });
  });

  group('SubtopicosService.definirEstudado', () {
    test('grava o status e devolve true', () async {
      expect(await SubtopicosService.definirEstudado('s2', true), isTrue);
      final subs = await _lerSubs();
      expect(subs.firstWhere((s) => s['id'] == 's2')['estudado'], isTrue);
      expect(subs.firstWhere((s) => s['id'] == 's4')['estudado'], isFalse);
    });

    test('pode desmarcar', () async {
      await SubtopicosService.definirEstudado('s1', false);
      final subs = await _lerSubs();
      expect(subs.firstWhere((s) => s['id'] == 's1')['estudado'], isFalse);
    });

    test('id inexistente: false e nada muda', () async {
      final antes = _s.getString('ct_subtopicos');
      expect(await SubtopicosService.definirEstudado('zzz', true), isFalse);
      expect(_s.getString('ct_subtopicos'), antes);
    });
  });
}
