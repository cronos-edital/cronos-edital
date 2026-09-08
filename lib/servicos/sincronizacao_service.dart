import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../db/app_storage.dart';
import '../db/database_helper.dart';
import '../log_utils.dart';

class SincronizacaoService {
  static const List<String> _chavesArray = [
    'concursos', 'materias', 'topicos', 'subtopicos', 'sessoes',
    'questoes', 'simulados', 'revisoes', 'flashcard_decks',
    'flashcards', 'flashcard_log'
  ];

  static const String _chaveExcluidos = 'excluidos_concursos';
  static const Set<String> _tabelasPrincipais = {'concursos', 'materias', 'sessoes'};

  List<dynamic> _mesclarPorId(List<dynamic> local, List<dynamic> remoto) {
    final Map<String, dynamic> porId = {};
    final List<dynamic> semId = [];

    for (final item in local) {
      if (item is Map && item['id'] != null && item['id'].toString().isNotEmpty) {
        porId[item['id'].toString()] = item;
      } else if (item != null) {
        semId.add(item);
      }
    }
    for (final item in remoto) {
      if (item is Map && item['id'] != null && item['id'].toString().isNotEmpty) {
        porId[item['id'].toString()] = item;
      } else if (item != null) {
        semId.add(item);
      }
    }
    return [...porId.values, ...semId];
  }

  String _idConcursoDaMateria(dynamic m) =>
      (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '').toString();

  Map<String, List<dynamic>> _aplicarExclusoes(
    Map<String, List<dynamic>> listas,
    List<dynamic> excluidos,
  ) {
    final idsExcluidos = excluidos
        .whereType<Map>()
        .map((e) => e['id']?.toString())
        .whereType<String>()
        .toSet();
    if (idsExcluidos.isEmpty) return listas;

    final concursos = listas['concursos'] ?? [];
    final materias = listas['materias'] ?? [];
    final topicos = listas['topicos'] ?? [];
    final subtopicos = listas['subtopicos'] ?? [];
    final sessoes = listas['sessoes'] ?? [];
    final questoes = listas['questoes'] ?? [];

    final materiasExcluidas = materias
        .whereType<Map>()
        .where((m) => idsExcluidos.contains(_idConcursoDaMateria(m)))
        .map((m) => m['id'].toString())
        .toSet();
    final topicosExcluidos = topicos
        .whereType<Map>()
        .where((t) => materiasExcluidas.contains((t['materiaId'] ?? '').toString()))
        .map((t) => t['id'].toString())
        .toSet();

    final resultado = Map<String, List<dynamic>>.from(listas);
    resultado['concursos'] = concursos.where((c) => !idsExcluidos.contains(c['id']?.toString())).toList();
    resultado['materias'] = materias.where((m) => !materiasExcluidas.contains(m['id']?.toString())).toList();
    resultado['topicos'] = topicos.where((t) => !topicosExcluidos.contains(t['id']?.toString())).toList();
    resultado['subtopicos'] =
        subtopicos.where((s) => !topicosExcluidos.contains((s['topicoId'] ?? '').toString())).toList();
    resultado['sessoes'] = sessoes.where((s) => !idsExcluidos.contains((s['concursoId'] ?? '').toString())).toList();
    resultado['questoes'] = questoes.where((q) => !idsExcluidos.contains((q['concursoId'] ?? '').toString())).toList();

    return resultado;
  }

  Future<Map<String, dynamic>> sincronizarComPC(String ip) async {
    final prefs = await AppStorage.getInstance();

    Map<String, dynamic> payload = {
      'versao': '1.0',
      'crono': {},
      'logos': {},
    };

    final Map<String, List<dynamic>> listasLocais = {};

    for (String key in [..._chavesArray, _chaveExcluidos]) {
      final lista = await _lerListaLocal(key, prefs);
      listasLocais[key] = lista;
      payload[key] = lista;
    }

    final sessoesPendentes = await DatabaseHelper.instance.getSessoesNaoSincronizadas();
    final idsPendentes = <String>[];
    for (final s in sessoesPendentes) {
      final id = s['id']?.toString();
      if (id != null) idsPendentes.add(id);
    }

    try {
      final url = Uri.parse('http://$ip:27703/api/sync');

      debugPrint('Iniciando POST para: $url');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 25));

      debugPrint('Resposta recebida! Status code: ${response.statusCode}');

