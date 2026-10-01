import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('configura localização pt-BR e geração de mensagens Flutter', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final main = File('lib/main.dart').readAsStringSync();
    final config = File('l10n.yaml').readAsStringSync();

    expect(pubspec, contains('generate: true'));
    expect(pubspec, contains('flutter_localizations:'));
    expect(pubspec, contains('intl:'));
    expect(config, contains('template-arb-file: app_pt.arb'));
    expect(
      config,
      contains('output-localization-file: app_localizations.dart'),
    );
    expect(main, contains('AppLocalizations.localizationsDelegates'));
    expect(main, contains('AppLocalizations.supportedLocales'));
  });

  test('mensagens incluem pluralização e formatos pt-BR', () {
    final messages = File('lib/l10n/app_pt_BR.arb').readAsStringSync();
    final formats = File('lib/l10n/app_format.dart').readAsStringSync();

    expect(messages, contains('plural'));
    expect(messages, contains('appTitle'));
    expect(formats, contains("'pt_BR'"));
    expect(formats, contains('DateFormat'));
    expect(formats, contains('NumberFormat'));
  });
}
