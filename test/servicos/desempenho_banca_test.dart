import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/desempenho_banca_service.dart';

void main() {
  final concursos = [
    {'id': 'k1', 'banca': 'FGV'},
    {'id': 'k2', 'banca': 'Cebraspe'},
  ];
  final materias = [
    {'id': 'm1', 'concursoId': 'k1', 'nome': 'Português'},
    {'id': 'm2', 'concursoId': 'k1', 'nome': 'Direito'},
    {'id': 'm3', 'concursoId': 'k2', 'nome': 'Português'},
  ];
  final topicos = [
    {'id': 't1', 'materiaId': 'm1', 'nome': 'Crase'},
    {'id': 't2', 'materiaId': 'm2', 'nome': 'Atos'},
    {'id': 't3', 'materiaId': 'm3', 'nome': 'Crase'},
  ];
  final questoes = [
    {
      'concursoId': 'k1',
      'materiaId': 'm1',
      'topicoId': 't1',
      'resolvidas': 10,
      'acertos': 3,
      'data': '2026-05-01',
    },
    {
      'concursoId': 'k1',
      'materiaId': 'm2',
      'topicoId': 't2',
      'resolvidas': 10,
      'acertos': 9,
      'data': '2026-06-01',
    },
    {
      'concursoId': 'k2',
      'materiaId': 'm3',
      'topicoId': 't3',
      'resolvidas': 4,
      'acertos': 4,
      'data': '2026-06-10',
    },
    {'concursoId': 'k1', 'materiaId': 'm1', 'resolvidas': 5, 'acertos': 9},
  ];
  final simulados = [
    {
      'concursoId': 'k1',
      'criadoEm': '2026-06-02',
      'total': 20,
      'acertos': 10,
      'banca': 'FGV',
    },
    {'concursoId': 'k2', 'criadoEm': '2026-06-03', 'total': 10, 'acertos': 7},
    {'concursoId': 'k2', 'criadoEm': '2026-06-03', 'pct': 70},
  ];
  final caderno = [
    {'concursoId': 'k1', 'materia': 'Direito', 'topico': 'Prazos', 'erros': 3},
    {'concursoId': 'k1', 'materia': 'Português', 'topico': 'Crase', 'erros': 2},
  ];

  test('agrega por banca, banca x matéria e assunto', () {
    final d = calcularDesempenhoBanca(
      concursos: concursos,
      materias: materias,
      topicos: topicos,
      questoes: questoes,
      simulados: simulados,
      cadernoErros: caderno,
    );
    // FGV: 10 + 10 + 5 (acertos limitados a 5) + simulado 20.
    expect(d.porBanca['FGV']!.resolvidas, 45);
    expect(d.porBanca['FGV']!.acertos, 3 + 9 + 5 + 10);
    expect(d.porBanca['Cebraspe']!.resolvidas, 14);
    expect(d.porBancaMateria['FGV']!['Português']!.resolvidas, 15);
    expect(d.porBancaMateria['FGV']!['Simulados']!.resolvidas, 20);
    expect(
      d.porAssunto['Português › Crase']!.resolvidas,
      14,
      reason: 'mesmo nome em concursos diferentes soma no assunto',
    );
    expect(d.tendenciaMensal['FGV']!.keys.toSet(), {'2026-05', '2026-06'});
  });

  test('pontos fracos: menor índice primeiro, inclui caderno de erros', () {
    final d = calcularDesempenhoBanca(
      concursos: concursos,
      materias: materias,
      topicos: topicos,
      questoes: questoes,
      simulados: simulados,
      cadernoErros: caderno,
      concursoId: 'k1',
    );
    // Prazos: (0+1)/(0+3+2)=0,20 < Crase: (3+1)/(10+2+2)=0,29.
    expect(d.pontosFracos.map((p) => p.topico).take(2), ['Prazos', 'Crase']);
    final crase = d.pontosFracos[1];
    expect(crase.errosNoCaderno, 2);
    expect(crase.materiaId, 'm1');
    final prazos = d.pontosFracos.where((p) => p.topico == 'Prazos').single;
    expect(prazos.placar.resolvidas, 0);
    expect(prazos.materiaId, 'm2');
    expect(d.pontosFracos.length, lessThanOrEqualTo(5));
    expect(d.porBanca.keys, ['FGV']);
  });

  test('filtro de período ignora registros sem data', () {
    final d = calcularDesempenhoBanca(
      concursos: concursos,
      materias: materias,
      topicos: topicos,
      questoes: questoes,
      simulados: simulados,
      desde: DateTime(2026, 6, 1),
    );
    expect(d.porBanca['FGV']!.resolvidas, 10 + 20);
    expect(d.porBanca['Cebraspe']!.resolvidas, 4 + 10);
  });

  test('desempenho com milhares de registros é rápido', () {
    final muitas = [
      for (var i = 0; i < 20000; i++)
        {
          'concursoId': 'k1',
          'materiaId': 'm${i % 2 + 1}',
          'topicoId': 't${i % 2 + 1}',
          'resolvidas': 5,
          'acertos': i % 6,
          'data': '2026-0${i % 9 + 1}-10',
        },
    ];
    final sw = Stopwatch()..start();
    final d = calcularDesempenhoBanca(
      concursos: concursos,
      materias: materias,
      topicos: topicos,
      questoes: muitas,
      simulados: const [],
    );
    sw.stop();
    expect(d.porBanca['FGV']!.resolvidas, 100000);
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });
}
