import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/premium_deep_link.dart';

void main() {
  test('aceita link de edital premium com identificador válido', () {
    expect(
      editalPremiumDoLink(Uri.parse('cronoseditais://premium?id=policia-2026')),
      'policia-2026',
    );
  });

  test('rejeita link fora do esquema e identificador inválido', () {
    expect(
      editalPremiumDoLink(
        Uri.parse('https://cronoseditais.vercel.app/premium?id=x'),
      ),
      isNull,
    );
    expect(
      editalPremiumDoLink(
        Uri.parse('cronoseditais://premium?id=../../arquivo'),
      ),
      isNull,
    );
  });
}
