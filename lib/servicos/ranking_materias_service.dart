import 'dart:convert';
import '../db/app_storage.dart';
import '../log_utils.dart';

/// Uma posição no ranking de matérias mais estudadas.
class RankingMateria {
  final String materiaId;
  final String nome;
  final String concursoNome;
  final int segundos;

  RankingMateria({
    required this.materiaId,
    required this.nome,
    required this.concursoNome,
    required this.segundos,
  });
}

/// Ranking global (todos os concursos) das matérias em que você mais
/// investiu tempo de estudo — soma de todas as sessões (`ct_sessoes`)
/// agrupadas por matéria.
class RankingMateriasService {
  static Future<List<Map<String, dynamic>>> _lerLista(
    AppStorage prefs,
    String chave,
  ) async {
    final json = prefs.getString(chave);
    if (json == null || json.isEmpty) return [];
    try {
      final d = jsonDecode(json);
      if (d is List) {
        return d
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — o
      // ranking simplesmente fica sem essa fonte em vez de travar a tela.
      logErroTratado('RankingMateriasService._lerLista', e);
    }
    return [];
  }

  /// Retorna até [limite] matérias, ordenadas por tempo total de estudo
  /// (decrescente). Ignora matérias sem nenhum segundo estudado.
  static Future<List<RankingMateria>> obterTop({int limite = 5}) async {
    final prefs = await AppStorage.getInstance();
    final sessoes = await _lerLista(prefs, 'ct_sessoes');
    final materias = await _lerLista(prefs, 'ct_materias');
    final concursos = await _lerLista(prefs, 'ct_concursos');

    if (sessoes.isEmpty || materias.isEmpty) return [];

    final nomeConcursoPorId = {
      for (final c in concursos)
        c['id'].toString(): (c['nome'] ?? c['titulo'] ?? 'Edital').toString(),
    };

    String idConcursoDaMateria(Map m) =>
        (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '')
            .toString();

    final materiaPorId = {for (final m in materias) m['id'].toString(): m};

    // Matérias vinculadas entre editais são a mesma matéria: entram no
    // ranking uma única vez, com o tempo somado de todas elas.
    String chaveDaMateria(String materiaId) {
      final vinculo = (materiaPorId[materiaId]?['vinculoId'] ?? '').toString();
      return vinculo.isEmpty ? materiaId : 'vinculo:$vinculo';
    }

    final segundosPorChave = <String, int>{};
    final materiaDaChave = <String, String>{}; // chave -> materia representante
    for (final s in sessoes) {
      final materiaId = (s['materiaId'] ?? '').toString();
      if (materiaId.isEmpty) continue;
      final segundos =
          int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
      if (segundos <= 0) continue;
      // Matéria excluída, mas sessões antigas ainda existem.
      if (!materiaPorId.containsKey(materiaId)) continue;
      final chave = chaveDaMateria(materiaId);
      segundosPorChave[chave] = (segundosPorChave[chave] ?? 0) + segundos;
      materiaDaChave.putIfAbsent(chave, () => materiaId);
    }

    final ranking = <RankingMateria>[];
    segundosPorChave.forEach((chave, segundos) {
      final materiaId = materiaDaChave[chave]!;
      final materia = materiaPorId[materiaId]!;
      final concursoId = idConcursoDaMateria(materia);
      final vinculado = chave.startsWith('vinculo:');
      ranking.add(
        RankingMateria(
          materiaId: materiaId,
          nome: (materia['nome'] ?? materia['titulo'] ?? 'Matéria').toString(),
          concursoNome: vinculado
              ? 'Vários editais'
              : nomeConcursoPorId[concursoId] ?? 'Edital',
          segundos: segundos,
        ),
      );
    });

    ranking.sort((a, b) => b.segundos.compareTo(a.segundos));
    return ranking.take(limite).toList();
  }
}
