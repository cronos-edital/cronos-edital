import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/widgets/offline_license_sheet.dart';

void main() {
  testWidgets('mostra a chave Pix, o titular e os valores dos planos', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: OfflineLicenseSheet())),
    );
    await tester.pump();

    expect(find.text('Pagar com Pix'), findsOneWidget);
    expect(find.text('frahcoutinho@hotmail.com.br'), findsOneWidget);
    expect(find.text('Francisco Henrique Almeida Coutinho'), findsOneWidget);
    expect(find.textContaining('R\$ 15,00/mês'), findsOneWidget);
    expect(find.textContaining('R\$ 150,00/ano'), findsOneWidget);
  });

  testWidgets('copia a chave Pix para a área de transferência ao tocar', (
    tester,
  ) async {
    String? copiado;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiado = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: OfflineLicenseSheet())),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Copiar chave Pix'));
    await tester.pump();

    expect(copiado, 'frahcoutinho@hotmail.com.br');
    expect(find.text('Chave Pix copiada.'), findsOneWidget);
  });
}
