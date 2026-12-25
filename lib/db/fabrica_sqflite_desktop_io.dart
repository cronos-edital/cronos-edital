import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DatabaseFactory fabricaSqfliteDesktop() {
  sqfliteFfiInit();
  return databaseFactoryFfi;
}
