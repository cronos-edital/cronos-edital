import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import 'duplicidade_recursos.dart';
import 'fonte_documentos.dart';
import '../log_utils.dart';

/// Serviço para gerenciar PDFs, EPUBs e anotações vinculadas a múltiplas matérias e tópicos
class RecursosService {
  /// Fonte de documentos apontados (Android). Pode ser trocada em testes.
  static FonteDocumentos? fonteDocumentos = fonteDocumentosDaPlataforma();

  static const String _kRecursos = 'ct_recursos';

  /// Lista todos os recursos com suporte a filtros múltiplos
  static Future<List<Map<String, dynamic>>> listarRecursos({
    String? materiaId,
    String? topicoId,
    String? tipo,
    String? busca,
  }) async {
    final prefs = await AppStorage.getInstance();
    final json = prefs.getString(_kRecursos);
    List<Map<String, dynamic>> recursos = [];

    if (json != null && json.isNotEmpty) {
      try {
        final lista = jsonDecode(json) as List;
        recursos = lista.map((e) {
          final map = Map<String, dynamic>.from(e as Map);

          // Compatibilidade retroativa: se o item antigo tiver string única, converte para lista
          if (map['materiaIds'] == null) {
            final mId = map['materiaId']?.toString();
            map['materiaIds'] = (mId != null && mId.isNotEmpty)
                ? [mId]
                : <String>[];
          }
          if (map['topicoIds'] == null) {
            final tId = map['topicoId']?.toString();
            map['topicoIds'] = (tId != null && tId.isNotEmpty)
                ? [tId]
                : <String>[];
          }
          return map;
        }).toList();
      } catch (e) {
        // Lista de recursos salva em formato antigo/corrompido: segue com
        // lista vazia em vez de travar a biblioteca.
        logErroTratado('RecursosService.listarRecursos', e);
      }
    }

    // Aplicar filtros suportando listas de vínculos
    if (materiaId != null && materiaId.isNotEmpty) {
      recursos = recursos.where((r) {
        final mList = List<String>.from(r['materiaIds'] ?? []);
        return mList.contains(materiaId);
      }).toList();
    }

    if (topicoId != null && topicoId.isNotEmpty) {
      recursos = recursos.where((r) {
        final tList = List<String>.from(r['topicoIds'] ?? []);
        return tList.contains(topicoId);
      }).toList();
    }

    if (tipo != null && tipo.isNotEmpty) {
      recursos = recursos.where((r) => r['tipo'] == tipo).toList();
    }

    if (busca != null && busca.isNotEmpty) {
      final termo = busca.toLowerCase();
      recursos = recursos.where((r) {
        final nome = (r['nome'] ?? '').toString().toLowerCase();
        final descricao = (r['descricao'] ?? '').toString().toLowerCase();
        return nome.contains(termo) || descricao.contains(termo);
      }).toList();
    }

    // Ordenar por data de criação (mais recentes primeiro)
    recursos.sort((a, b) {
      final dataA = DateTime.tryParse((a['criado'] ?? '').toString());
      final dataB = DateTime.tryParse((b['criado'] ?? '').toString());
      if (dataA == null || dataB == null) return 0;
      return dataB.compareTo(dataA);
    });

    return recursos;
  }

