import 'package:cronos_edital/servicos/classificador_materia.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reais = <String, List<String>>{
    'Língua Portuguesa': [
      'Compreensão e interpretação de textos de gêneros variados',
      'Reconhecimento de tipos e gêneros textuais',
      'Domínio da ortografia oficial',
      'Domínio dos mecanismos de coesão textual',
      'Domínio da estrutura morfossintática do período',
      'Reescrita de frases e parágrafos do texto',
    ],
    'Raciocínio Lógico e Quantitativo': [
      'Estruturas lógicas',
      'Lógica de argumentação',
      'Lógica sentencial (ou proposicional)',
      'Lógica de primeira ordem',
      'Princípios de contagem e probabilidade',
      'Conjuntos',
      'Raciocínio lógico envolvendo problemas aritméticos, geométricos e matriciais',
    ],
    'Lógica de Programação': [
      'Construção de algoritmos',
      'Tipos de dados simples e estruturados',
      'Avaliação de expressões',
      'Funções pré-definidas',
      'Conceito de bloco de comandos',
      'Estruturas de controle, seleção, repetição e desvio',
      'Operadores e expressões',
      'Passagem de parâmetros',
    ],
    'Arquitetura de Software': [
      'Arquitetura de software',
      'Arquitetura de Aplicações',
      'Padrão arquitetural Model-View-Controller (MVC)',
      'Sistemas de N camadas',
      'Microsserviço',
      'Arquitetura orientada a eventos',
      'Refatoração e Modernização de aplicações',
      'APIs',
      'Arquitetura Cloud Native',
      'Padrões de design de software',
      'Técnicas de componentização de software',
      'Barramento de Serviços Corporativos (ESB)',
      'Interoperabilidade entre aplicações',
      'API Gateway',
      'Conceitos básicos sobre servidores de aplicações',
      'Conteinerização de Aplicação',
      'Frameworks de persistência de dados',
      'Mapeamento objeto-relacional',
      'Serviços de mensageria',
      'Padrões de comunicação e interoperabilidade',
      'Conceitos e ferramentas de DevOps',
      'Técnicas de Integração e Implantação Contínua de Código (CI/CD)',
      'Gerência de configuração de software (GIT)',
      'Integração contínua',
      'Arquitetura de Sistemas WEB e WEB Standards (W3C)',
      'Arquitetura de soluções Mobile',
      'Gestão de Ativos',
    ],
    'Engenharia de Software': [
      'Conceitos e técnicas do projeto de software',
      'Processo interativo e incremental',
      'Práticas ágeis de desenvolvimento de software',
      'Desenvolvimento orientado por comportamento (BDD)',
      'Desenvolvimento guiado por testes (TDD)',
      'Desenvolvimento guiado por testes de aceitação (ATDD)',
      'Elicitação e Gerenciamento de Requisitos',
      'Requisitos e Experiência do Usuário',
      'Histórias do usuário',
      'Critérios de Aceitação',
      'Prototipação',
      'Projeto centrado no usuário de software',
      'Storytelling',
      'Práticas ágeis',
      'Minimum Viable Product (MVP)',
      'Gerenciamento de produtos com métodos ágeis',
      'Testes de software',
      'Ferramentas para automatização de testes',
      'Análise por pontos de função',
    ],
    'Linguagens e Tecnologias de Programação': [
      'Características estruturais das linguagens de programação',
      'Orientação a objetos',
      'Threads',
      'Escalonamento',
      'Primitivas de sincronização e deadlocks',
      'Tratamento de exceções',
      'Java',
      'Spring Boot',
      '.Net Core',
      'Linguagens de desenvolvimento de interfaces ricas',
      'JavaScript',
      'Python',
      'Protocolo HTTP / HTTPs',
      'Desenvolvimento para plataforma mobile',
      'Técnicas de refatoração de software',
      'Tratamento do débito técnico',
      'Conceitos e noções de criptografia',
      'Robot Process Automation (RPA)',
      'Low/No Code',
      'Inteligência Artificial (IA)',
      'Machine Learning',
    ],
    'Bancos de Dados': [
      'Arquitetura de dados',
      'Modelagem de dados',
      'Abordagem relacional',
      'Normalização das estruturas de dados',
      'Integridade referencial',
      'Metadados',
      'Modelagem dimensional',
      'Avaliação de modelos de dados',
      'Técnicas de engenharia reversa para criação e atualização de modelos de dados',
      'Linguagem de consulta estruturada (SQL)',
      'Linguagem de definição de dados (DDL)',
      'Linguagem de manipulação de dados (DML)',
      'Sistema Gerenciador de Banco de Dados (SGBD)',
      'Propriedades de banco de dados',
      'Independência de dados',
      'Transações de bancos de dados',
      'Melhoria de performance de banco de dados',
      'Bancos de dados NoSQL',
      'Integração dos dados',
      'Qualidade de dados e gestão de dados mestres e de referência',
      'Data Lakes e Soluções para Big Data',
      'Construção de relatórios e dashboards interativos em ferramentas de BI',
      'Self BI',
      'Governança de dados',
      'Governança de dados utilizando metodologia do DAMA-DMBoK (Data Management Body of Knowledge)',
      'Noções de administração de SGBD',
    ],
    'Computação em Nuvem': [
      'Conceitos de computação em nuvem',
      'Componentes centrais da arquitetura em nuvem',
      'Características gerais de identidade, privacidade, conformidade e segurança na nuvem',
      'Infrastructure as Code (IaC)',
      'Automação',
    ],
  };
  group('com tópicos reais (BNB)', () {
    reais.forEach((nome, topicos) {
      test(
        nome,
        () => expect(
          ClassificadorMateria.nomePorTopicos(topicos),
          nome == 'Raciocínio Lógico e Quantitativo'
              ? 'Raciocínio Lógico'
              : nome,
        ),
      );
    });
  });
  test('sem pista clara devolve null', () {
    expect(
      ClassificadorMateria.nomePorTopicos(['Assunto 1', 'Assunto 2']),
      isNull,
    );
    expect(ClassificadorMateria.nomePorTopicos([]), isNull);
  });
  test('Direito Administrativo e Constitucional', () {
    expect(
      ClassificadorMateria.nomePorTopicos([
        'Atos administrativos',
        'Licitações e contratos',
        'Improbidade administrativa',
      ]),
      'Direito Administrativo',
    );
    expect(
      ClassificadorMateria.nomePorTopicos([
        'Direitos e garantias fundamentais',
        'Controle de constitucionalidade',
        'Poder Legislativo',
      ]),
      'Direito Constitucional',
    );
  });
  test('Economia e Estatística', () {
    expect(
      ClassificadorMateria.nomePorTopicos([
        'Microeconomia: teoria do consumidor',
        'Política monetária',
        'Inflação',
      ]),
      'Economia',
    );
    expect(
      ClassificadorMateria.nomePorTopicos([
        'Desvio padrão',
        'Teste de hipótese',
        'Regressão linear',
      ]),
      'Estatística',
    );
  });
}
