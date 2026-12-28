import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'INTERNET só existe para a busca sob demanda no cadastro de edital e para a sincronização opcional com o Google Drive',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml');
      expect(manifest.existsSync(), isTrue);
      expect(
        manifest.readAsStringSync(),
        contains('android.permission.INTERNET'),
      );
    },
  );

  test(
    'só a busca de edital e a sincronização opcional usam o pacote http',
    () {
      final usam = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => f.readAsStringSync().contains("package:http/"))
          .map((f) => f.path)
          .toList();
      expect(usam..sort(), [
        'lib/servicos/busca_online_edital.dart',
        'lib/sync/drive/drive_transport.dart',
        'lib/sync/drive/google_auth.dart',
        'lib/sync/webdav/webdav_transport.dart',
      ]);
    },
  );
}