  /// Adiciona um novo recurso aceitando listas opcionais de matérias e tópicos
  static Future<void> adicionarRecurso({
    required String nome,
    required String tipo,
    required String caminhoLocal,
    List<String>? materiaIds,
    List<String>? topicoIds,
    String? materiaId, // Compatibilidade com chamada antiga unitária
    String? topicoId, // Compatibilidade com chamada antiga unitária
    String? descricao,
    String? origem, // 'arquivo' (padrão) ou 'youtube', pra vídeos
    String? conteudoBase64, // Bytes do arquivo (só usado na versão web)
    String? mimeType, // Tipo MIME do arquivo (só usado na versão web)
    int? tamanhoBytes, // Tamanho já conhecido (documentos apontados)
    String? pastaId, // Pasta da Biblioteca onde o item é criado
  }) async {
    final prefs = await AppStorage.getInstance();
    final agora = DateTime.now();

    // Normaliza os IDs passados em lista ou unitário
    final listaMaterias = <String>[];
    if (materiaIds != null) listaMaterias.addAll(materiaIds);
    if (materiaId != null &&
        materiaId.isNotEmpty &&
        !listaMaterias.contains(materiaId)) {
      listaMaterias.add(materiaId);
    }

    final listaTopicos = <String>[];
    if (topicoIds != null) listaTopicos.addAll(topicoIds);
    if (topicoId != null &&
        topicoId.isNotEmpty &&
        !listaTopicos.contains(topicoId)) {
      listaTopicos.add(topicoId);
    }

    int tamanhoCalculado = tamanhoBytes ?? 0;
    if (tamanhoBytes == null &&
        !FonteDocumentos.ehUri(caminhoLocal) &&
        !kIsWeb &&
        origem != 'youtube' &&
        origem != 'web') {
      try {
        final file = File(caminhoLocal);
        if (await file.exists()) {
          tamanhoCalculado = await file.length();
        }
      } catch (e) {
        // Falha ao ler o tamanho do arquivo (ex: já foi movido/apagado fora
        // do app): mantém `tamanhoCalculado = 0`, que é só informativo na UI.
        logErroTratado('RecursosService.adicionarRecurso', e);
      }
    } else if (kIsWeb && conteudoBase64 != null) {
      // Na web não existe caminho de arquivo: o tamanho vem dos bytes que
      // já foram lidos e codificados em base64 (~4/3 do tamanho real).
      tamanhoCalculado = (conteudoBase64.length * 3 / 4).round();
    }

    final recurso = {
      'id': 'recurso_${agora.microsecondsSinceEpoch}',
      'nome': nome,
      'tipo': tipo,
      'origem': origem ?? 'arquivo',
      'tamanhoBytes': tamanhoCalculado,
      'materiaIds': listaMaterias,
      'topicoIds': listaTopicos,
      'caminhoLocal': caminhoLocal,
      'criado': agora.toIso8601String(),
      'modificado': agora.toIso8601String(),
      'descricao': descricao ?? '',
      if (pastaId != null && pastaId.isNotEmpty) 'pastaId': pastaId,
      'conteudoBase64': ?conteudoBase64,
      'mimeType': ?mimeType,
    };

    final lista = await listarRecursos();
    lista.add(recurso);
    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Move o recurso para a pasta [pastaId] (`null` = raiz, "Sem pasta").
  static Future<void> moverParaPasta(String recursoId, String? pastaId) async {
    final prefs = await AppStorage.getInstance();
    final lista = await listarRecursos();
    for (final r in lista) {
      if (r['id'].toString() != recursoId) continue;
      if (pastaId == null || pastaId.isEmpty) {
        r.remove('pastaId');
      } else {
        r['pastaId'] = pastaId;
      }
      r['modificado'] = DateTime.now().toIso8601String();
    }
    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Adiciona um vínculo de matéria ou tópico a um recurso existente sem duplicá-lo
  static Future<void> vincularRecursoA(
    String recursoId, {
    String? materiaId,
    String? topicoId,
  }) async {
    final prefs = await AppStorage.getInstance();
    final lista = await listarRecursos();

    final idx = lista.indexWhere((r) => r['id'] == recursoId);
    if (idx < 0) return;

    final materiaIds = List<String>.from(lista[idx]['materiaIds'] ?? []);
    final topicoIds = List<String>.from(lista[idx]['topicoIds'] ?? []);

    if (materiaId != null &&
        materiaId.isNotEmpty &&
        !materiaIds.contains(materiaId)) {
      materiaIds.add(materiaId);
    }
    if (topicoId != null &&
        topicoId.isNotEmpty &&
        !topicoIds.contains(topicoId)) {
      topicoIds.add(topicoId);
    }

    lista[idx]['materiaIds'] = materiaIds;
    lista[idx]['topicoIds'] = topicoIds;
    lista[idx]['modificado'] = DateTime.now().toIso8601String();

    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Remove um vínculo específico de matéria ou tópico do recurso
  static Future<void> desvincularRecursoDe(
    String recursoId, {
    String? materiaId,
    String? topicoId,
  }) async {
    final prefs = await AppStorage.getInstance();
    final lista = await listarRecursos();

    final idx = lista.indexWhere((r) => r['id'] == recursoId);
    if (idx < 0) return;

    final materiaIds = List<String>.from(lista[idx]['materiaIds'] ?? []);
    final topicoIds = List<String>.from(lista[idx]['topicoIds'] ?? []);

    if (materiaId != null) materiaIds.remove(materiaId);
    if (topicoId != null) topicoIds.remove(topicoId);

    lista[idx]['materiaIds'] = materiaIds;
    lista[idx]['topicoIds'] = topicoIds;
    lista[idx]['modificado'] = DateTime.now().toIso8601String();

    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Atualiza metadados gerais do recurso
  static Future<void> atualizarRecurso({
    required String recursoId,
    String? nome,
    String? descricao,
  }) async {
    final prefs = await AppStorage.getInstance();
    final lista = await listarRecursos();

    final idx = lista.indexWhere((r) => r['id'] == recursoId);
    if (idx < 0) return;

    if (nome != null) lista[idx]['nome'] = nome;
    if (descricao != null) lista[idx]['descricao'] = descricao;
    lista[idx]['modificado'] = DateTime.now().toIso8601String();

    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Grava campos técnicos do recurso (por exemplo, o hash do arquivo para a
  /// sincronização). Valor nulo remove o campo. Não mexe em `modificado`.
  static Future<void> atualizarCampos(
    String recursoId,
    Map<String, dynamic> campos,
  ) async {
    final prefs = await AppStorage.getInstance();
    final lista = await listarRecursos();
    final idx = lista.indexWhere((r) => r['id'] == recursoId);
    if (idx < 0) return;
    campos.forEach((k, v) {
      if (v == null) {
        lista[idx].remove(k);
      } else {
        lista[idx][k] = v;
      }
    });
    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Só links http/https são abertos: o endereço pode ter vindo de outro
  /// aparelho pela sincronização.
  static Uri? linkSeguro(String? texto) {
    final u = Uri.tryParse((texto ?? '').trim());
    if (u == null || u.host.isEmpty) return null;
    return (u.scheme == 'https' || u.scheme == 'http') ? u : null;
  }

  /// Deleta o recurso por completo. Se ele apontava para um documento do
  /// aparelho, só devolve a permissão ao sistema: o arquivo original fica.
  static Future<void> deletarRecurso(String recursoId) async {
    final prefs = await AppStorage.getInstance();
    final lista = await listarRecursos();

    String? uri;
    for (final r in lista) {
      if (r['id'] == recursoId) uri = r['caminhoLocal']?.toString();
    }
    lista.removeWhere((r) => r['id'] == recursoId);
    await prefs.setString(_kRecursos, jsonEncode(lista));

    if (uri != null &&
        FonteDocumentos.ehUri(uri) &&
        !lista.any((r) => r['caminhoLocal']?.toString() == uri)) {
      await fonteDocumentos?.liberar(uri);
    }
  }

  /// Devolve a permissão do endereço ao sistema se nenhum item o usa mais.
  static Future<void> liberarSeNaoUsado(String uri) async {
    if (!FonteDocumentos.ehUri(uri)) return;
    final lista = await listarRecursos();
    if (lista.any((r) => r['caminhoLocal']?.toString() == uri)) return;
    await fonteDocumentos?.liberar(uri);
  }

  /// O documento já está na Biblioteca (mesmo endereço) ou parece estar
  /// (mesmo nome e tamanho)?
  static Future<Duplicidade?> duplicidadeDe(DocumentoApontado doc) async =>
      DuplicidadeRecursos.procurar(
        await listarRecursos(),
        uri: doc.uri,
        nome: doc.nome,
        tamanho: doc.tamanho,
      );

  /// Aponta o item para outro arquivo, mantendo vínculos, pasta e histórico.
  static Future<void> reapontar(String recursoId, DocumentoApontado doc) async {
    final prefs = await AppStorage.getInstance();
    final lista = await listarRecursos();
    String? antigo;
    for (final r in lista) {
      if (r['id'] != recursoId) continue;
      antigo = r['caminhoLocal']?.toString();
      r['caminhoLocal'] = doc.uri;
      r['tamanhoBytes'] = doc.tamanho;
      r['modificado'] = DateTime.now().toIso8601String();
    }
    await prefs.setString(_kRecursos, jsonEncode(lista));
    if (antigo != null &&
        antigo != doc.uri &&
        FonteDocumentos.ehUri(antigo) &&
        !lista.any((r) => r['caminhoLocal']?.toString() == antigo)) {
      await fonteDocumentos?.liberar(antigo);
    }
  }

  /// Formata tamanho em bytes para formato legível
  static String formatarTamanho(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  /// Obtém ícone apropriado para o tipo de arquivo
  static IconData obterIconeTipo(String tipo) {
    switch (tipo) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'epub':
        return Icons.book;
      case 'nota':
        return Icons.note_outlined;
      case 'video':
        return Icons.video_file;
      case 'link':
        return Icons.language;
      default:
        return Icons.insert_drive_file;
    }
  }
}
