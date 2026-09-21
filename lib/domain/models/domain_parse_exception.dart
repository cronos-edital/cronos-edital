class DomainParseException implements Exception {
  final String entity;
  final String field;
  final String message;

  const DomainParseException({
    required this.entity,
    required this.field,
    required this.message,
  });

  @override
  String toString() => 'DomainParseException($entity.$field): $message';
}
