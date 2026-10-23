import 'package:admin_mobile/data/admin_endpoint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts an explicitly configured HTTPS hosting origin', () {
    final endpoint = AdminEndpoint.validar(
      'https://admin.cronosedital.com.br',
      canonicalOrigin: 'https://admin.cronosedital.com.br',
    );
    expect(endpoint.toString(), 'https://admin.cronosedital.com.br');
    expect(
      () => AdminEndpoint.validar(
        'https://evil.example',
        canonicalOrigin: 'https://admin.cronosedital.com.br',
      ),
      throwsFormatException,
    );
    expect(
      () => AdminEndpoint.validar(
        'http://admin.cronosedital.com.br',
        canonicalOrigin: 'http://admin.cronosedital.com.br',
      ),
      throwsFormatException,
    );
  });

  test('accepts only the canonical HostGator origin', () {
    final endpoint = AdminEndpoint.validar('https://admin.tapiocageek.com.br');

    expect(endpoint, AdminEndpoint.canonical);
    expect(
      () => AdminEndpoint.validar('https://cronoseditais.vercel.app'),
      throwsFormatException,
    );
  });

  test('rejects every non-canonical endpoint variant', () {
    const invalidEndpoints = <String>[
      'http://cronoseditais.vercel.app',
      'https://fedora.tail14818a.ts.net',
      'https://localhost',
      'https://127.0.0.1',
      'https://192.168.0.10',
      'https://cronoseditais.local',
      'https://other.vercel.app',
      'https://cronoseditais.vercel.app.evil.example',
      'https://cronoseditais.vercel.app/admin',
      'https://cronoseditais.vercel.app?mode=admin',
      'https://cronoseditais.vercel.app#admin',
      'https://admin@cronoseditais.vercel.app',
      'https://cronoseditais.vercel.app:443',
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
