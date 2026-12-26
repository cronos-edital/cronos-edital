// Fabrica do sqflite para desktop nativo (Linux e Windows). Em plataformas com dart:io
// usa o SQLite nativo via sqflite_common_ffi; no web nao e usada.
export 'fabrica_sqflite_desktop_stub.dart'
    if (dart.library.io) 'fabrica_sqflite_desktop_io.dart';
