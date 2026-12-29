import 'package:flutter_test/flutter_test.dart';
import 'package:cronos_edital/servicos/similaridade_materias.dart';

SimilaridadeResultado _cmp(
  String a,
  String b, {
  List<String> ta = const [],
  List<String> tb = const [],
}) => SimilaridadeMaterias.comparar(
  nomeA: a,
  topicosA: ta,
  nomeB: b,
  topicosB: tb,
);

const _topicosPortugues = [
  'Compreensão e interpretação de textos',
  'Ortografia oficial',
  'Acentuação gráfica',
  'Classes de palavras',
  'Concordância verbal e nominal',
  'Regência verbal e nominal',
  'Crase',
  'Pontuação',
];

void main() {
  group('normalização e sinônimos de nome', () {
    test('ignora acento, caixa, pontuação e espaços', () {
      expect(_cmp('Matemática', '  matematica ').nome, 1.0);
      expect(
        _cmp('Direito Constitucional', 'DIREITO  CONSTITUCIONAL.').nome,
        1.0,
      );
    });

    test('Português equivale a Língua Portuguesa', () {
      expect(_cmp('Português', 'Língua Portuguesa').nome, 1.0);
      expect(_cmp('Port.', 'Língua Portuguesa').nome, 1.0);
    });

    test('Raciocínio Lógico equivale a Raciocínio Lógico-Matemático', () {
      expect(
        _cmp('Raciocínio Lógico', 'Raciocínio Lógico-Matemático').nome,
        1.0,
      );
    });

    test('Noções de Informática equivale a Informática Básica', () {
      expect(_cmp('Noções de Informática', 'Informática Básica').nome, 1.0);
    });

    test('abreviações: Dir. Const. equivale a Direito Constitucional', () {
      expect(_cmp('Dir. Const.', 'Direito Constitucional').nome, 1.0);
    });
  });

  group('matérias diferentes não podem ser confundidas', () {
    test('Direito Civil x Direito Penal', () {
      final r = _cmp('Direito Civil', 'Direito Penal');
      expect(r.score, lessThan(SimilaridadeMaterias.limiarSugestao));
    });

    test('Direito Penal x Direito Processual Penal', () {
      final r = _cmp('Direito Penal', 'Direito Processual Penal');
      expect(r.score, lessThan(SimilaridadeMaterias.limiarSugestao));
    });

    test('Matemática x Matemática Financeira (sem tópicos)', () {
      final r = _cmp('Matemática', 'Matemática Financeira');
      expect(r.score, lessThan(SimilaridadeMaterias.limiarSugestao));
    });

    test('Direito Administrativo x Direito Constitucional', () {
      final r = _cmp('Direito Administrativo', 'Direito Constitucional');
      expect(r.score, lessThan(SimilaridadeMaterias.limiarSugestao));
    });

    test('nome genérico igual com tópicos distintos não é sugerido', () {
      final r = _cmp(
        'Legislação Específica',
        'Legislação Específica',
        ta: ['Lei 8.112/90', 'Estatuto dos servidores', 'Regime jurídico'],
        tb: ['Código de trânsito', 'Resoluções do Contran', 'Sinalização'],
      );
      expect(r.score, lessThan(SimilaridadeMaterias.limiarSugestao));
    });
  });

  group('sugestão sem tópicos', () {
    test('nomes equivalentes são sugeridos', () {
      expect(
        _cmp('Português', 'Língua Portuguesa').score,
        greaterThanOrEqualTo(SimilaridadeMaterias.limiarSugestao),
      );
    });

    test('erro de digitação pequeno ainda é sugerido', () {
      expect(
        _cmp('Informatica', 'Infromática').score,
        greaterThanOrEqualTo(SimilaridadeMaterias.limiarSugestao),
      );
    });
  });

  group('tópicos reforçam a sugestão', () {
    test('mesmo conteúdo com nomes diferentes e muitos tópicos em comum', () {
      final r = _cmp(
        'Gramática',
        'Língua Portuguesa',
        ta: _topicosPortugues,
        tb: [..._topicosPortugues, 'Semântica'],
      );
      expect(
        r.score,
        greaterThanOrEqualTo(SimilaridadeMaterias.limiarSugestao),
      );
      expect(r.topicosEmComum, 8);
    });

    test('nome idêntico com tópicos parcialmente comuns é sugerido', () {
      final r = _cmp(
        'Direito Constitucional',
        'Direito Constitucional',
        ta: [
          'Princípios fundamentais',
          'Direitos e garantias fundamentais',
          'Organização do Estado',
          'Poder Legislativo',
        ],
        tb: [
          'Princípios fundamentais',
          'Direitos e garantias fundamentais',
          'Controle de constitucionalidade',
          'Remédios constitucionais',
        ],
      );
      expect(
        r.score,
        greaterThanOrEqualTo(SimilaridadeMaterias.limiarSugestao),
      );
    });

    test('nomes parecidos mas tópicos sem relação reduzem a confiança', () {
      final semTopicos = _cmp(
        'Matemática e Raciocínio Lógico',
        'Raciocínio Lógico',
      );
      final comTopicosDiferentes = _cmp(
        'Matemática e Raciocínio Lógico',
        'Raciocínio Lógico',
        ta: ['Equações', 'Funções', 'Geometria', 'Porcentagem'],
        tb: [
          'Proposições',
          'Tabela-verdade',
          'Argumentação',
          'Diagramas lógicos',
        ],
      );
      expect(comTopicosDiferentes.score, lessThan(semTopicos.score));
      expect(
        comTopicosDiferentes.score,
        lessThan(SimilaridadeMaterias.limiarSugestao),
      );
    });

    test('devolve motivo legível', () {
      final r = _cmp(
        'Português',
        'Língua Portuguesa',
        ta: _topicosPortugues,
        tb: _topicosPortugues,
      );
      expect(r.motivo, contains('8 de 8'));
    });
  });

  group('agrupamento', () {
    MateriaParaAgrupar m(
      String id,
      String concurso,
      String nome, [
      List<String> topicos = const [],
      String? vinculo,
    ]) => MateriaParaAgrupar(
      id: id,
      concursoId: concurso,
      nome: nome,
      topicos: topicos,
      vinculoId: vinculo,
    );

    test('agrupa equivalentes de editais diferentes', () {
      final grupos = SimilaridadeMaterias.agrupar([
        m('1', 'A', 'Português'),
        m('2', 'B', 'Língua Portuguesa'),
        m('3', 'C', 'Port.'),
        m('4', 'A', 'Direito Civil'),
      ]);
      expect(grupos, hasLength(1));
      expect(grupos.first.membros.map((e) => e.id).toSet(), {'1', '2', '3'});
    });

    test('nunca junta duas matérias do mesmo edital', () {
      final grupos = SimilaridadeMaterias.agrupar([
        m('1', 'A', 'Português'),
        m('2', 'A', 'Língua Portuguesa'),
        m('3', 'B', 'Português'),
      ]);
      for (final g in grupos) {
        final concursos = g.membros.map((e) => e.concursoId).toList();
        expect(concursos.toSet().length, concursos.length);
      }
    });

    test('ignora pares rejeitados pelo usuário', () {
      final grupos = SimilaridadeMaterias.agrupar(
        [m('1', 'A', 'Português'), m('2', 'B', 'Língua Portuguesa')],
        rejeitados: {SimilaridadeMaterias.chavePar('2', '1')},
      );
      expect(grupos, isEmpty);
    });

    test('não sugere o que já está vinculado', () {
      final grupos = SimilaridadeMaterias.agrupar([
        m('1', 'A', 'Português', const [], 'v1'),
        m('2', 'B', 'Língua Portuguesa', const [], 'v1'),
      ]);
      expect(grupos, isEmpty);
    });

    test('sugere ligar nova matéria a um vínculo já existente', () {
      final grupos = SimilaridadeMaterias.agrupar([
        m('1', 'A', 'Português', const [], 'v1'),
        m('2', 'B', 'Língua Portuguesa', const [], 'v1'),
        m('3', 'C', 'Português'),
      ]);
      expect(grupos, hasLength(1));
      expect(grupos.first.membros.map((e) => e.id).toSet(), {'1', '2', '3'});
    });

    test('ligação completa: não encadeia A~B e B~C se A e C divergem', () {
      final grupos = SimilaridadeMaterias.agrupar([
        m('1', 'A', 'Direito Penal'),
        m('2', 'B', 'Direito Penal e Processual Penal'),
        m('3', 'C', 'Direito Processual Penal'),
      ]);
      for (final g in grupos) {
        expect(g.membros.length, lessThan(3));
      }
    });
  });

  group('corpus de precisão (nomes reais de editais)', () {
    const iguais = <List<String>>[
      ['Língua Portuguesa', 'Português'],
      ['Língua Portuguesa', 'Portugues'],
      ['Português', 'Língua Portuguesa e Interpretação de Texto'],
      ['Raciocínio Lógico', 'Raciocínio Lógico e Matemático'],
      ['Raciocínio Lógico-Quantitativo', 'Raciocínio Lógico'],
      ['Informática', 'Noções de Informática'],
      ['Conhecimentos de Informática', 'Informática Básica'],
      ['Direito Constitucional', 'Dir. Constitucional'],
      ['Direito Administrativo', 'Dir. Administrativo'],
      ['Direito Administrativo', 'Direito Administrativo.'],
      ['Direitos Humanos', 'Direitos Humanos'],
      ['Atualidades', 'Atualidades'],
      ['Matemática', 'Matematica'],
      ['Legislação de Trânsito', 'Legislação de Transito'],
      ['Direito Tributário', 'Direito Tributario'],
      ['Contabilidade Geral', 'Contabilidade Geral'],
      ['Administração Pública', 'Administração Publica'],
      ['Conhecimentos Gerais', 'Conhecimentos Gerais'],
      ['Inglês', 'Ingles'],
      ['Estatística', 'Estatistica'],
    ];
    for (final par in iguais) {
      test('mesma matéria: ${par[0]} = ${par[1]}', () {
        expect(
          _cmp(par[0], par[1]).score,
          greaterThanOrEqualTo(SimilaridadeMaterias.limiarSugestao),
        );
      });
    }

    const diferentes = <List<String>>[
      ['Direito Civil', 'Direito Processual Civil'],
      ['Direito Penal', 'Direito Processual Penal'],
      ['Direito Constitucional', 'Direito Administrativo'],
      ['Direito Tributário', 'Direito Previdenciário'],
      ['Direito do Trabalho', 'Direito Processual do Trabalho'],
      ['Matemática', 'Matemática Financeira'],
      ['Matemática', 'Raciocínio Lógico'],
      ['Contabilidade Geral', 'Contabilidade Pública'],
      ['Contabilidade Pública', 'Contabilidade de Custos'],
      ['Administração Geral', 'Administração Pública'],
      ['Administração Pública', 'Administração Financeira e Orçamentária'],
      ['Informática', 'Matemática'],
      ['Português', 'Inglês'],
      ['Português', 'Espanhol'],
      ['Estatística', 'Matemática'],
      ['Física', 'Química'],
      ['Direito Eleitoral', 'Direito Empresarial'],
      ['Arquivologia', 'Biblioteconomia'],
      ['Economia', 'Economia do Setor Público'],
      ['Auditoria', 'Auditoria Governamental'],
    ];
    for (final par in diferentes) {
      test('matérias distintas: ${par[0]} != ${par[1]}', () {
        expect(
          _cmp(par[0], par[1]).score,
          lessThan(SimilaridadeMaterias.limiarSugestao),
        );
      });
    }
  });
}
