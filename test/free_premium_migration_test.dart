import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'documenta a migração para Free/Premium sem ocultar licença offline',
    () {
      final document = File(
        'DOCS/ISSUE_31_LICENCIAMENTO_ANTI_ADULTERACAO.md',
      ).readAsStringSync();

      expect(document, contains('Free por padrão'));
      expect(document, contains('licença offline assinada'));
      expect(document, isNot(contains('não usa mais código de licença')));
    },
  );

  test(
    'bootstrap remove o licenciamento legado antes de iniciar o Premium',
    () {
      final mainSource = File('lib/main.dart').readAsStringSync();
      final cleanupSource = File(
        'lib/servicos/legacy_license_cleanup.dart',
      ).readAsStringSync();

      expect(mainSource, contains('await LegacyLicenseCleanup.run()'));
      expect(mainSource, contains('await PremiumGate.instance.initialize()'));
      expect(cleanupSource, contains("'ct_licenca_codigo'"));
      expect(cleanupSource, contains("'ct_licenca_validada'"));
    },
  );
}
