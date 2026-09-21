import 'domain_value_reader.dart';

class Concurso {
  final String id;
  final String nome;
  final String? banca;
  final String? logoBase64;
  final String? logoEmoji;
  final bool? contarEstatisticas;
  final bool? preEdital;
  final DateTime? dataProva;
  final Map<String, dynamic> extras;

  const Concurso({
    required this.id,
    required this.nome,
    this.banca,
    this.logoBase64,
    this.logoEmoji,
    this.contarEstatisticas,
    this.preEdital,
    this.dataProva,
    this.extras = const {},
  });

  factory Concurso.fromJson(Map<String, dynamic> json) {
    const knownKeys = <String>{
      'id',
      'nome',
      'titulo',
      'banca',
      'logoBase64',
      'logoEmoji',
      'contarEstatisticas',
      'preEdital',
      'data_prova',
      'dataProva',
    };

    return Concurso(
      id: DomainValueReader.requiredString(
        json,
        entity: 'Concurso',
        field: 'id',
      ),
      nome: DomainValueReader.requiredString(
        json,
        entity: 'Concurso',
        field: 'nome',
        aliases: const ['titulo'],
      ),
      banca: DomainValueReader.optionalString(
        json,
        entity: 'Concurso',
        field: 'banca',
      ),
      logoBase64: DomainValueReader.optionalString(
        json,
        entity: 'Concurso',
        field: 'logoBase64',
      ),
      logoEmoji: DomainValueReader.optionalString(
        json,
        entity: 'Concurso',
        field: 'logoEmoji',
      ),
      contarEstatisticas: DomainValueReader.optionalBool(
        json,
        entity: 'Concurso',
        field: 'contarEstatisticas',
      ),
      preEdital: DomainValueReader.optionalBool(
        json,
        entity: 'Concurso',
        field: 'preEdital',
      ),
      dataProva: DomainValueReader.optionalDateTime(
        json,
        entity: 'Concurso',
        field: 'data_prova',
        aliases: const ['dataProva'],
      ),
      extras: DomainValueReader.extras(json, knownKeys),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...extras,
    'id': id,
    'nome': nome,
    if (banca != null) 'banca': banca,
    if (logoBase64 != null) 'logoBase64': logoBase64,
    if (logoEmoji != null) 'logoEmoji': logoEmoji,
    if (contarEstatisticas != null) 'contarEstatisticas': contarEstatisticas,
    if (preEdital != null) 'preEdital': preEdital,
    if (dataProva != null) 'data_prova': dataProva!.toIso8601String(),
  };

  Concurso copyWith({
    String? id,
    String? nome,
    String? banca,
    String? logoBase64,
    String? logoEmoji,
    bool? contarEstatisticas,
    bool? preEdital,
    DateTime? dataProva,
    Map<String, dynamic>? extras,
  }) {
    return Concurso(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      banca: banca ?? this.banca,
      logoBase64: logoBase64 ?? this.logoBase64,
      logoEmoji: logoEmoji ?? this.logoEmoji,
      contarEstatisticas: contarEstatisticas ?? this.contarEstatisticas,
      preEdital: preEdital ?? this.preEdital,
      dataProva: dataProva ?? this.dataProva,
      extras: extras ?? this.extras,
    );
  }
}
