// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'Cronos Edital';

  @override
  String editalCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count editais cadastrados',
      one: '1 edital cadastrado',
      zero: 'Nenhum edital cadastrado',
    );
    return '$_temp0';
  }

  @override
  String freeEditalUsage(int used, int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      used,
      locale: localeName,
      other: 'editais usados',
      one: 'edital usado',
      zero: 'editais usados',
    );
    return '$used/$limit $_temp0';
  }
}

/// The translations for Portuguese, as used in Brazil (`pt_BR`).
class AppLocalizationsPtBr extends AppLocalizationsPt {
  AppLocalizationsPtBr() : super('pt_BR');

  @override
  String get appTitle => 'Cronos Edital';

  @override
  String editalCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count editais cadastrados',
      one: '1 edital cadastrado',
      zero: 'Nenhum edital cadastrado',
    );
    return '$_temp0';
  }

  @override
  String freeEditalUsage(int used, int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      used,
      locale: localeName,
      other: 'editais usados',
      one: 'edital usado',
      zero: 'editais usados',
    );
    return '$used/$limit $_temp0';
  }
}
