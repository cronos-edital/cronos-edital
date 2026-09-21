import 'domain_parse_exception.dart';

class DomainValueReader {
  const DomainValueReader._();

  static Object? _firstValue(
    Map<String, dynamic> json,
    String field,
    Iterable<String> aliases,
  ) {
    if (json.containsKey(field)) return json[field];
    for (final alias in aliases) {
      if (json.containsKey(alias)) return json[alias];
    }
    return null;
  }

  static String requiredString(
    Map<String, dynamic> json, {
    required String entity,
    required String field,
    Iterable<String> aliases = const [],
  }) {
    final value = _firstValue(json, field, aliases);
    if (value is! String || value.trim().isEmpty) {
      throw DomainParseException(
        entity: entity,
        field: field,
        message: 'campo obrigatório ausente, vazio ou com tipo inválido',
      );
    }
    return value.trim();
  }

  static String? optionalString(
    Map<String, dynamic> json, {
    required String entity,
    required String field,
    Iterable<String> aliases = const [],
  }) {
    final value = _firstValue(json, field, aliases);
    if (value == null) return null;
    if (value is! String) {
      throw DomainParseException(
        entity: entity,
        field: field,
        message: 'esperado String, recebido ${value.runtimeType}',
      );
    }
    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  static bool? optionalBool(
    Map<String, dynamic> json, {
    required String entity,
    required String field,
    Iterable<String> aliases = const [],
  }) {
    final value = _firstValue(json, field, aliases);
    if (value == null) return null;
    if (value is bool) return value;
    if (value is int && (value == 0 || value == 1)) return value == 1;
    throw DomainParseException(
      entity: entity,
      field: field,
      message: 'esperado bool ou inteiro 0/1, recebido ${value.runtimeType}',
    );
  }

  static int? optionalInt(
    Map<String, dynamic> json, {
    required String entity,
    required String field,
    Iterable<String> aliases = const [],
  }) {
    final value = _firstValue(json, field, aliases);
    if (value == null) return null;
    if (value is int) return value;
    throw DomainParseException(
      entity: entity,
      field: field,
      message: 'esperado int, recebido ${value.runtimeType}',
    );
  }

  static int requiredInt(
    Map<String, dynamic> json, {
    required String entity,
    required String field,
    Iterable<String> aliases = const [],
  }) {
    final value = optionalInt(
      json,
      entity: entity,
      field: field,
      aliases: aliases,
    );
    if (value == null) {
      throw DomainParseException(
        entity: entity,
        field: field,
        message: 'campo obrigatório ausente',
      );
    }
    return value;
  }

  static DateTime? optionalDateTime(
    Map<String, dynamic> json, {
    required String entity,
    required String field,
    Iterable<String> aliases = const [],
  }) {
    final raw = optionalString(
      json,
      entity: entity,
      field: field,
      aliases: aliases,
    );
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw DomainParseException(
        entity: entity,
        field: field,
        message: 'data/hora inválida: $raw',
      );
    }
    return parsed;
  }

  static Map<String, dynamic> extras(
    Map<String, dynamic> json,
    Iterable<String> knownKeys,
  ) {
    final known = knownKeys.toSet();
    return Map.unmodifiable(
      Map<String, dynamic>.fromEntries(
        json.entries.where((entry) => !known.contains(entry.key)),
      ),
    );
  }
}
