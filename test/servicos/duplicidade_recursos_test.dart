import 'package:cronos_edital/servicos/duplicidade_recursos.dart';
import 'package:cronos_edital/servicos/fonte_documentos.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> r(String id, String uri, String nome, int tam) => {
  'id': id,
  'nome': nome,
  'tipo': 'pdf',
  'caminhoLocal': uri,
  'tamanhoBytes': tam,
};

void main() {
  final lista = [
    r('r1', 'content://docs/a/1', 'Resumo.pdf', 1000),
    r('r2', 'content://docs/b/2', 'Outro.pdf', 2000),
    {
      'id': 'r3',
      'nome': 'Site',
      'tipo': 'link',
      'caminhoLocal': 'https://x.com',
    },
  ];

  test('mesmo uri é duplicidade exata', () {
    final d = DuplicidadeRecursos.procurar(
      lista,
      uri: 'content://docs/a/1',
      nome: 'qualquer.pdf',
      tamanho: 5,
    );
    expect(d!.exata, isTrue);
    expect(d.recurso['id'], 'r1');
  });

  test('uri diferente com mesmo nome e tamanho é provável', () {
    final d = DuplicidadeRecursos.procurar(
      lista,
      uri: 'content://outro/9',
      nome: 'RESUMO.PDF',
      tamanho: 1000,
    );
    expect(d!.exata, isFalse);
    expect(d.recurso['id'], 'r1');
  });

  test('mesmo nome com tamanho diferente não é duplicidade', () {
    expect(
      DuplicidadeRecursos.procurar(
        lista,
        uri: 'content://outro/9',
        nome: 'Resumo.pdf',
        tamanho: 999,
      ),
      isNull,
    );
  });

  test('tamanho desconhecido (0) não gera falso provável', () {
    expect(
      DuplicidadeRecursos.procurar(
        lista,
        uri: 'content://outro/9',
        nome: 'Resumo.pdf',
        tamanho: 0,
      ),
      isNull,
    );
  });

  test('links e itens sem uri são ignorados', () {
    expect(
      DuplicidadeRecursos.procurar(
        lista,
        uri: 'https://x.com',
        nome: 'Site',
        tamanho: 0,
      ),
      isNull,
    );
  });

  test('FonteDocumentos.ehUri reconhece só content://', () {
    expect(FonteDocumentos.ehUri('content://a/b'), isTrue);
    expect(FonteDocumentos.ehUri('/storage/emulated/0/x.pdf'), isFalse);
    expect(FonteDocumentos.ehUri(''), isFalse);
    expect(FonteDocumentos.ehUri(null), isFalse);
  });
}
