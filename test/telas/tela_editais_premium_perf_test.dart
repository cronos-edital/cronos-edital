import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guarda estrutural para as issues #23 e #24 em
/// lib/telas/tela_editais_premium.dart. Protege a ordem/forma do código
/// contra regressões que reintroduzam o bloqueio da primeira renderização
/// ou a consulta completa à tabela concursos.
void main() {
  const fonte = 'lib/telas/tela_editais_premium.dart';
  final texto = File(fonte).readAsStringSync();

  group('issue #23 — limpeza de duplicados não bloqueia a 1a renderização', () {
    test(
      '_iniciar dispara a limpeza sem esperar por ela antes do catálogo',
      () {
        final indiceIniciar = texto.indexOf('Future<void> _iniciar()');
        final indiceUnawaited = texto.indexOf(
          'unawaited(_executarLimpezaDuplicados())',
        );
        final indiceCarregarCatalogo = texto.indexOf(
          'await _carregarCatalogo();',
          indiceIniciar,
        );

        expect(indiceIniciar, greaterThanOrEqualTo(0));
        expect(
          indiceUnawaited,
          greaterThan(indiceIniciar),
          reason: 'a limpeza precisa ser disparada sem await bloqueante',
        );
        expect(
          indiceCarregarCatalogo,
          greaterThan(indiceUnawaited),
          reason:
              'o catálogo precisa ser carregado logo após disparar a '
              'limpeza, sem esperar o resultado dela',
        );
      },
    );

    test(
      '_executarLimpezaDuplicados preserva a chamada ao serviço de migração',
      () {
        expect(
          texto.contains('LimpezaDuplicadosService.executar('),
          isTrue,
          reason:
              'mover a chamada para outro método não pode remover o efeito '
              'da migração de duplicados',
        );
        expect(texto.contains('removerDoSqlite: (id, materiaIds) =>'), isTrue);
      },
    );
  });

  group('issue #24 — sem consulta completa à tabela concursos só por ids', () {
    test(
      'nenhum caminho da tela usa getConcursos() para checar instalados',
      () {
        expect(
          texto.contains('getConcursos()'),
          isFalse,
          reason:
              'getConcursos() traz todas as colunas; usar getConcursosIds() '
              'quando só o id importa',
        );
      },
    );

    test('os três caminhos de checagem usam a consulta projetada por id', () {
      final ocorrencias = RegExp(
        'getConcursosIds\\(\\)',
      ).allMatches(texto).length;

      expect(
        ocorrencias,
        greaterThanOrEqualTo(3),
        reason:
            '_popularItens, _instalar e _importarConcursoCompleto devem '
            'todos usar a projeção por id',
      );
    });
  });
}
