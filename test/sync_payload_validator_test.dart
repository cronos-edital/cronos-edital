import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/sync/protocol/sync_payload_validator.dart';
import 'package:tracker_editais/sync/protocol/sync_protocol.dart';

void main() {
  const validator = SyncPayloadValidator();

  Map<String, dynamic> validPayload() => <String, dynamic>{
    'protocolVersion': SyncProtocol.protocolVersion,
    'schemaVersion': SyncProtocol.schemaVersion,
    'collections': <String, dynamic>{
      'ct_concursos': <dynamic>[
        <String, dynamic>{'id': 'c1', 'nome': 'Concurso 1'},
      ],
      'ct_materias': <dynamic>[
        <String, dynamic>{'id': 'm1', 'concursoId': 'c1', 'nome': 'Materia 1'},
      ],
    },
  };

  test('aceita payload valido e completo', () {
    final result = validator.validate(validPayload());

    expect(result.protocolVersion, SyncProtocol.protocolVersion);
    expect(result.schemaVersion, SyncProtocol.schemaVersion);
    expect(result.collections['ct_concursos'], hasLength(1));
  });

  test('rejeita versao de protocolo incompativel', () {
    final payload = validPayload()..['protocolVersion'] = 999;

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita versao de schema incompativel', () {
    final payload = validPayload()..['schemaVersion'] = 999;

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita payload sem collections', () {
    final payload = validPayload()..remove('collections');

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita payload inesperadamente vazio', () {
    final payload = validPayload()..['collections'] = <String, dynamic>{};

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita colecao inesperadamente vazia', () {
    final payload = validPayload();
    (payload['collections'] as Map<String, dynamic>)['ct_concursos'] =
        <dynamic>[];

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita campo obrigatorio ausente', () {
    final payload = validPayload();
    final concursos =
        (payload['collections'] as Map<String, dynamic>)['ct_concursos']
            as List<dynamic>;
    concursos[0] = <String, dynamic>{'id': 'c1'};

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita tipo invalido', () {
    final payload = validPayload();
    final concursos =
        (payload['collections'] as Map<String, dynamic>)['ct_concursos']
            as List<dynamic>;
    concursos[0] = <String, dynamic>{'id': 'c1', 'nome': 123};

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita texto acima do limite', () {
    final payload = validPayload();
    final concursos =
        (payload['collections'] as Map<String, dynamic>)['ct_concursos']
            as List<dynamic>;
    concursos[0] = <String, dynamic>{
      'id': 'c1',
      'nome': 'x' * (SyncProtocol.maxShortTextLength + 1),
    };

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita IDs duplicados', () {
    final payload = validPayload();
    (payload['collections']
        as Map<String, dynamic>)['ct_concursos'] = <dynamic>[
      <String, dynamic>{'id': 'c1', 'nome': 'Concurso 1'},
      <String, dynamic>{'id': 'c1', 'nome': 'Concurso repetido'},
    ];

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita relacao invalida', () {
    final payload = validPayload();
    final materias =
        (payload['collections'] as Map<String, dynamic>)['ct_materias']
            as List<dynamic>;
    materias[0] = <String, dynamic>{
      'id': 'm1',
      'concursoId': 'inexistente',
      'nome': 'Materia 1',
    };

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });

  test('rejeita quantidade excessiva de registros', () {
    final payload = validPayload();
    (payload['collections']
        as Map<String, dynamic>)['ct_concursos'] = List<dynamic>.generate(
      SyncProtocol.maxRecordsPerCollection + 1,
      (index) => <String, dynamic>{'id': 'c$index', 'nome': 'Concurso $index'},
    );

    expect(
      () => validator.validate(payload),
      throwsA(isA<SyncValidationException>()),
    );
  });
}
