import '../agenda/evento_concurso.dart' show parseDia;

/// Acertos/resolvidas agregados.
class Placar {
  Placar([this.resolvidas = 0, this.acertos = 0]);

  int resolvidas;
  int acertos;

  void somar(int r, int a) {
    resolvidas += r;
    acertos += a.clamp(0, r);
  }

  double? get taxa => resolvidas == 0 ? null : acertos / resolvidas;

  /// Taxa suavizada (prior Beta(1,1)) para ordenar sem favorecer amostras
  /// minúsculas.
  double get taxaSuavizada => (acertos + 1) / (resolvidas + 2);
}

class PontoFraco {
  const PontoFraco({
    required this.topicoId,
    required this.topico,
    required this.materiaId,
    required this.materia,
    required this.placar,
    required this.errosNoCaderno,
  });

  final String? topicoId;
  final String topico;
  final String? materiaId;
  final String materia;
  final Placar placar;
  final int errosNoCaderno;

  /// Menor = mais fraco. Cada erro no caderno pesa como uma questão errada.
  double get indice =>
      (placar.acertos + 1) / (placar.resolvidas + errosNoCaderno + 2);
}

class DesempenhoBanca {
  const DesempenhoBanca({
    required this.porBanca,
    required this.porBancaMateria,
    required this.porAssunto,
    required this.tendenciaMensal,
    required this.pontosFracos,
  });

  /// banca -> placar.
  final Map<String, Placar> porBanca;

  /// banca -> matéria -> placar.
  final Map<String, Map<String, Placar>> porBancaMateria;

  /// "Matéria › Tópico" -> placar.
  final Map<String, Placar> porAssunto;

  /// banca -> mês (AAAA-MM) -> placar.
  final Map<String, Map<String, Placar>> tendenciaMensal;

  /// Até 5 assuntos mais fracos.
  final List<PontoFraco> pontosFracos;
}

const _semBanca = 'Sem banca';

DateTime? _dataDe(Map r) =>
    parseDia(r['data'] ?? r['createdAt'] ?? r['criadoEm'] ?? r['dataHora']);

