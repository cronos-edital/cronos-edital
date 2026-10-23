import 'package:admin_mobile/data/admin_endpoint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts only the canonical HostGator admin origin', () {
    final endpoint = AdminEndpoint.validar('https://admin.tapiocageek.com.br');

    expect(endpoint, AdminEndpoint.canonical);
  });

  test('rejects every non-canonical endpoint variant', () {
    const invalidEndpoints = <String>[
      'http://admin.tapiocageek.com.br',
      'https://fedora.tail14818a.ts.net',
      'https://localhost',
      'https://127.0.0.1',
      'https://192.168.0.10',
      'https://cronoseditais.local',
      'https://cronoseditais.vercel.app',
      'https://api.tapiocageek.com.br',
      'https://admin.tapiocageek.com.br.evil.example',
      'https://admin.tapiocageek.com.br/admin',
      'https://admin.tapiocageek.com.br?mode=admin',
      'https://admin.tapiocageek.com.br#admin',
      'https://admin@admin.tapiocageek.com.br',
      'https://admin.tapiocageek.com.br:443',
    ];

    for (final endpoint in invalidEndpoints) {
      expect(
        () => AdminEndpoint.validar(endpoint),
        throwsFormatException,
        reason: endpoint,
      );
    }
  });
}
