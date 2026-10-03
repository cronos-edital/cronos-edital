import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/catalogo_premium_security.dart';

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
          'arquivo': 'https://cronoseditais.vercel.app/Pasta/edital.json',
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

  test('aceita arquivo legado completo dentro do limite', () async {
    final dados = await CatalogoPremiumSecurity.validarArquivoLegado(
      Uint8List.fromList(
        '{"type":"concursotrack_single_export","concurso":{"nome":"Edital"},"materias":[{"nome":"Direito"}]}'
            .codeUnits,
      ),
    );

    expect(dados['type'], 'concursotrack_single_export');
  });

  test(
    'rejeita arquivo legado sem schema completo antes da importação',
    () async {
      expect(
        () => CatalogoPremiumSecurity.validarArquivoLegado(
          Uint8List.fromList(
            '{"type":"concursotrack_single_export","concurso":{"nome":"Edital"}}'
                .codeUnits,
          ),
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('rejeita arquivo legado acima do limite', () async {
    expect(
      () => CatalogoPremiumSecurity.validarArquivoLegado(
        Uint8List.fromList('{}'.codeUnits),
        tamanhoResposta: CatalogoPremiumSecurity.tamanhoMaximoArquivo + 1,
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
