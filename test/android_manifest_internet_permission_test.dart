import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('INTERNET só existe para a busca sob demanda no cadastro de edital', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml');
    expect(manifest.existsSync(), isTrue);
    expect(
      manifest.readAsStringSync(),
      contains('android.permission.INTERNET'),
    );
  });

  test('somente busca_online_edital.dart usa o pacote http', () {
    final usam = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.readAsStringSync().contains("package:http/"))
        .map((f) => f.path)
        .toList();
    expect(usam, ['lib/servicos/busca_online_edital.dart']);
  });
}
