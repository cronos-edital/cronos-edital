import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/catalogo_premium_security.dart';

/// Chave efêmera que assinou a fixture; a privada foi descartada.
final _chaveDaFixture = SimplePublicKey(
  base64Url.decode('ShHCv8xVhV0RkETw_4mauzeCjK_21ZAUUIte8skYsgw='),
  type: KeyPairType.ed25519,
);

void main() {
  test('rejeita catálogo sem envelope assinado e versionado', () async {
    expect(
      () => CatalogoPremiumSecurity.validarCatalogo({
        'version': 1,
        'payload': {'version': 1, 'editais': []},
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('não instala arquivo de catálogo legado válido para listagem', () async {
    final legado = {
      'editais': [
        {
          'id': 'edital-legado',
          'titulo': 'Edital legado',
          'arquivo': 'arquivos/edital.json',
        },
      ],
    };
    final bytes = Uint8List.fromList(
      '{"type":"concursotrack_single_export","concurso":{"nome":"Edital"},"materias":[{"nome":"Direito"}]}'
          .codeUnits,
    );
    expect(
      (await CatalogoPremiumSecurity.validarCatalogoParaListagem(
        legado,
      ))['editais'],
      hasLength(1),
    );
    expect(
      () => CatalogoPremiumSecurity.validarArquivoDoCatalogo(
        legado,
        id: 'edital-legado',
        bytes: bytes,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('cache com flag assinada falsa não permite importar legado', () async {
    final cache = {
      'editais': [
        {
          'id': 'edital-legado',
          'arquivo': 'arquivos/edital.json',
          'sha256': '0' * 64,
          'tamanhoBytes': 2,
        },
      ],
    };
    expect(
      () => CatalogoPremiumSecurity.validarArquivoDoCatalogo(
        cache,
        id: 'edital-legado',
        bytes: Uint8List.fromList([1, 2]),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'envelope com assinatura inválida não permite importar arquivo',
    () async {
      final envelope = {
        'version': 1,
        'payload': {
          'version': 1,
          'editais': [
            {
              'id': 'edital-invalido',
              'arquivo': 'arquivos/edital.json',
              'sha256': '0' * 64,
              'tamanhoBytes': 2,
            },
          ],
        },
        'signature': '${'A' * 86}==',
      };
      expect(
        () => CatalogoPremiumSecurity.validarArquivoDoCatalogo(
          envelope,
          id: 'edital-invalido',
          bytes: Uint8List.fromList([1, 2]),
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    'instala somente arquivo presente em catálogo assinado íntegro',
    () async {
      final arquivo = Uint8List.fromList(
        utf8.encode('{"concurso":{"nome":"Teste"}}'),
      );
      final hash = sha256.convert(arquivo).toString();
      final payload = <String, dynamic>{
        'version': 1,
        'editais': [
          {
            'id': 'edital-assinado',
            'estado': 'disponivel',
            'arquivo': 'arquivos/edital.json',
            'sha256': hash,
            'tamanhoBytes': arquivo.length,
          },
        ],
      };
      final algoritmo = Ed25519();
      final par = await algoritmo.newKeyPair();
      final chave = await par.extractPublicKey();
      // Canonicalização do contrato: chaves ordenadas em cada mapa.
      final canonico =
          '{"editais":[{"arquivo":"arquivos/edital.json",'
          '"estado":"disponivel","id":"edital-assinado","sha256":"$hash",'
          '"tamanhoBytes":${arquivo.length}}],"version":1}';
      final assinatura = await algoritmo.sign(
        utf8.encode(canonico),
        keyPair: par,
      );
      final envelope = {
        'version': 1,
        'payload': payload,
        'signature': base64Url.encode(assinatura.bytes),
      };
      expect(
        (await CatalogoPremiumSecurity.validarArquivoDoCatalogo(
          envelope,
          id: 'edital-assinado',
          bytes: arquivo,
          chavePublicaTeste: chave,
        ))['concurso'],
        {'nome': 'Teste'},
      );
      expect(
        () => CatalogoPremiumSecurity.validarArquivoDoCatalogo(
          envelope,
          id: 'outro-edital',
          bytes: arquivo,
          chavePublicaTeste: chave,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CatalogoPremiumSecurity.validarArquivoDoCatalogo(
          envelope,
          id: 'edital-assinado',
          bytes: Uint8List.fromList(utf8.encode('arquivo adulterado')),
          chavePublicaTeste: chave,
        ),
        throwsA(isA<FormatException>()),
      );
      final adulterado =
          jsonDecode(jsonEncode(envelope)) as Map<String, dynamic>;
      (adulterado['payload'] as Map<String, dynamic>)['editais'] = [];
      expect(
        () => CatalogoPremiumSecurity.validarArquivoDoCatalogo(
          adulterado,
          id: 'edital-assinado',
          bytes: arquivo,
          chavePublicaTeste: chave,
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('catálogo assinado lista pendente mas não permite instalá-lo', () async {
    final payload = <String, dynamic>{
      'version': 1,
      'editais': [
        {
          'id': 'preservado',
          'titulo': 'Edital histórico',
          'estado': 'pendente',
        },
      ],
    };
    final par = await Ed25519().newKeyPair();
    final envelope = {
      'version': 1,
      'payload': payload,
      'signature': base64Url.encode(
        (await Ed25519().sign(
          utf8.encode(
            '{"editais":[{"estado":"pendente","id":"preservado","titulo":"Edital histórico"}],"version":1}',
          ),
          keyPair: par,
        )).bytes,
      ),
    };
    final chave = await par.extractPublicKey();
    expect(
      (await CatalogoPremiumSecurity.validarCatalogo(
        envelope,
        chavePublicaTeste: chave,
      ))['editais'],
      hasLength(1),
    );
    expect(
      () => CatalogoPremiumSecurity.validarItemParaInstalacao(
        envelope,
        id: 'preservado',
        chavePublicaTeste: chave,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejeita IDs duplicados no manifesto assinado', () async {
    final par = await Ed25519().newKeyPair();
    final payload = <String, dynamic>{
      'version': 1,
      'editais': [
        {'id': 'igual', 'estado': 'pendente'},
        {'id': 'igual', 'estado': 'pendente'},
      ],
    };
    final envelope = {
      'version': 1,
      'payload': payload,
      'signature': base64Url.encode(
        (await Ed25519().sign(
          utf8.encode(
            '{"editais":[{"estado":"pendente","id":"igual"},{"estado":"pendente","id":"igual"}],"version":1}',
          ),
          keyPair: par,
        )).bytes,
      ),
    };
    final chave = await par.extractPublicKey();
    expect(
      () => CatalogoPremiumSecurity.validarCatalogo(
        envelope,
        chavePublicaTeste: chave,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('valida os 116 registros pendentes de um catálogo assinado', () async {
    final bytes = await File(
      'test/fixtures/catalogo_premium_signed_fixture.json',
    ).readAsBytes();
    final catalogo = await CatalogoPremiumSecurity.validarCatalogo(
      jsonDecode(utf8.decode(bytes)),
      tamanhoResposta: bytes.length,
      chavePublicaTeste: _chaveDaFixture,
    );
    expect(catalogo['editais'], hasLength(116));
    expect(
      (catalogo['editais'] as List).map((item) => item['id']).toSet(),
      hasLength(116),
    );
    for (final item in catalogo['editais'] as List) {
      expect(item['estado'], 'pendente');
      expect(
        () => CatalogoPremiumSecurity.validarItemParaInstalacao(
          jsonDecode(utf8.decode(bytes)),
          id: item['id'] as String,
          chavePublicaTeste: _chaveDaFixture,
        ),
        throwsA(isA<FormatException>()),
      );
    }
  });

  test('rejeita arquivo cujo hash não corresponde ao catálogo', () async {
    expect(
      () => CatalogoPremiumSecurity.validarArquivo(
        Uint8List.fromList('conteúdo adulterado'.codeUnits),
        sha256Esperado:
            '0000000000000000000000000000000000000000000000000000000000000000',
        tamanhoEsperado: 'conteúdo adulterado'.length,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejeita arquivo acima do tamanho declarado', () async {
    expect(
      () => CatalogoPremiumSecurity.validarArquivo(
        Uint8List.fromList([1, 2]),
        sha256Esperado:
            '0000000000000000000000000000000000000000000000000000000000000000',
        tamanhoEsperado: 1,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('aceita catálogo legado somente para listagem', () async {
    final catalogo = await CatalogoPremiumSecurity.validarCatalogoParaListagem({
      'atualizadoEm': '2026-09-14T20:26:19.662Z',
      'editais': [
        {
          'id': 'edital-legado',
          'titulo': 'Edital legado',
          'arquivo': 'arquivos/edital.json',
        },
      ],
    });

    expect(catalogo['editais'], hasLength(1));
    expect(
      () => CatalogoPremiumSecurity.validarCatalogo(catalogo),
      throwsA(isA<FormatException>()),
    );
  });

  test('listagem legada rejeita origem externa', () async {
    expect(
      () => CatalogoPremiumSecurity.validarCatalogoParaListagem({
        'editais': [
          {
            'id': 'edital-invalido',
            'arquivo': 'https://example.com/edital.json',
          },
        ],
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'listagem legada rejeita repositório GitHub fora da distribuição oficial',
    () async {
      expect(
        () => CatalogoPremiumSecurity.validarCatalogoParaListagem({
          'editais': [
            {
              'id': 'edital-invalido',
              'arquivo':
                  'https://raw.githubusercontent.com/outra-org/outro-repo/main/edital.json',
            },
          ],
        }),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('listagem legada aceita o painel único do Cronos Edital', () async {
    final catalogo = await CatalogoPremiumSecurity.validarCatalogoParaListagem({
      'atualizadoEm': '2026-09-30T13:19:04.000Z',
      'editais': [
        {
          'id': 'edital-painel',
          'titulo': 'Edital do painel',
          'arquivo': 'https://api.tapiocageek.com.br/Pasta/edital.json',
        },
      ],
    });
    expect(catalogo['editais'], hasLength(1));
  });

  test(
    'listagem legada rejeita domínio fora do painel e da origem oficial',
    () async {
      expect(
        () => CatalogoPremiumSecurity.validarCatalogoParaListagem({
          'editais': [
            {
              'id': 'edital-indevido',
              'arquivo': 'https://cronos-editais.vercel.app/catalog.json',
            },
          ],
        }),
        throwsA(isA<FormatException>()),
      );
    },
  );
}
