import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/data_recovery_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('preserva exatamente o conteúdo bruto de JSON corrompido', () async {
    final prefs = await SharedPreferences.getInstance();
    const rawCorrompido = '[{"id":"1"}, {quebrado]';

    final backup = await DataRecoveryService.preserve(
      prefs: prefs,
      sourceKey: 'ct_topicos',
      rawValue: rawCorrompido,
      reason: 'json_corrompido_em_leitura:test',
      error: const FormatException('JSON inválido'),
    );

    expect(DataRecoveryService.readPayload(prefs, backup.id), rawCorrompido);

    final backups = DataRecoveryService.list(prefs);
    expect(backups, hasLength(1));
    expect(backups.single.sourceKey, 'ct_topicos');
    expect(backups.single.reason, 'json_corrompido_em_leitura:test');
    expect(backups.single.error, contains('JSON inválido'));
    expect(backups.single.payloadLength, rawCorrompido.length);
  });

  test('snapshot registra os IDs potencialmente removidos', () async {
    final prefs = await SharedPreferences.getInstance();

    final backup = await DataRecoveryService.preserve(
      prefs: prefs,
      sourceKey: 'ct_topicos',
      rawValue: '[{"id":"a"},{"id":"b"}]',
      reason: 'antes_deduplicacao',
      affectedRecordIds: const ['b', 'a', 'b'],
    );

    final metadata = DataRecoveryService.getBackup(prefs, backup.id);
    expect(metadata, isNotNull);
    expect(metadata!.affectedRecordIds, ['a', 'b']);
  });

  test('excluir backup remove metadados e payload', () async {
    final prefs = await SharedPreferences.getInstance();

    final backup = await DataRecoveryService.preserve(
      prefs: prefs,
      sourceKey: 'ct_subtopicos',
      rawValue: '[]',
      reason: 'teste',
    );

    await DataRecoveryService.delete(prefs, backup.id);

    expect(DataRecoveryService.getBackup(prefs, backup.id), isNull);
    expect(DataRecoveryService.readPayload(prefs, backup.id), isNull);
    expect(DataRecoveryService.list(prefs), isEmpty);
  });
}
