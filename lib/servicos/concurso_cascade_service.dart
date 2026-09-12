import 'dart:convert';

import '../db/app_storage.dart';
import '../db/database_helper.dart';

class ConcursoCascadeService {
  const ConcursoCascadeService();

  Future<void> excluir(String concursoId) async {
    final storage = await AppStorage.getInstance();

    // Todas as fontes são lidas antes da primeira escrita. JSON inválido cria
    // backup pela camada de storage e interrompe a exclusão, em vez de virar
    // uma lista vazia que poderia apagar dados relacionados por engano.
    final concursos = await storage.lerListaJsonProtegida(
      'ct_concursos',
      origem: 'ConcursoCascadeService.excluir',
    );
    final materias = await storage.lerListaJsonProtegida(
      'ct_materias',
      origem: 'ConcursoCascadeService.excluir',
    );
    final topicos = await storage.lerListaJsonProtegida(
      'ct_topicos',
      origem: 'ConcursoCascadeService.excluir',
    );
    final subtopicos = await storage.lerListaJsonProtegida(
      'ct_subtopicos',
      origem: 'ConcursoCascadeService.excluir',
    );
    final sessoes = await storage.lerListaJsonProtegida(
      'ct_sessoes',
      origem: 'ConcursoCascadeService.excluir',
    );
    final questoes = await storage.lerListaJsonProtegida(
      'ct_questoes',
      origem: 'ConcursoCascadeService.excluir',
    );
    final excluidos = await storage.lerListaJsonProtegida(
      'ct_excluidos_concursos',
      origem: 'ConcursoCascadeService.excluir',
    );

    final materiaIds = materias
        .whereType<Map>()
        .where((materia) {
          final idConcurso =
              materia['concursoId'] ??
              materia['concurso_id'] ??
              materia['id_concurso'];
          return idConcurso.toString() == concursoId;
        })
        .map((materia) => materia['id'].toString())
        .toSet();

    final topicoIds = topicos
        .whereType<Map>()
        .where(
          (topico) =>
              materiaIds.contains((topico['materiaId'] ?? '').toString()),
        )
        .map((topico) => topico['id'].toString())
        .toSet();

    final affectedIds = <String>{concursoId, ...materiaIds, ...topicoIds};

    // Backup obrigatório antes da primeira mutação destrutiva.
    for (final chave in const [
      'ct_concursos',
      'ct_materias',
      'ct_topicos',
      'ct_subtopicos',
      'ct_sessoes',
      'ct_questoes',
      'ct_excluidos_concursos',
    ]) {
      await storage.criarBackupColecao(
        chave,
        reason: 'antes_exclusao_cascata',
        affectedRecordIds: affectedIds,
      );
    }

    Future<void> salvar(String chave, List<dynamic> lista) =>
        storage.setString(chave, jsonEncode(lista));

    await salvar(
      'ct_concursos',
      concursos
          .whereType<Map>()
          .where((c) => c['id'].toString() != concursoId)
          .toList(),
    );
    await salvar(
      'ct_materias',
      materias
          .whereType<Map>()
          .where((m) => !materiaIds.contains(m['id'].toString()))
          .toList(),
    );
    await salvar(
      'ct_topicos',
      topicos
          .whereType<Map>()
          .where((t) => !topicoIds.contains(t['id'].toString()))
          .toList(),
    );
    await salvar(
      'ct_subtopicos',
      subtopicos
          .whereType<Map>()
          .where((s) => !topicoIds.contains((s['topicoId'] ?? '').toString()))
          .toList(),
    );
    await salvar(
      'ct_sessoes',
      sessoes
          .whereType<Map>()
          .where((s) => (s['concursoId'] ?? '').toString() != concursoId)
          .toList(),
    );
    await salvar(
      'ct_questoes',
      questoes
          .whereType<Map>()
          .where((q) => (q['concursoId'] ?? '').toString() != concursoId)
          .toList(),
    );

    excluidos.add({'id': concursoId, 'em': DateTime.now().toIso8601String()});
    await salvar('ct_excluidos_concursos', excluidos);

    await DatabaseHelper.instance.excluirConcursoLocal(
      concursoId,
      materiaIds.toList(),
    );
    await storage.atualizarTabelasPrincipaisNoCache();
  }
}
