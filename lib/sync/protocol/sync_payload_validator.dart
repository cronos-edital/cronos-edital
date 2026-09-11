import 'dart:convert';

import 'sync_protocol.dart';

class SyncValidationException implements Exception {
  final String message;
  const SyncValidationException(this.message);

  @override
  String toString() => 'SyncValidationException: $message';
}

class SyncValidatedPayload {
  final int protocolVersion;
  final int schemaVersion;
  final Map<String, List<Map<String, dynamic>>> collections;

  const SyncValidatedPayload({
    required this.protocolVersion,
    required this.schemaVersion,
    required this.collections,
  });
}

class SyncPayloadValidator {
  const SyncPayloadValidator();

  SyncValidatedPayload validate(Map<String, dynamic> payload) {
    final encodedSize = utf8.encode(jsonEncode(payload)).length;
    if (encodedSize > SyncProtocol.maxPayloadBytes) {
      throw const SyncValidationException('Payload excede o limite global.');
    }

    final protocolVersion = payload['protocolVersion'];
    final schemaVersion = payload['schemaVersion'];
    final rawCollections = payload['collections'];

    if (protocolVersion is! int ||
        !SyncProtocol.compatibleProtocolVersions.contains(protocolVersion)) {
      throw const SyncValidationException('Versao de protocolo incompativel.');
    }
    if (schemaVersion is! int ||
        !SyncProtocol.compatibleSchemaVersions.contains(schemaVersion)) {
      throw const SyncValidationException('Versao de schema incompativel.');
    }
    if (rawCollections is! Map) {
      throw const SyncValidationException(
        'Campo collections ausente ou invalido.',
      );
    }
    if (rawCollections.isEmpty) {
      throw const SyncValidationException('Payload inesperadamente vazio.');
    }

    final collections = <String, List<Map<String, dynamic>>>{};

    for (final entry in rawCollections.entries) {
      final collectionName = entry.key;
      if (collectionName is! String) {
        throw const SyncValidationException('Nome de colecao invalido.');
      }

      final schema = SyncProtocol.collections[collectionName];
      if (schema == null) {
        throw SyncValidationException(
          'Colecao nao suportada: $collectionName.',
        );
      }

      final rawRecords = entry.value;
      if (rawRecords is! List) {
        throw SyncValidationException('$collectionName deve ser uma lista.');
      }
      if (rawRecords.isEmpty && !schema.allowEmpty) {
        throw SyncValidationException('$collectionName nao pode ser vazia.');
      }
      if (rawRecords.length > schema.maxRecords) {
        throw SyncValidationException(
          '$collectionName excede o limite de registros.',
        );
      }

      final ids = <String>{};
      final records = <Map<String, dynamic>>[];
      for (var index = 0; index < rawRecords.length; index++) {
        final rawRecord = rawRecords[index];
        if (rawRecord is! Map) {
          throw SyncValidationException(
            '$collectionName[$index] nao e um objeto.',
          );
        }
        final record = Map<String, dynamic>.from(rawRecord);
        _validateRecord(collectionName, index, record, schema);

        final id = record['id'] as String;
        if (!ids.add(id)) {
          throw SyncValidationException(
            'ID duplicado em $collectionName: $id.',
          );
        }
        records.add(Map.unmodifiable(record));
      }
      collections[collectionName] = List.unmodifiable(records);
    }

    _validateRelations(collections);

    return SyncValidatedPayload(
      protocolVersion: protocolVersion,
      schemaVersion: schemaVersion,
      collections: Map.unmodifiable(collections),
    );
  }

  void _validateRecord(
    String collectionName,
    int index,
    Map<String, dynamic> record,
    SyncCollectionSchema schema,
  ) {
    final allowedFields = <String>{
      ...schema.requiredFields.keys,
      ...schema.optionalFields.keys,
    };

    // Schemas genericos aceitam campos adicionais, mas ainda exigem ID valido.
    final generic =
        schema.optionalFields.isEmpty && schema.requiredFields.length == 1;
    if (!generic) {
      final unexpected = record.keys.where(
        (key) => !allowedFields.contains(key),
      );
      if (unexpected.isNotEmpty) {
        throw SyncValidationException(
          '$collectionName[$index] contem campo inesperado: ${unexpected.first}.',
        );
      }
    }

    for (final entry in schema.requiredFields.entries) {
      if (!record.containsKey(entry.key) || record[entry.key] == null) {
        throw SyncValidationException(
          '$collectionName[$index] sem campo obrigatorio ${entry.key}.',
        );
      }
      _validateField(
        collectionName,
        index,
        entry.key,
        record[entry.key],
        entry.value,
      );
    }

    for (final entry in schema.optionalFields.entries) {
      if (record.containsKey(entry.key) && record[entry.key] != null) {
        _validateField(
          collectionName,
          index,
          entry.key,
          record[entry.key],
          entry.value,
        );
      }
    }

    final id = record['id'];
    if (id is! String || id.trim().isEmpty) {
      throw SyncValidationException('$collectionName[$index] possui ID vazio.');
    }
  }

  void _validateField(
    String collectionName,
    int index,
    String field,
    Object? value,
    SyncFieldRule rule,
  ) {
    final validType = switch (rule.type) {
      SyncFieldType.string => value is String,
      SyncFieldType.integer => value is int,
      SyncFieldType.boolean => value is bool,
      SyncFieldType.number => value is num,
      SyncFieldType.map => value is Map,
      SyncFieldType.list => value is List,
    };

    if (!validType) {
      throw SyncValidationException(
        '$collectionName[$index].$field possui tipo invalido.',
      );
    }

    if (value is String &&
        rule.maxLength != null &&
        value.length > rule.maxLength!) {
      throw SyncValidationException(
        '$collectionName[$index].$field excede o limite de texto.',
      );
    }
  }

  void _validateRelations(Map<String, List<Map<String, dynamic>>> collections) {
    final idsByCollection = <String, Set<String>>{
      for (final entry in collections.entries)
        entry.key: entry.value.map((record) => record['id'] as String).toSet(),
    };

    for (final entry in collections.entries) {
      final schema = SyncProtocol.collections[entry.key]!;
      for (final relation in schema.relations.entries) {
        final targetIds = idsByCollection[relation.value];
        for (final record in entry.value) {
          final relationValue = record[relation.key];
          if (relationValue == null) continue;
          if (targetIds == null || !targetIds.contains(relationValue)) {
            throw SyncValidationException(
              '${entry.key}.${relation.key} referencia ${relation.value} inexistente: $relationValue.',
            );
          }
        }
      }
    }
  }
}
