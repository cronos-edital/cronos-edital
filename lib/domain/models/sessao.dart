import 'domain_value_reader.dart';

class Sessao {
  final String id;
  final String concursoId;
  final String? materiaId;
  final String data;
  final int duracaoSegundos;
  final String? topicoId;
  final String? concursoNome;
  final String? materiaNome;
  final String? horaInicio;
  final String? origem;
  final int? sincronizado;
  final Map<String, dynamic> extras;

  const Sessao({
    required this.id,
    required this.concursoId,
    this.materiaId,
    required this.data,
    required this.duracaoSegundos,
    this.topicoId,
    this.concursoNome,
    this.materiaNome,
    this.horaInicio,
    this.origem,
    this.sincronizado,
    this.extras = const {},
  });

  factory Sessao.fromJson(Map<String, dynamic> json) {
    const knownKeys = <String>{
      'id',
      'concursoId',
      'concurso_id',
      'materiaId',
      'materia_id',
      'data',
      'duracaoSegundos',
      'duracao_segundos',
      'topicoId',
      'topico_id',
      'concursoNome',
      'materiaNome',
      'horaInicio',
      'origem',
      'sincronizado',
    };

    return Sessao(
      id: DomainValueReader.requiredString(
        json,
        entity: 'Sessao',
        field: 'id',
      ),
      concursoId: DomainValueReader.requiredString(
        json,
        entity: 'Sessao',
        field: 'concursoId',
        aliases: const ['concurso_id'],
      ),
      materiaId: DomainValueReader.optionalString(
        json,
        entity: 'Sessao',
        field: 'materiaId',
        aliases: const ['materia_id'],
      ),
      data: DomainValueReader.requiredString(
        json,
        entity: 'Sessao',
        field: 'data',
      ),
      duracaoSegundos: DomainValueReader.requiredInt(
        json,
        entity: 'Sessao',
        field: 'duracaoSegundos',
        aliases: const ['duracao_segundos'],
      ),
      topicoId: DomainValueReader.optionalString(
        json,
        entity: 'Sessao',
        field: 'topicoId',
        aliases: const ['topico_id'],
      ),
      concursoNome: DomainValueReader.optionalString(
        json,
        entity: 'Sessao',
        field: 'concursoNome',
      ),
      materiaNome: DomainValueReader.optionalString(
        json,
        entity: 'Sessao',
        field: 'materiaNome',
      ),
      horaInicio: DomainValueReader.optionalString(
        json,
        entity: 'Sessao',
        field: 'horaInicio',
      ),
      origem: DomainValueReader.optionalString(
        json,
        entity: 'Sessao',
        field: 'origem',
      ),
      sincronizado: DomainValueReader.optionalInt(
        json,
        entity: 'Sessao',
        field: 'sincronizado',
      ),
      extras: DomainValueReader.extras(json, knownKeys),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...extras,
    'id': id,
    'concursoId': concursoId,
    if (materiaId != null) 'materiaId': materiaId,
    'data': data,
    'duracaoSegundos': duracaoSegundos,
    if (topicoId != null) 'topicoId': topicoId,
    if (concursoNome != null) 'concursoNome': concursoNome,
    if (materiaNome != null) 'materiaNome': materiaNome,
    if (horaInicio != null) 'horaInicio': horaInicio,
    if (origem != null) 'origem': origem,
    if (sincronizado != null) 'sincronizado': sincronizado,
  };

  Sessao copyWith({
    String? id,
    String? concursoId,
    String? materiaId,
    String? data,
    int? duracaoSegundos,
    String? topicoId,
    String? concursoNome,
    String? materiaNome,
    String? horaInicio,
    String? origem,
    int? sincronizado,
    Map<String, dynamic>? extras,
  }) {
    return Sessao(
      id: id ?? this.id,
      concursoId: concursoId ?? this.concursoId,
      materiaId: materiaId ?? this.materiaId,
      data: data ?? this.data,
      duracaoSegundos: duracaoSegundos ?? this.duracaoSegundos,
      topicoId: topicoId ?? this.topicoId,
      concursoNome: concursoNome ?? this.concursoNome,
      materiaNome: materiaNome ?? this.materiaNome,
      horaInicio: horaInicio ?? this.horaInicio,
      origem: origem ?? this.origem,
      sincronizado: sincronizado ?? this.sincronizado,
      extras: extras ?? this.extras,
    );
  }
}
