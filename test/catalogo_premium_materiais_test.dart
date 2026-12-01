import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/catalogo_premium_security.dart';

// Chaves em ordem alfabética: o JSON gerado já é o canônico assinado.
Map<String, Object> _material(String tipo, String arquivo) => {
  'arquivo': arquivo,
  'sha256': 'a' * 64,
  'tamanhoBytes': 10,
  'tipo': tipo,
  'titulo': 'Material',
};

void main() {
  Future<Map<String, dynamic>> validar(Map<String, Object> extra) async {
    final algoritmo = Ed25519();
    final chaves = await algoritmo.newKeyPair();
    final edital = <String, Object>{
      'arquivo': 'arquivos/e.json',
      'estado': 'disponivel',
      'id': 'e1',
      'sha256': 'b' * 64,
      'tamanhoBytes': 10,
      ...extra,
    };
    final ordenado = {
      for (final chave in edital.keys.toList()..sort()) chave: edital[chave],
    };
    final payload = {
      'editais': [ordenado],
      'version': 1,
    };
    final assinatura = await algoritmo.sign(
      utf8.encode(jsonEncode(payload)),
      keyPair: chaves,
    );
    return CatalogoPremiumSecurity.validarCatalogo({
      'version': 1,
      'payload': payload,
      'signature': base64UrlEncode(assinatura.bytes),
    }, chavePublicaTeste: await chaves.extractPublicKey());
  }

  test('aceita mapa mental e áudio da origem própria', () async {
    final catalogo = await validar({
      'materiais': [
        _material('mapa_mental', 'arquivos/mapa.pdf'),
        _material('audio', 'https://api.tapiocageek.com.br/premium/a.mp3'),
      ],
    });

    expect(catalogo['editais'], hasLength(1));
  });

  for (final caso in <String, Object>{
    'tipo desconhecido': [_material('video', 'a.mp4')],
    'extensão trocada': [_material('audio', 'a.pdf')],
    'origem externa': [_material('audio', 'https://evil.example/a.mp3')],
    'sem lista': 'audio',
    'excesso': List.filled(51, _material('audio', 'a.mp3')),
  }.entries) {
    test('rejeita material: ${caso.key}', () async {
      await expectLater(
        validar({'materiais': caso.value}),
        throwsA(isA<FormatException>()),
      );
    });
  }

  test('edital pendente não pode trazer material', () async {
    await expectLater(
      validar({
        'estado': 'pendente',
        'materiais': [_material('audio', 'a.mp3')],
      }),
      throwsA(isA<FormatException>()),
    );
  });
}
