import 'dart:convert';

import '../db/app_storage.dart';
import '../db/database_helper.dart';
import '../log_utils.dart';

class ConcursoCascadeService {
  const ConcursoCascadeService();

  Future<void> excluir(String concursoId) async {
    final storage = await AppStorage.getInstance();

    List<dynamic> ler(String chave) {
      final json = storage.getString(chave);
      if (json == null || json.isEmpty) return [];
      try {
        final dados = jsonDecode(json);
        return dados is List ? dados : [];
      } catch (e) {
        // Coleção salva em formato antigo/corrompido: trata como vazia para
        // não impedir a exclusão em cascata do concurso.
        logErroTratado('ConcursoCascadeService.excluir.ler', e);
        return [];
      }
    }

    Future<void> salvar(String chave, List<dynamic> lista) => storage.setString(chave, jsonEncode(lista));

    final materias = ler('ct_materias');
    final topicos = ler('ct_topicos');
    final materiaIds = materias.whereType<Map>().where((materia) {
      final idConcurso = materia['concursoId'] ?? materia['concurso_id'] ?? materia['id_concurso'];
      return idConcurso.toString() == concursoId;
    }).map((materia) => materia['id'].toString()).toSet();
    final topicoIds = topicos.whereType<Map>()
        .where((topico) => materiaIds.contains((topico['materiaId'] ?? '').toString()))
        .map((topico) => topico['id'].toString())
        .toSet();

    await salvar('ct_concursos', ler('ct_concursos').whereType<Map>().where((c) => c['id'].toString() != concursoId).toList());
    await salvar('ct_materias', materias.whereType<Map>().where((m) => !materiaIds.contains(m['id'].toString())).toList());
    await salvar('ct_topicos', topicos.whereType<Map>().where((t) => !topicoIds.contains(t['id'].toString())).toList());
    await salvar('ct_subtopicos', ler('ct_subtopicos').whereType<Map>().where((s) => !topicoIds.contains((s['topicoId'] ?? '').toString())).toList());
    await salvar('ct_sessoes', ler('ct_sessoes').whereType<Map>().where((s) => (s['concursoId'] ?? '').toString() != concursoId).toList());
    await salvar('ct_questoes', ler('ct_questoes').whereType<Map>().where((q) => (q['concursoId'] ?? '').toString() != concursoId).toList());

    final excluidos = ler('ct_excluidos_concursos');
    excluidos.add({'id': concursoId, 'em': DateTime.now().toIso8601String()});
    await salvar('ct_excluidos_concursos', excluidos);
    await DatabaseHelper.instance.excluirConcursoLocal(concursoId, materiaIds.toList());
    await storage.atualizarTabelasPrincipaisNoCache();
  }
}