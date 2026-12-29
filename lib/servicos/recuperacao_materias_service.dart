import 'dart:convert';

import '../db/app_storage.dart';
import '../db/database_helper.dart';
import 'classificador_materia.dart';
import '../log_utils.dart';

/// Recupera matérias apagadas por engano pelas versões <= 1.10.2.
///
/// O bug antigo apagava as linhas de `materias` (e `sessoes`), mas os tópicos
/// e subtópicos ficam em `domain_records` e sobreviviam com `materiaId`
/// apontando para uma matéria que já não existe ("órfãos"). Basta recriar a
/// matéria com o MESMO id para o conteúdo voltar a aparecer.
///
/// O edital de origem é inferido pelo carimbo de tempo embutido nos ids
/// (`concurso_<ms>` e `materia_<ms>_…` são gerados juntos no cadastro). Grupos
/// sem edital inequívoco ficam intactos. O tempo de estudo apagado junto não
/// é recuperável.
class RecuperacaoMateriasService {
  /// Janela máxima entre a criação do edital e a das suas matérias.
  static const int _janelaMs = 10 * 60 * 1000;

  static final _reNumero = RegExp(r'\d{10,}');

  static int? _carimbo(String id) {
    final m = _reNumero.firstMatch(id);
    if (m == null) return null;
    final texto = m.group(0)!;
    final valor = int.tryParse(texto);
    if (valor == null) return null;
    // Edital usa milissegundos (13 dígitos); matéria/tópico, microssegundos.
    return texto.length >= 16 ? valor ~/ 1000 : valor;
  }

