/// Contrato do protocolo de sincronizacao.
///
/// Esta camada e independente de transporte/persistencia. A sincronizacao
/// funcional permanece desabilitada; qualquer futura entrada remota deve ser
/// validada por [SyncPayloadValidator] antes de alcancar o banco.
enum SyncFieldType { string, integer, boolean, number, map, list }

class SyncProtocol {
  SyncProtocol._();

  static const int protocolVersion = 1;
  static const int schemaVersion = 1;
  static const Set<int> compatibleProtocolVersions = {1};
  static const Set<int> compatibleSchemaVersions = {1};

  static const int maxPayloadBytes = 5 * 1024 * 1024;
  static const int maxIdLength = 128;
  static const int maxTextLength = 10000;
  static const int maxShortTextLength = 500;
  static const int maxRecordsPerCollection = 10000;

  static const Map<String, SyncCollectionSchema> collections = {
    'ct_concursos': SyncCollectionSchema(
      requiredFields: {
        'id': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'nome': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxShortTextLength,
        ),
      },
      optionalFields: {
        'banca': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxShortTextLength,
        ),
        'logoBase64': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxTextLength,
        ),
        'logoEmoji': SyncFieldRule(SyncFieldType.string, maxLength: 32),
      },
    ),
    'ct_materias': SyncCollectionSchema(
      requiredFields: {
        'id': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'concursoId': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxIdLength,
        ),
        'nome': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxShortTextLength,
        ),
      },
      optionalFields: {
        'vinculoId': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxIdLength,
        ),
      },
      relations: {'concursoId': 'ct_concursos'},
    ),
    'ct_topicos': SyncCollectionSchema(
      requiredFields: {
        'id': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'materiaId': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxIdLength,
        ),
        'nome': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxShortTextLength,
        ),
      },
      relations: {'materiaId': 'ct_materias'},
    ),
    'ct_subtopicos': SyncCollectionSchema(
      requiredFields: {
        'id': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'topicoId': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'nome': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxShortTextLength,
        ),
      },
      relations: {'topicoId': 'ct_topicos'},
    ),
    'ct_sessoes': SyncCollectionSchema(
      requiredFields: {
        'id': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'concursoId': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxIdLength,
        ),
        'materiaId': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxIdLength,
        ),
        'data': SyncFieldRule(SyncFieldType.string, maxLength: 64),
        'duracaoSegundos': SyncFieldRule(SyncFieldType.integer),
      },
      optionalFields: {
        'topicoId': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'concursoNome': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxShortTextLength,
        ),
        'materiaNome': SyncFieldRule(
          SyncFieldType.string,
          maxLength: maxShortTextLength,
        ),
        'horaInicio': SyncFieldRule(SyncFieldType.string, maxLength: 32),
        'origem': SyncFieldRule(SyncFieldType.string, maxLength: 64),
        'sincronizado': SyncFieldRule(SyncFieldType.integer),
      },
      relations: {
        'concursoId': 'ct_concursos',
        'materiaId': 'ct_materias',
        'topicoId': 'ct_topicos',
      },
    ),
    'ct_questoes': SyncCollectionSchema.genericEntity(),
    'ct_excluidos_concursos': SyncCollectionSchema.genericEntity(),
    'ct_simulados': SyncCollectionSchema.genericEntity(),
    'ct_recursos': SyncCollectionSchema.genericEntity(),
    'ct_pastas_biblioteca': SyncCollectionSchema.genericEntity(),
    'ct_flashcard_decks': SyncCollectionSchema.genericEntity(),
    'ct_flashcards': SyncCollectionSchema(
      requiredFields: {
        'id': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
        'deckId': SyncFieldRule(SyncFieldType.string, maxLength: maxIdLength),
      },
      optionalFields: {
        'frente': SyncFieldRule(SyncFieldType.string, maxLength: maxTextLength),
        'verso': SyncFieldRule(SyncFieldType.string, maxLength: maxTextLength),
      },
      relations: {'deckId': 'ct_flashcard_decks'},
    ),
    'ct_flashcard_log': SyncCollectionSchema.genericEntity(),
    'ct_revisoes': SyncCollectionSchema.genericEntity(),
    'ct_eventos': SyncCollectionSchema.genericEntity(),
    'ct_caderno_erros': SyncCollectionSchema.genericEntity(),
    'ct_metas': SyncCollectionSchema.genericEntity(),
  };
}

class SyncCollectionSchema {
  final Map<String, SyncFieldRule> requiredFields;
  final Map<String, SyncFieldRule> optionalFields;
  final Map<String, String> relations;
  final int maxRecords;
  final bool allowEmpty;

  const SyncCollectionSchema({
    required this.requiredFields,
    this.optionalFields = const {},
    this.relations = const {},
    this.maxRecords = SyncProtocol.maxRecordsPerCollection,
    this.allowEmpty = false,
  });

  const SyncCollectionSchema.genericEntity()
    : requiredFields = const {
        'id': SyncFieldRule(
          SyncFieldType.string,
          maxLength: SyncProtocol.maxIdLength,
        ),
      },
      optionalFields = const {},
      relations = const {},
      maxRecords = SyncProtocol.maxRecordsPerCollection,
      allowEmpty = false;
}

class SyncFieldRule {
  final SyncFieldType type;
  final int? maxLength;

  const SyncFieldRule(this.type, {this.maxLength});
}
