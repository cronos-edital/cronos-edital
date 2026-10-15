import 'package:test/test.dart';

import 'package:ferramenta_gerar_licenca/editais.dart';

void main() {
  group('cadastro de editais', () {
    test('aceita um edital completo com imagem', () {
      final edital = EditalRegistro.fromMapa({
        'titulo': 'Analista de Sistemas - TJPI',
        'orgao': 'Tribunal de Justiça do Piauí',
        'banca': 'CESPE',
        'cargo': 'Analista de Sistemas',
        'ano': '2026',
        'descricao': 'Edital 01/2026',
        'pasta': 'Analista de Sistemas (TJPI)',
        'arquivo': 'Analista de Sistemas (TJPI)/edital.json',
        'imagem': 'Analista de Sistemas (TJPI)/capa.png',
        'premium': 'true',
        'salario': 'R\$ 9.000,00',
        'materias': 'Português, Direito Administrativo',
      });

      expect(edital.id, isNotEmpty);
      expect(edital.titulo, 'Analista de Sistemas - TJPI');
      expect(edital.orgao, 'Tribunal de Justiça do Piauí');
      expect(edital.premium, isTrue);
      expect(edital.arquivoRelativo, 'Analista de Sistemas (TJPI)/edital.json');
      expect(edital.imagemRelativa, 'Analista de Sistemas (TJPI)/capa.png');
      expect(edital.paraMapa()['premium'], 'true');
      expect(edital.salario, 'R\$ 9.000,00');
      expect(edital.materias, 'Português, Direito Administrativo');
    });

    test('idExistente preserva o id ao editar, mesmo com o título mudando', () {
      final original = EditalRegistro.fromMapa({
        'titulo': 'Prefeitura de Exemplo',
        'pasta': 'prefeitura-exemplo',
      });

      final editado = EditalRegistro.fromMapa({
        'titulo': 'Prefeitura de Exemplo - Retificado',
        'pasta': 'prefeitura-exemplo',
      }, idExistente: original.id);

      expect(editado.id, original.id);
      expect(editado.titulo, 'Prefeitura de Exemplo - Retificado');

      // Sem idExistente, o mesmo título novo geraria outro id --
      // confirma que a preservação não é um acaso de hashing.
      final semPreservar = EditalRegistro.fromMapa({
        'titulo': 'Prefeitura de Exemplo - Retificado',
        'pasta': 'prefeitura-exemplo',
      });
      expect(semPreservar.id, isNot(original.id));
    });

    test('normaliza e-mail ausente sem quebrar a leitura', () {
      final edital = EditalRegistro.fromMapa({'titulo': 'Edital sem e-mail'});

      expect(edital.premium, isFalse);
      expect(edital.ano, isNotEmpty);
      expect(edital.pasta, isNotEmpty);
    });

    test('recusa título vazio', () {
      expect(
        () => EditalRegistro.fromMapa({'titulo': '   '}),
        throwsArgumentError,
      );
    });

    test('recusa travessia de diretório na pasta', () {
      expect(
        () => EditalRegistro.fromMapa({'titulo': 'X', 'pasta': '../../etc'}),
        throwsArgumentError,
      );
    });

    test('recusa origem absoluta na pasta', () {
      expect(
        () => EditalRegistro.fromMapa({
          'titulo': 'X',
          'pasta': 'https://exemplo.test',
        }),
        throwsArgumentError,
      );
    });

    test('recusa extensão de arquivo não permitida', () {
      expect(
        () => EditalRegistro.fromMapa({
          'titulo': 'X',
          'arquivo': 'pasta/cobranca.exe',
        }),
        throwsArgumentError,
      );
    });

    test('recusa imagem com extensão não permitida', () {
      expect(
        () => EditalRegistro.fromMapa({
          'titulo': 'X',
          'imagem': 'pasta/capa.svg',
        }),
        throwsArgumentError,
      );
    });

    test('gera id estável a partir do título e da pasta', () {
      final a = EditalRegistro.fromMapa({
        'titulo': 'Agente de Polícia',
        'pasta': 'Agente de Polícia (PF)',
      });
      final b = EditalRegistro.fromMapa({
        'titulo': 'Agente de Polícia',
        'pasta': 'Agente de Polícia (PF)',
      });
      final c = EditalRegistro.fromMapa({
        'titulo': 'Agente de Polícia Civil',
        'pasta': 'Agente de Polícia (PF)',
      });

      expect(a.id, b.id);
      expect(a.id, isNot(c.id));
      expect(a.id, matches(RegExp(r'^[a-z0-9-]{6,}$')));
    });

    test(
      'ano inválido cai no padrão em vez de ser gravado como texto livre',
      () {
        final edital = EditalRegistro.fromMapa({
          'titulo': 'X',
          'ano': 'ano passado',
        });

        expect(edital.ano, isNot('ano passado'));
        expect(edital.ano, matches(RegExp(r'^(19|20)\d{2}$')));
      },
    );
  });
}