  static List<Map<String, dynamic>> _ler(AppStorage prefs, String chave) {
    final bruto = prefs.getString(chave);
    if (bruto == null || bruto.isEmpty) return [];
    try {
      final d = jsonDecode(bruto);
      if (d is List) {
        return d
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e, st) {
      logErroTratado('RecuperacaoMateriasService._ler', e, st);
    }
    return [];
  }

  static String _norm(String s) =>
      s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Mapa tópico normalizado → contagem por nome de matéria, vindo das questões.
  static Future<Map<String, Map<String, int>>> _nomesDoBancoDeQuestoes() async {
    final mapa = <String, Map<String, int>>{};
    try {
      final db = await DatabaseHelper.instance.database;
      final linhas = await db.rawQuery(
        "SELECT materia, topico FROM questoes WHERE materia <> '' AND topico <> ''",
      );
      for (final l in linhas) {
        final t = _norm((l['topico'] ?? '').toString());
        final m = (l['materia'] ?? '').toString().trim();
        if (t.isEmpty || m.isEmpty) continue;
        final por = mapa.putIfAbsent(t, () => {});
        por[m] = (por[m] ?? 0) + 1;
      }
    } catch (e, st) {
      logErroTratado(
        'RecuperacaoMateriasService._nomesDoBancoDeQuestoes',
        e,
        st,
      );
    }
    return mapa;
  }

  static String? _nomePorQuestoes(
    Set<String> topicos,
    Map<String, Map<String, int>> questoes,
  ) {
    final votos = <String, int>{};
    for (final t in topicos) {
      questoes[t]?.forEach((m, n) => votos[m] = (votos[m] ?? 0) + n);
    }
    if (votos.isEmpty) return null;
    final ordenado = votos.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ordenado.first.key;
  }

  /// Recria as matérias órfãs encontradas. Devolve quantas foram recriadas.
  static Future<int> recuperarOrfas() async {
    final prefs = await AppStorage.getInstance();
    final concursos = _ler(prefs, 'ct_concursos');
    final materias = _ler(prefs, 'ct_materias');
    final topicos = _ler(prefs, 'ct_topicos');
    if (concursos.isEmpty || topicos.isEmpty) return 0;

    final idsMaterias = {for (final m in materias) m['id'].toString()};
    final orfas = <String, List<Map<String, dynamic>>>{};
    for (final t in topicos) {
      final mid = (t['materiaId'] ?? '').toString();
      if (mid.isEmpty || idsMaterias.contains(mid)) continue;
      orfas.putIfAbsent(mid, () => []).add(t);
    }

    final carimbosConcursos = <String, int>{
      for (final c in concursos)
        if (_carimbo(c['id'].toString()) != null)
          c['id'].toString(): _carimbo(c['id'].toString())!,
    };

    // Nomes conhecidos: tópicos de matérias existentes, por nome normalizado.
    final topicosPorMateria = <String, Set<String>>{};
    for (final t in topicos) {
      topicosPorMateria
          .putIfAbsent((t['materiaId'] ?? '').toString(), () => {})
          .add(_norm((t['nome'] ?? '').toString()));
    }

    final nomesDeQuestoes = await _nomesDoBancoDeQuestoes();
    final subtopicos = _ler(prefs, 'ct_subtopicos');

    final novas = <Map<String, dynamic>>[];
    var contador = 0;
    final ordenadas = orfas.keys.toList()..sort();
    for (final mid in ordenadas) {
      final carimbo = _carimbo(mid);
      if (carimbo == null) continue;

      String? concursoId;
      var melhor = _janelaMs + 1;
      carimbosConcursos.forEach((id, ts) {
        final d = carimbo - ts;
        if (d >= 0 && d < melhor) {
          melhor = d;
          concursoId = id;
        }
      });
      if (concursoId == null) continue;

      final nomes = {
        for (final t in orfas[mid]!) _norm((t['nome'] ?? '').toString()),
      };
      String? nome;
      var melhorAcerto = 0.0;
      for (final m in materias) {
        if (m['concursoId']?.toString() == concursoId) continue;
        if (_ehGenerico((m['nome'] ?? '').toString())) continue;
        final deles = topicosPorMateria[m['id'].toString()] ?? const {};
        final comum = nomes.intersection(deles).length;
        if (comum < 2) continue;
        final frac = comum / nomes.length;
        if (frac >= 0.6 && frac > melhorAcerto) {
          melhorAcerto = frac;
          nome = (m['nome'] ?? '').toString();
        }
      }
      nome ??= _nomePorQuestoes(nomes, nomesDeQuestoes);
      nome ??= ClassificadorMateria.nomePorTopicos(
        _textos(mid, topicos, subtopicos),
      );
      contador++;
      novas.add({
        'id': mid,
        'concursoId': concursoId,
        'nome': (nome == null || nome.isEmpty)
            ? 'Matéria recuperada $contador'
            : nome,
        'updatedAt': DateTime.now().toIso8601String(),
      });
    }

    final todas = [...materias, ...novas];
    var renomeou = false;
    // Matérias já recuperadas por versão anterior, ainda com nome genérico.
    for (final m in todas) {
      if (!_ehGenerico((m['nome'] ?? '').toString())) continue;
      final achado = ClassificadorMateria.nomePorTopicos(
        _textos(m['id'].toString(), topicos, subtopicos),
      );
      if (achado == null) continue;
      m['nome'] = achado;
      m['_renomeada'] = true;
      renomeou = true;
    }
    if (novas.isEmpty && !renomeou) return 0;

    _desduplicarNomes(todas, {
      ...novas.map((m) => m['id'].toString()),
      ...todas
          .where((m) => _ehGenerico((m['nome'] ?? '').toString()) == false)
          .where((m) => m['_renomeada'] == true)
          .map((m) => m['id'].toString()),
    });
    for (final m in todas) {
      m.remove('_renomeada');
    }

    await prefs.setString('ct_materias', jsonEncode(todas));
    return novas.length;
  }

  static final _reGenerico = RegExp(r'^Matéria recuperada \d+$');
  static bool _ehGenerico(String nome) => _reGenerico.hasMatch(nome.trim());

  static List<String> _textos(
    String materiaId,
    List<Map<String, dynamic>> topicos,
    List<Map<String, dynamic>> subtopicos,
  ) {
    final subPorTopico = <String, List<String>>{};
    for (final st in subtopicos) {
      subPorTopico
          .putIfAbsent((st['topicoId'] ?? '').toString(), () => [])
          .add((st['nome'] ?? '').toString());
    }
    return [
      for (final t in topicos)
        if ((t['materiaId'] ?? '').toString() == materiaId)
          [
            (t['nome'] ?? '').toString(),
            ...?subPorTopico[(t['id'] ?? '').toString()],
          ].join(' '),
    ];
  }

  /// Duas matérias recuperadas com o mesmo nome no mesmo edital ficam
  /// "Nome" e "Nome 2". Só mexe nas matérias de [ids].
  static void _desduplicarNomes(
    List<Map<String, dynamic>> materias,
    Set<String> ids,
  ) {
    final usados = <String, Set<String>>{};
    for (final m in materias) {
      if (ids.contains(m['id'].toString())) continue;
      usados
          .putIfAbsent(m['concursoId'].toString(), () => {})
          .add(_norm((m['nome'] ?? '').toString()));
    }
    for (final m in materias) {
      if (!ids.contains(m['id'].toString())) continue;
      if (_ehGenerico((m['nome'] ?? '').toString())) continue;
      final set = usados.putIfAbsent(m['concursoId'].toString(), () => {});
      final base = (m['nome'] ?? '').toString();
      var nome = base;
      var n = 2;
      while (set.contains(_norm(nome))) {
        nome = '$base $n';
        n++;
      }
      set.add(_norm(nome));
      m['nome'] = nome;
    }
  }
}
