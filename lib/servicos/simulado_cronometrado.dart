import 'dart:math';

import '../domain/models/materia.dart';
import '../domain/models/simulado.dart';
import '../modelos/questao.dart';

/// Montagem e correção do simulado cronometrado (issue #36).
///
/// Regras em `docs/questoes/simulado-cronometrado.md`. O resultado vira um
/// [Simulado] comum, então o dashboard de simulados existente calcula as
/// estatísticas sem lógica nova.

/// Normaliza nomes de matéria para comparar sem acento, caixa ou espaços.
String normalizarMateria(String nome) {
  const comAcento = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const semAcento = 'aaaaaeeeeiiiiooooouuuucn';
  final minusculo = nome.trim().toLowerCase();
  final buffer = StringBuffer();
  for (final rune in minusculo.runes) {
    final char = String.fromCharCode(rune);
    final i = comAcento.indexOf(char);
    buffer.write(i >= 0 ? semAcento[i] : char);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

class QuestaoSimulado {
  const QuestaoSimulado({required this.questao, required this.materiaId});

  final Questao questao;
  final String materiaId;
}

class MontagemSimulado {
  const MontagemSimulado({required this.questoes, required this.faltando});

  /// Questões agrupadas por matéria, na ordem das matérias do concurso.
  final List<QuestaoSimulado> questoes;

  /// Matéria (id) → quantas questões faltam no banco para a quantidade
  /// pedida. Vazio quando o simulado pode começar.
  final Map<String, int> faltando;

  bool get completa => faltando.isEmpty && questoes.isNotEmpty;
}

/// Sorteia, para cada matéria, a quantidade pedida em [quantidades]
/// (id da matéria → número de questões). [banca] vazia aceita todas.
MontagemSimulado montarSimulado({
  required List<Questao> banco,
  required List<Materia> materias,
  required Map<String, int> quantidades,
  String banca = '',
  Random? random,
}) {
  final sorteio = random ?? Random();
  final bancaNormalizada = normalizarMateria(banca);
  final porMateria = <String, List<Questao>>{};
  for (final questao in banco) {
    if (bancaNormalizada.isNotEmpty &&
        normalizarMateria(questao.banca) != bancaNormalizada) {
      continue;
    }
    porMateria
        .putIfAbsent(normalizarMateria(questao.materia), () => [])
        .add(questao);
  }

  final ordenadas = [...materias]
    ..sort((a, b) => (a.ordem ?? 1 << 30).compareTo(b.ordem ?? 1 << 30));
  final questoes = <QuestaoSimulado>[];
  final faltando = <String, int>{};
  for (final materia in ordenadas) {
    final pedidas = quantidades[materia.id] ?? 0;
    if (pedidas <= 0) continue;
    final disponiveis = [...?porMateria[normalizarMateria(materia.nome)]]
      ..shuffle(sorteio);
    if (disponiveis.length < pedidas) {
      faltando[materia.id] = pedidas - disponiveis.length;
    }
    for (final questao in disponiveis.take(pedidas)) {
      questoes.add(QuestaoSimulado(questao: questao, materiaId: materia.id));
    }
  }
  return MontagemSimulado(questoes: questoes, faltando: faltando);
}

/// Quantas questões do banco existem para cada matéria (id), com o mesmo
/// critério de [montarSimulado].
Map<String, int> questoesDisponiveis({
  required List<Questao> banco,
  required List<Materia> materias,
  String banca = '',
}) {
  final bancaNormalizada = normalizarMateria(banca);
  final contagem = <String, int>{};
  for (final questao in banco) {
    if (bancaNormalizada.isNotEmpty &&
        normalizarMateria(questao.banca) != bancaNormalizada) {
      continue;
    }
    final chave = normalizarMateria(questao.materia);
    contagem[chave] = (contagem[chave] ?? 0) + 1;
  }
  return {
    for (final m in materias) m.id: contagem[normalizarMateria(m.nome)] ?? 0,
  };
}

class CorrecaoSimulado {
  const CorrecaoSimulado({
    required this.acertos,
    required this.total,
    required this.notaGeral,
    required this.notasPorMateria,
  });

  final int acertos;
  final int total;

  /// Percentual de acertos, de 0 a 100, com uma casa decimal.
  final double notaGeral;

  /// Matéria (id) → percentual de acertos.
  final Map<String, double> notasPorMateria;
}

double _percentual(int acertos, int total) =>
    total == 0 ? 0 : (acertos * 1000 / total).round() / 10;

/// Corrige [respostas] (posição da questão → alternativa escolhida).
/// Questão sem resposta conta como erro.
CorrecaoSimulado corrigirSimulado(
  List<QuestaoSimulado> questoes,
  Map<int, int> respostas,
) {
  var acertos = 0;
  final acertosMateria = <String, int>{};
  final totalMateria = <String, int>{};
  for (var i = 0; i < questoes.length; i++) {
    final item = questoes[i];
    totalMateria[item.materiaId] = (totalMateria[item.materiaId] ?? 0) + 1;
    if (respostas[i] == item.questao.gabarito) {
      acertos++;
      acertosMateria[item.materiaId] =
          (acertosMateria[item.materiaId] ?? 0) + 1;
    }
  }
  return CorrecaoSimulado(
    acertos: acertos,
    total: questoes.length,
    notaGeral: _percentual(acertos, questoes.length),
    notasPorMateria: {
      for (final entry in totalMateria.entries)
        entry.key: _percentual(acertosMateria[entry.key] ?? 0, entry.value),
    },
  );
}

/// Converte a correção no [Simulado] gravado com os demais simulados.
Simulado simuladoDaCorrecao({
  required String id,
  required String concursoId,
  required String nome,
  required DateTime data,
  required CorrecaoSimulado correcao,
  required Duration duracao,
  required Duration tempoUsado,
  String banca = '',
}) {
  return Simulado(
    id: id,
    concursoId: concursoId,
    nome: nome,
    criadoEm: data,
    notaGeral: correcao.notaGeral,
    notasPorMateria: correcao.notasPorMateria,
    observacoes:
        '${correcao.acertos} de ${correcao.total} questões em '
        '${tempoUsado.inMinutes} de ${duracao.inMinutes} min'
        '${banca.isEmpty ? '' : ' ($banca)'}',
    extras: {
      'origem': 'cronometrado',
      'acertos': correcao.acertos,
      'total': correcao.total,
      'duracaoMinutos': duracao.inMinutes,
      'tempoUsadoSegundos': tempoUsado.inSeconds,
      if (banca.isNotEmpty) 'banca': banca,
    },
  );
}