String _mes(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

/// Calcula o desempenho a partir dos dados locais (issue #77).
///
/// Fontes: registros de questões resolvidas (`ct_questoes`, banca do
/// concurso), simulados (`ct_simulados`, banca do simulado ou do concurso)
/// e o caderno de erros. [desde] filtra por período (registros sem data só
/// entram quando [desde] é nulo).
DesempenhoBanca calcularDesempenhoBanca({
  required List<Map<String, dynamic>> concursos,
  required List<Map<String, dynamic>> materias,
  required List<Map<String, dynamic>> topicos,
  required List<Map<String, dynamic>> questoes,
  required List<Map<String, dynamic>> simulados,
  List<Map<String, dynamic>> cadernoErros = const [],
  DateTime? desde,
  String? concursoId,
  int minimoResolvidasPontoFraco = 5,
}) {
  final bancaConcurso = {
    for (final c in concursos)
      c['id']?.toString() ?? '': (c['banca'] ?? '').toString().trim(),
  };
  final materiaNome = {
    for (final m in materias)
      m['id']?.toString() ?? '': (m['nome'] ?? 'Matéria').toString(),
  };
  final topicoInfo = {
    for (final t in topicos)
      t['id']?.toString() ?? '': (
        nome: (t['nome'] ?? 'Tópico').toString(),
        materiaId: t['materiaId']?.toString(),
      ),
  };

  bool dentro(Map r) {
    if (concursoId != null && r['concursoId']?.toString() != concursoId) {
      return false;
    }
    if (desde == null) return true;
    final d = _dataDe(r);
    return d != null && !d.isBefore(desde);
  }

  String bancaDe(Map r) {
    final propria =
        (r['banca'] ?? (r['extras'] is Map ? r['extras']['banca'] : null) ?? '')
            .toString()
            .trim();
    if (propria.isNotEmpty) return propria;
    final b = bancaConcurso[r['concursoId']?.toString()] ?? '';
    return b.isEmpty ? _semBanca : b;
  }

  final porBanca = <String, Placar>{};
  final porBancaMateria = <String, Map<String, Placar>>{};
  final porAssunto = <String, Placar>{};
  final porTopicoId = <String, Placar>{};
  final tendencia = <String, Map<String, Placar>>{};

  void registrar(
    Map r,
    String banca,
    String? materiaId,
    String? materiaN,
    int res,
    int ac,
  ) {
    if (res <= 0) return;
    porBanca.putIfAbsent(banca, Placar.new).somar(res, ac);
    final mn = materiaN ?? materiaNome[materiaId] ?? 'Matéria';
    porBancaMateria
        .putIfAbsent(banca, () => {})
        .putIfAbsent(mn, Placar.new)
        .somar(res, ac);
    final d = _dataDe(r);
    if (d != null) {
      tendencia
          .putIfAbsent(banca, () => {})
          .putIfAbsent(_mes(d), Placar.new)
          .somar(res, ac);
    }
  }

  for (final q in questoes) {
    if (!dentro(q)) continue;
    final res = _int(q['resolvidas']);
    final ac = _int(q['acertos']);
    final materiaId = q['materiaId']?.toString();
    registrar(q, bancaDe(q), materiaId, q['materiaNome']?.toString(), res, ac);
    final tid = q['topicoId']?.toString();
    if (tid != null && tid.isNotEmpty && res > 0) {
      porTopicoId.putIfAbsent(tid, Placar.new).somar(res, ac);
      final info = topicoInfo[tid];
      final mn =
          materiaNome[info?.materiaId ?? materiaId] ??
          q['materiaNome']?.toString() ??
          'Matéria';
      porAssunto
          .putIfAbsent('$mn › ${info?.nome ?? 'Tópico'}', Placar.new)
          .somar(res, ac);
    }
  }

  for (final s in simulados) {
    if (!dentro(s)) continue;
    final extras = s['extras'] is Map ? s['extras'] as Map : s;
    final total = _int(extras['total']);
    final acertos = _int(extras['acertos']);
    if (total <= 0) continue;
    registrar(s, bancaDe(s), null, 'Simulados', total, acertos);
  }

  // Caderno de erros: conta erros por tópico (nome) para os pontos fracos.
  final errosPorTopicoNome = <String, int>{};
  for (final e in cadernoErros) {
    if (concursoId != null && e['concursoId']?.toString() != concursoId) {
      continue;
    }
    final topico = (e['topico'] ?? '').toString().trim();
    final materia = (e['materia'] ?? '').toString().trim();
    if (topico.isEmpty && materia.isEmpty) continue;
    final chave =
        '${materia.isEmpty ? 'Matéria' : materia} › ${topico.isEmpty ? 'Geral' : topico}';
    errosPorTopicoNome[chave] =
        (errosPorTopicoNome[chave] ?? 0) + _int(e['erros']).clamp(1, 1000);
  }

  final candidatos = <PontoFraco>[];
  porTopicoId.forEach((tid, placar) {
    final info = topicoInfo[tid];
    final mid = info?.materiaId;
    final mn = materiaNome[mid] ?? 'Matéria';
    final nome = info?.nome ?? 'Tópico';
    final erros = errosPorTopicoNome.remove('$mn › $nome') ?? 0;
    if (placar.resolvidas + erros < minimoResolvidasPontoFraco) return;
    candidatos.add(
      PontoFraco(
        topicoId: tid,
        topico: nome,
        materiaId: mid,
        materia: mn,
        placar: placar,
        errosNoCaderno: erros,
      ),
    );
  });
  errosPorTopicoNome.forEach((chave, erros) {
    if (erros < 2) return;
    final partes = chave.split(' › ');
    final materiaId = materiaNome.entries
        .where((e) => e.value == partes.first)
        .map((e) => e.key)
        .firstOrNull;
    candidatos.add(
      PontoFraco(
        topicoId: null,
        topico: partes.last,
        materiaId: materiaId,
        materia: partes.first,
        placar: Placar(),
        errosNoCaderno: erros,
      ),
    );
  });
  candidatos.sort((a, b) => a.indice.compareTo(b.indice));

  return DesempenhoBanca(
    porBanca: porBanca,
    porBancaMateria: porBancaMateria,
    porAssunto: porAssunto,
    tendenciaMensal: tendencia,
    pontosFracos: candidatos.take(5).toList(),
  );
}
