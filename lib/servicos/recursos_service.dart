import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Serviço para gerenciar PDFs e anotações vinculadas às matérias
class RecursosService {
  static const String _kRecursos = 'ct_recursos';

  /// Estrutura de um recurso armazenado:
  /// {
  ///   'id': 'recurso_1695340200000',
  ///   'nome': 'Lei_Seca_2024.pdf',
  ///   'tipo': 'pdf' | 'nota' | 'link',
  ///   'tamanhoBytes': 2048576,
  ///   'materiaId': 'materia_123' (nullable),
  ///   'topicoId': 'topico_456' (nullable),
  ///   'caminhoLocal': '/storage/emulated/.../documento.pdf',
  ///   'url': null (se for link, aqui vai a URL),
  ///   'criado': '2024-08-31T14:30:00Z',
  ///   'modificado': '2024-08-31T14:30:00Z',
  ///   'descricao': 'Resumo de Direito Constitucional'
  /// }

  /// Lista todos os recursos com filtros opcionais
  static Future<List<Map<String, dynamic>>> listarRecursos({
    String? materiaId,
    String? topicoId,
    String? tipo,
    String? busca,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_kRecursos);
    List<Map<String, dynamic>> recursos = [];

    if (json != null && json.isNotEmpty) {
      try {
        final lista = jsonDecode(json) as List;
        recursos = lista.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } catch (_) {}
    }

    // Aplicar filtros
    if (materiaId != null && materiaId.isNotEmpty) {
      recursos = recursos.where((r) => r['materiaId'] == materiaId).toList();
    }

    if (topicoId != null && topicoId.isNotEmpty) {
      recursos = recursos.where((r) => r['topicoId'] == topicoId).toList();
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

  /// Adiciona um novo recurso (arquivo local) com suporte a materiaId e topicoId
  static Future<void> adicionarRecurso({
    required String nome,
    required String tipo,
    required String caminhoLocal,
    String? materiaId,
    String? topicoId,
    String? descricao,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final agora = DateTime.now();

    // Calcular tamanho do arquivo
    int tamanhoBytes = 0;
    try {
      final file = File(caminhoLocal);
      if (await file.exists()) {
        tamanhoBytes = await file.length();
      }
    } catch (_) {}

    final recurso = {
      'id': 'recurso_${agora.microsecondsSinceEpoch}',
      'nome': nome,
      'tipo': tipo,
      'tamanhoBytes': tamanhoBytes,
      'materiaId': materiaId,
      'topicoId': topicoId,
      'caminhoLocal': caminhoLocal,
      'criado': agora.toIso8601String(),
      'modificado': agora.toIso8601String(),
      'descricao': descricao ?? '',
    };

    final lista = await listarRecursos();
    lista.add(recurso);
    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Atualiza metadados de um recurso
  static Future<void> atualizarRecurso({
    required String recursoId,
    String? nome,
    String? materiaId,
    String? topicoId,
    String? descricao,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final lista = await listarRecursos();

    final idx = lista.indexWhere((r) => r['id'] == recursoId);
    if (idx < 0) return;

    if (nome != null) lista[idx]['nome'] = nome;
    if (materiaId != null) lista[idx]['materiaId'] = materiaId;
    if (topicoId != null) lista[idx]['topicoId'] = topicoId;
    if (descricao != null) lista[idx]['descricao'] = descricao;
    lista[idx]['modificado'] = DateTime.now().toIso8601String();

    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Deleta um recurso apenas da base interna do app
  static Future<void> deletarRecurso(String recursoId) async {
    final prefs = await SharedPreferences.getInstance();
    final lista = await listarRecursos();

    lista.removeWhere((r) => r['id'] == recursoId);
    await prefs.setString(_kRecursos, jsonEncode(lista));
  }

  /// Formata tamanho em bytes para formato legível
  static String formatarTamanho(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  /// Obtém ícone apropriado para o tipo de arquivo
  static IconData obterIconeTipo(String tipo) {
    switch (tipo) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'nota':
        return Icons.note_outlined;
      case 'link':
        return Icons.language;
      default:
        return Icons.insert_drive_file;
    }
  }
}