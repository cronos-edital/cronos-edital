import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('ícone do órgão (logo grande) chega ao outro aparelho', () async {
    final t = MemoriaTransport();
    final a = await novoAparelho('aaa', t);
    final b = await novoAparelho('bbb', t);
    final logo =
        'data:image/png;base64,${base64Encode(List.filled(300 * 1024, 7))}';
    final payload = jsonEncode({
      'id': 'c1',
      'nome': 'TRF',
      'banca': 'CESPE',
      'logoBase64': logo,
      'updatedAt': '2026-12-28T10:00:00Z',
    });
    await a.db.insert('concursos', {
      'id': 'c1',
      'nome': 'TRF',
      'banca': 'CESPE',
      'logoBase64': logo,
      'updatedAt': '2026-12-28T10:00:00Z',
      'payload': payload,
    });
    await a.sync();
    final rb = await b.sync();
    expect(rb.recebidos, 1);
    final linha = (await b.q(
      'SELECT logoBase64, payload FROM concursos WHERE id = ?',
      ['c1'],
    )).first;
    expect(linha['logoBase64'], logo);
    expect(
      (jsonDecode(linha['payload']! as String) as Map)['logoBase64'],
      logo,
    );
  });

  test('logo definido DEPOIS de o edital já ter sido sincronizado', () async {
    final t = MemoriaTransport();
    final a = await novoAparelho('aaa', t);
    final b = await novoAparelho('bbb', t);
    await a.db.insert('concursos', {
      'id': 'c1',
      'nome': 'TRF',
      'banca': 'CESPE',
      'updatedAt': '2026-12-28T10:00:00Z',
      'payload': jsonEncode({'id': 'c1', 'nome': 'TRF'}),
    });
    await a.sync();
    await b.sync();
    await Future<void>.delayed(const Duration(milliseconds: 8));
    const logo = 'data:image/png;base64,AAAA';
    await a.db.update(
      'concursos',
      {
        'logoBase64': logo,
        'updatedAt': '2026-12-28T11:00:00Z',
        'payload': jsonEncode({'id': 'c1', 'nome': 'TRF', 'logoBase64': logo}),
      },
      where: 'id = ?',
      whereArgs: ['c1'],
    );
    final ra = await a.sync();
    expect(ra.enviados, 1);
    final rb = await b.sync();
    expect(rb.recebidos, 1);
    expect(
      (await b.q('SELECT logoBase64 FROM concursos WHERE id = ?', [
        'c1',
      ])).first['logoBase64'],
      logo,
    );
  });
}
