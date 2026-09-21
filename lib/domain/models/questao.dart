import 'domain_value_reader.dart';

class Questao {
  final String id;
  final String? concursoId;
  final String? materiaId;
  final String? materiaNome;
  final int resolvidas;
  final int acertos;
  final Map<String, dynamic> extras;

  const Questao({
    required this.id,
    this.concursoId,
    this.materiaId,
    this.materiaNome,
    this.resolvidas = 0,
    this.acertos = 0,
    this.extras = const {},
  });

  factory Questao.fromJson(Map<String, dynamic> json) {
    const knownKeys = <String>{
      'id',
      'concursoId',
      'concurso_id',
      'materiaId',
      'materia_id',
      'materiaNome',
      'materia_nome',
      'resolvidas',
      'acertos',
    };

    return Questao(
      id: DomainValueReader.requiredString(
        json,
        entity: 'Questao',
        field: 'id',
      ),
      concursoId: DomainValueReader.optionalString(
        json,
        entity: 'Questao',
        field: 'concursoId',
        aliases: const ['concurso_id'],
      ),
      materiaId: DomainValueReader.optionalString(
        json,
        entity: 'Questao',
        field: 'materiaId',
        aliases: const ['materia_id'],
      ),
      materiaNome: DomainValueReader.optionalString(
        json,
        entity: 'Questao',
        field: 'materiaNome',
        aliases: const ['materia_nome'],
      ),
      resolvidas:
          DomainValueReader.optionalInt(
            json,
            entity: 'Questao',
            field: 'resolvidas',
          ) ??
          0,
      acertos:
          DomainValueReader.optionalInt(
            json,
            entity: 'Questao',
            field: 'acertos',
          ) ??
          0,
      extras: DomainValueReader.extras(json, knownKeys),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...extras,
    'id': id,
    if (concursoId != null) 'concursoId': concursoId,
    if (materiaId != null) 'materiaId': materiaId,
    if (materiaNome != null) 'materiaNome': materiaNome,
    'resolvidas': resolvidas,
    'acertos': acertos,
  };

  Questao copyWith({
    String? id,
    String? concursoId,
    String? materiaId,
    String? materiaNome,
    int? resolvidas,
    int? acertos,
    Map<String, dynamic>? extras,
  }) {
    return Questao(
      id: id ?? this.id,
      concursoId: concursoId ?? this.concursoId,
      materiaId: materiaId ?? this.materiaId,
      materiaNome: materiaNome ?? this.materiaNome,
      resolvidas: resolvidas ?? this.resolvidas,
      acertos: acertos ?? this.acertos,
      extras: extras ?? this.extras,
    );
  }
}
