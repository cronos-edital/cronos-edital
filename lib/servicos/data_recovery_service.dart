import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../log_utils.dart';

class DataRecoveryBackup {
  const DataRecoveryBackup({
    required this.id,
    required this.sourceKey,
    required this.reason,
    required this.createdAt,
    required this.payloadLength,
    required this.error,
    required this.affectedRecordIds,
  });

  final String id;
  final String sourceKey;
  final String reason;
  final String createdAt;
  final int payloadLength;
  final String error;
  final List<String> affectedRecordIds;

  Map<String, dynamic> toMap() => {
    'id': id,
    'sourceKey': sourceKey,
    'reason': reason,
    'createdAt': createdAt,
    'payloadLength': payloadLength,
    'error': error,
    'affectedRecordIds': affectedRecordIds,
  };

  factory DataRecoveryBackup.fromMap(Map<String, dynamic> map) {
    return DataRecoveryBackup(
      id: map['id']?.toString() ?? '',
      sourceKey: map['sourceKey']?.toString() ?? '',
      reason: map['reason']?.toString() ?? '',
      createdAt: map['createdAt']?.toString() ?? '',
      payloadLength: int.tryParse(map['payloadLength']?.toString() ?? '') ?? 0,
      error: map['error']?.toString() ?? '',
      affectedRecordIds: (map['affectedRecordIds'] is List)
          ? (map['affectedRecordIds'] as List)
                .map((item) => item.toString())
                .toList()
          : const [],
    );
  }
}

/// Preserva snapshots locais antes de operações destrutivas e mantém o valor
/// bruto de JSON corrompido disponível para diagnóstico/exportação.
///
/// O payload e os metadados ficam em chaves separadas no SharedPreferences.
/// Isso evita depender de um único "índice JSON" que também poderia ser
/// corrompido e perder a referência de todos os backups de uma vez.
class DataRecoveryService {
  const DataRecoveryService._();

  static const _metadataPrefix = 'ct_recovery_meta_v1_';
  static const _payloadPrefix = 'ct_recovery_payload_v1_';

  static Future<DataRecoveryBackup> preserve({
    required SharedPreferences prefs,
    required String sourceKey,
    required String rawValue,
    required String reason,
    Object? error,
    Iterable<String> affectedRecordIds = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final id = '${now.microsecondsSinceEpoch}_${_sanitize(sourceKey)}';
    final backup = DataRecoveryBackup(
      id: id,
      sourceKey: sourceKey,
      reason: reason,
      createdAt: now.toIso8601String(),
      payloadLength: rawValue.length,
      error: error?.toString() ?? '',
      affectedRecordIds: affectedRecordIds.toSet().toList()..sort(),
    );

    final payloadSaved = await prefs.setString('$_payloadPrefix$id', rawValue);
    if (!payloadSaved) {
      throw StateError('Não foi possível preservar o payload de $sourceKey.');
    }

    final metadataSaved = await prefs.setString(
      '$_metadataPrefix$id',
      jsonEncode(backup.toMap()),
    );
    if (!metadataSaved) {
      await prefs.remove('$_payloadPrefix$id');
      throw StateError('Não foi possível registrar o backup de $sourceKey.');
    }

    return backup;
  }

  static List<DataRecoveryBackup> list(SharedPreferences prefs) {
    final backups = <DataRecoveryBackup>[];
    final keys = prefs.getKeys().where(
      (key) => key.startsWith(_metadataPrefix),
    );

    for (final key in keys) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          backups.add(
            DataRecoveryBackup.fromMap(Map<String, dynamic>.from(decoded)),
          );
        }
      } catch (error, stackTrace) {
        logErroTratado('DataRecoveryService.list[$key]', error, stackTrace);
      }
    }

    backups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return backups;
  }

  static DataRecoveryBackup? getBackup(
    SharedPreferences prefs,
    String backupId,
  ) {
    final raw = prefs.getString('$_metadataPrefix$backupId');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return DataRecoveryBackup.fromMap(Map<String, dynamic>.from(decoded));
    } catch (error, stackTrace) {
      logErroTratado(
        'DataRecoveryService.getBackup[$backupId]',
        error,
        stackTrace,
      );
      return null;
    }
  }

  static String? readPayload(SharedPreferences prefs, String backupId) {
    return prefs.getString('$_payloadPrefix$backupId');
  }

  /// Exporta um pacote JSON válido mesmo quando o conteúdo original do backup
  /// é um JSON inválido. O valor bruto fica no campo `rawValue` para que possa
  /// ser analisado/reparado fora do aplicativo sem perda de bytes de texto.
  static Future<String> exportToFile(
    SharedPreferences prefs,
    String backupId,
  ) async {
    final metadata = getBackup(prefs, backupId);
    final payload = readPayload(prefs, backupId);
    if (metadata == null || payload == null) {
      throw StateError('Backup $backupId não encontrado.');
    }

    final baseDir = await getApplicationDocumentsDirectory();
    final recoveryDir = Directory(p.join(baseDir.path, 'cronos_recovery'));
    if (!await recoveryDir.exists()) {
      await recoveryDir.create(recursive: true);
    }

    final file = File(p.join(recoveryDir.path, '$backupId.json'));
    await file.writeAsString(
      const JsonEncoder.withIndent(
        '  ',
      ).convert({'metadata': metadata.toMap(), 'rawValue': payload}),
      flush: true,
    );
    return file.path;
  }

  static Future<void> delete(SharedPreferences prefs, String backupId) async {
    await prefs.remove('$_metadataPrefix$backupId');
    await prefs.remove('$_payloadPrefix$backupId');
  }

  static String _sanitize(String value) {
    return value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }
}
