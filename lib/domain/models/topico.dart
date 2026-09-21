import 'domain_value_reader.dart';

class Topico {
  final String id;
  final String materiaId;
  final String nome;
  final bool? estudado;
  final Map<String, dynamic> extras;

  const Topico({
    required this.id,
    required this.materiaId,
    required this.nome,
    this.estudado,
    this.extras = const {},
  });

  factory Topico.fromJson(Map<String, dynamic> json) {
    const knownKeys = <String>{
      'id',
      'materiaId',
      'materia_id',
      'nome',
      'titulo',
      'estudado',
    };

    return Topico(
      id: DomainValueReader.requiredString(
        json,
        entity: 'Topico',
        field: 'id',
      ),
      materiaId: DomainValueReader.requiredString(
        json,
        entity: 'Topico',
        field: 'materiaId',
        aliases: const ['materia_id'],
      ),
      nome: DomainValueReader.requiredString(
        json,
        entity: 'Topico',
        field: 'nome',
        aliases: const ['titulo'],
      ),
      estudado: DomainValueReader.optionalBool(
        json,
        entity: 'Topico',
        field: 'estudado',
      ),
      extras: DomainValueReader.extras(json, knownKeys),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...extras,
    'id': id,
    'materiaId': materiaId,
    'nome': nome,
    if (estudado != null) 'estudado': estudado,
  };

  Topico copyWith({
    String? id,
    String? materiaId,
    String? nome,
    bool? estudado,
    Map<String, dynamic>? extras,
  }) {
    return Topico(
      id: id ?? this.id,
      materiaId: materiaId ?? this.materiaId,
      nome: nome ?? this.nome,
      estudado: estudado ?? this.estudado,
      extras: extras ?? this.extras,
    );
  }
}
