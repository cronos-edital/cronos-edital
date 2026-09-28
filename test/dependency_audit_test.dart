import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final script = File('tool/dependency_audit.py');
  final fixtures = Directory('test/fixtures/dependency_audit');

  Future<({ProcessResult process, Directory output})> runAudit({
    required String responseFixture,
  }) async {
    final output = await Directory.systemTemp.createTemp(
      'dependency-audit-test-',
    );
    addTearDown(() => output.delete(recursive: true));

    final process = await Process.run('python3', <String>[
      script.path,
      '--deps-json',
      '${fixtures.path}/dependencies.json',
      '--osv-response',
      '${fixtures.path}/$responseFixture',
      '--offline',
      '--exceptions',
      'security/osv-exceptions.json',
      '--output-dir',
      output.path,
    ]);

    return (process: process, output: output);
  }

  test(
    'gera SBOM CycloneDX quando a auditoria não encontra vulnerabilidades',
    () async {
      final result = await runAudit(responseFixture: 'no_vulnerabilities.json');

      expect(
        result.process.exitCode,
        0,
        reason: result.process.stderr.toString(),
      );
      expect(result.output.existsSync(), isTrue);

      final bom = File('${result.output.path}/bom.cyclonedx.json');
      expect(bom.existsSync(), isTrue);
      final content =
          jsonDecode(bom.readAsStringSync()) as Map<String, dynamic>;
      expect(content['bomFormat'], 'CycloneDX');
      expect(content['specVersion'], '1.5');
      expect(
        (content['components'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map((component) => component['purl']),
        contains('pkg:pub/http@1.6.0'),
      );
    },
  );

  test('falha para vulnerabilidade alta não excepcionada', () async {
    final result = await runAudit(responseFixture: 'high_vulnerability.json');

    expect(result.process.exitCode, 1);
    expect(result.process.stdout, contains('OSV-TEST-HIGH'));
    expect(result.process.stdout, contains('HIGH'));
  });

  test(
    'falha fechada quando a resposta OSV não cobre todas as dependências',
    () async {
      final result = await runAudit(
        responseFixture: 'incomplete_response.json',
      );

      expect(result.process.exitCode, 2);
      expect(result.process.stderr, contains('incompleta'));
    },
  );

  test('pipeline bloqueia vulnerabilidades e publica SBOM como artefato', () {
    final pipeline = File('.gitlab/ci/dependency-review.yml');
    final content = pipeline.readAsStringSync();

    expect(content, contains('python3 tool/dependency_audit.py'));
    expect(content, contains('--fail-on-severity high'));
    expect(
      content,
      isNot(contains('dart pub outdated --no-dependency-overrides || true')),
    );
    expect(content, contains('security-reports/bom.cyclonedx.json'));
    expect(content, contains('security-reports/osv-vulnerabilities.json'));
  });
}
