import 'domain_parse_exception.dart';
import 'domain_value_reader.dart';

class Simulado {
  final String id;
  final String concursoId;
  final String nome;
  final DateTime criadoEm;
  final double notaGeral;
  final String? observacoes;
  final Map<String, double> notasPorMateria;
  final Map<String, dynamic> extras;

  const Simulado({
    required this.id,
    required this.concursoId,
    required this.nome,
    required this.criadoEm,
    required this.notaGeral,
    this.observacoes,
    this.notasPorMateria = const {},
    this.extras = const {},
  });

  factory Simulado.fromJson(Map<String, dynamic> json) {
    const knownKeys = <String>{
      'id',
      'concursoId',
      'concurso_id',
      'nome',
      'titulo',
      'criadoEm',
      'data',
      'pct',
      'notaGeral',
      'obs',
      'observacoes',
      'notasMaterias',
      'notasPorMateria',
    };

    final criadoEm = DomainValueReader.optionalDateTime(
      json,
      entity: 'Simulado',
      field: 'criadoEm',
      aliases: const ['data'],
    );
    if (criadoEm == null) {
      throw const DomainParseException(
        entity: 'Simulado',
        field: 'criadoEm',
        message: 'campo obrigatório ausente',
      );
    }

    final notaGeral = _lerNota(json['pct'] ?? json['notaGeral']);
    final notasRaw = json['notasMaterias'] ?? json['notasPorMateria'];
    final notasPorMateria = <String, double>{};
    if (notasRaw != null) {
      if (notasRaw is! Map) {
        throw DomainParseException(
          entity: 'Simulado',
          field: 'notasMaterias',
          message: 'esperado objeto, recebido ${notasRaw.runtimeType}',
        );
      }
      for (final entry in notasRaw.entries) {
        final materiaId = entry.key.toString().trim();
        if (materiaId.isEmpty) {
          throw const DomainParseException(
            entity: 'Simulado',
            field: 'notasMaterias',
            message: 'ID de matéria vazio',
          );
        }
        notasPorMateria[materiaId] = _lerNota(
          entry.value,
          field: 'notasMaterias.$materiaId',
        );
      }
    }

    return Simulado(
      id: DomainValueReader.requiredString(
        json,
        entity: 'Simulado',
        field: 'id',
      ),
      concursoId: DomainValueReader.requiredString(
        json,
        entity: 'Simulado',
        field: 'concursoId',
        aliases: const ['concurso_id'],
      ),
      nome: DomainValueReader.requiredString(
        json,
        entity: 'Simulado',
        field: 'nome',
        aliases: const ['titulo'],
      ),
      criadoEm: criadoEm,
      notaGeral: notaGeral,
      observacoes: DomainValueReader.optionalString(
        json,
        entity: 'Simulado',
        field: 'obs',
        aliases: const ['observacoes'],
      ),
      notasPorMateria: Map.unmodifiable(notasPorMateria),
      extras: DomainValueReader.extras(json, knownKeys),
    );
  }

  static double _lerNota(Object? value, {String field = 'pct'}) {
    final parsed = value is num
        ? value.toDouble()
        : value is String
        ? double.tryParse(value.replaceAll(',', '.'))
        : null;
    if (parsed == null || parsed < 0 || parsed > 100) {
      throw DomainParseException(
        entity: 'Simulado',
        field: field,
        message: 'nota deve ser numérica entre 0 e 100',
      );
    }
    return parsed;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...extras,
    'id': id,
    'concursoId': concursoId,
    'nome': nome,
    'criadoEm': criadoEm.toIso8601String().substring(0, 10),
    'pct': notaGeral,
    if (observacoes != null && observacoes!.isNotEmpty) 'obs': observacoes,
    if (notasPorMateria.isNotEmpty) 'notasMaterias': notasPorMateria,
  };

  Simulado copyWith({
    String? id,
    String? concursoId,
    String? nome,
    DateTime? criadoEm,
    double? notaGeral,
    String? observacoes,
    Map<String, double>? notasPorMateria,
    Map<String, dynamic>? extras,
  }) {
    return Simulado(
      id: id ?? this.id,
      concursoId: concursoId ?? this.concursoId,
      nome: nome ?? this.nome,
      criadoEm: criadoEm ?? this.criadoEm,
      notaGeral: notaGeral ?? this.notaGeral,
      observacoes: observacoes ?? this.observacoes,
      notasPorMateria: notasPorMateria ?? this.notasPorMateria,
      extras: extras ?? this.extras,
    );
  }
}
