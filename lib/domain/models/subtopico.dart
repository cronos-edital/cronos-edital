import 'domain_value_reader.dart';

class Subtopico {
  final String id;
  final String topicoId;
  final String nome;
  final bool? estudado;
  final Map<String, dynamic> extras;

  const Subtopico({
    required this.id,
    required this.topicoId,
    required this.nome,
    this.estudado,
    this.extras = const {},
  });

  factory Subtopico.fromJson(Map<String, dynamic> json) {
    const knownKeys = <String>{
      'id',
      'topicoId',
      'topico_id',
      'nome',
      'titulo',
      'estudado',
    };

    return Subtopico(
      id: DomainValueReader.requiredString(
        json,
        entity: 'Subtopico',
        field: 'id',
      ),
      topicoId: DomainValueReader.requiredString(
        json,
        entity: 'Subtopico',
        field: 'topicoId',
        aliases: const ['topico_id'],
      ),
      nome: DomainValueReader.requiredString(
        json,
        entity: 'Subtopico',
        field: 'nome',
        aliases: const ['titulo'],
      ),
      estudado: DomainValueReader.optionalBool(
        json,
        entity: 'Subtopico',
        field: 'estudado',
      ),
      extras: DomainValueReader.extras(json, knownKeys),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...extras,
    'id': id,
    'topicoId': topicoId,
    'nome': nome,
    if (estudado != null) 'estudado': estudado,
  };

  Subtopico copyWith({
    String? id,
    String? topicoId,
    String? nome,
    bool? estudado,
    Map<String, dynamic>? extras,
  }) {
    return Subtopico(
      id: id ?? this.id,
      topicoId: topicoId ?? this.topicoId,
      nome: nome ?? this.nome,
      estudado: estudado ?? this.estudado,
      extras: extras ?? this.extras,
    );
  }
}