      if (response.statusCode == 200) {
        final decodedBody = utf8.decode(response.bodyBytes);
        final jsonRes = jsonDecode(decodedBody);

        if (jsonRes['ok'] == true && jsonRes['data'] != null) {
          final desktopData = jsonRes['data'];
          Map<String, List<dynamic>> listasMescladas = {};

          // ── CORREÇÃO: IGNORAR LÁPIDE SE O DESKTOP RESSUSCITOU O EDITAL ──
          final concursosRemotos = desktopData['concursos'];
          if (concursosRemotos is List) {
            final idsAtivosRemotos = concursosRemotos.whereType<Map>().map((c) => c['id'].toString()).toSet();
            final excluidosLocal = listasLocais[_chaveExcluidos] ?? [];
            listasLocais[_chaveExcluidos] = excluidosLocal.where((e) {
              if (e is Map && e['id'] != null) {
                // Se o desktop mandou esse ID ativo, removemos ele da nossa lista de excluídos
                return !idsAtivosRemotos.contains(e['id'].toString());
              }
              return true;
            }).toList();
          }
          // ────────────────────────────────────────────────────────────────

          for (String key in [..._chavesArray, _chaveExcluidos]) {
            final remoto = desktopData[key];
            final local = listasLocais[key] ?? [];
            final mesclada = (remoto is List) ? _mesclarPorId(local, remoto) : local;
            listasMescladas[key] = mesclada;
          }

          listasMescladas = _aplicarExclusoes(listasMescladas, listasMescladas[_chaveExcluidos] ?? []);

          for (String key in [..._chavesArray, _chaveExcluidos]) {
            final lista = listasMescladas[key] ?? [];
            if (_tabelasPrincipais.contains(key)) {
              await _salvarTabelaPrincipal(key, lista);
            } else {
              await prefs.setString('ct_$key', jsonEncode(lista));
            }
          }

          if (idsPendentes.isNotEmpty) {
            await DatabaseHelper.instance.marcarSessoesComoSincronizadas(idsPendentes);
          }

          await prefs.setString('ct_desktop_ip', ip);

          return {'ok': true, 'mensagem': 'Sincronização concluída com sucesso!'};
        } else {
          return {'ok': false, 'mensagem': jsonRes['motivo'] ?? 'Erro retornado pelo PC.'};
        }
      } else {
        return {'ok': false, 'mensagem': 'Erro no servidor: Código ${response.statusCode}'};
      }
    } on TimeoutException catch (e) {
      // PC não respondeu a tempo (rede lenta, IP errado, ou app desktop
      // fechado): trata como falha de sincronização, não crash — o usuário
      // já recebe a mensagem amigável abaixo.
      logErroTratado('SincronizacaoService.sincronizarComPC[timeout]', e);
      return {'ok': false, 'mensagem': 'Tempo limite esgotado. O PC demorou muito para responder.'};
    } catch (e, stackTrace) {
      // Qualquer outra falha de rede (IP inválido, firewall, PC fora do
      // ar): idem acima, mensagem amigável pro usuário + log com stack
      // trace pra diagnosticar problemas recorrentes de conectividade.
      logErroTratado('SincronizacaoService.sincronizarComPC', e, stackTrace);
      return {'ok': false, 'mensagem': 'Não foi possível conectar ao PC. Verifique o IP e o Firewall.'};
    }
  }

  Future<List<dynamic>> _lerListaLocal(String key, AppStorage prefs) async {
    if (key == 'concursos') return DatabaseHelper.instance.getConcursos();
    if (key == 'materias') {
      final db = await DatabaseHelper.instance.database;
      return db.query('materias');
    }
    if (key == 'sessoes') return DatabaseHelper.instance.getSessoes();
    final value = prefs.getString('ct_$key');
    if (value == null || value.isEmpty) return [];
    final decoded = jsonDecode(value);
    return decoded is List ? decoded : [];
  }

  Future<void> _salvarTabelaPrincipal(String key, List<dynamic> registros) async {
    final mapas = registros.whereType<Map>().map(Map<String, dynamic>.from).toList();
    if (key == 'concursos') {
      await DatabaseHelper.instance.sincronizarConcursos(mapas);
    } else if (key == 'materias') {
      await DatabaseHelper.instance.sincronizarMaterias(mapas);
    } else if (key == 'sessoes') {
      await DatabaseHelper.instance.substituirSessoes(mapas);
    }
  }

  Future<String> obterUltimoIp() async {
    final prefs = await AppStorage.getInstance();
    return prefs.getString('ct_desktop_ip') ?? '';
  }
}