import 'domain_value_reader.dart';

class Materia {
  final String id;
  final String concursoId;
  final String nome;
  final int? ordem;
  final Map<String, dynamic> extras;

  const Materia({
    required this.id,
    required this.concursoId,
    required this.nome,
    this.ordem,
    this.extras = const {},
  });

  factory Materia.fromJson(Map<String, dynamic> json) {
    const knownKeys = <String>{
      'id',
      'concursoId',
      'concurso_id',
      'id_concurso',
      'nome',
      'titulo',
      'ordem',
    };

    return Materia(
      id: DomainValueReader.requiredString(
        json,
        entity: 'Materia',
        field: 'id',
      ),
      concursoId: DomainValueReader.requiredString(
        json,
        entity: 'Materia',
        field: 'concursoId',
        aliases: const ['concurso_id', 'id_concurso'],
      ),
      nome: DomainValueReader.requiredString(
        json,
        entity: 'Materia',
        field: 'nome',
        aliases: const ['titulo'],
      ),
      ordem: DomainValueReader.optionalInt(
        json,
        entity: 'Materia',
        field: 'ordem',
      ),
      extras: DomainValueReader.extras(json, knownKeys),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...extras,
    'id': id,
    'concursoId': concursoId,
    'nome': nome,
    if (ordem != null) 'ordem': ordem,
  };

  Materia copyWith({
    String? id,
    String? concursoId,
    String? nome,
    int? ordem,
    Map<String, dynamic>? extras,
  }) {
    return Materia(
      id: id ?? this.id,
      concursoId: concursoId ?? this.concursoId,
      nome: nome ?? this.nome,
      ordem: ordem ?? this.ordem,
      extras: extras ?? this.extras,
    );
  }
}
