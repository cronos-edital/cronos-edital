import 'package:intl/intl.dart';

/// Formatos de apresentação compartilhados, sempre em português do Brasil.
abstract final class AppFormat {
  static const String locale = 'pt_BR';

  static String date(DateTime value) => DateFormat.yMMMd(locale).format(value);

  static String number(num value) =>
      NumberFormat.decimalPattern(locale).format(value);
}
