import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tracker_editais/cronometro_flutuante.dart';

void main() {
  testWidgets('cronômetro flutuante se adapta e expõe o botão de salvar', (
    tester,
  ) async {
    final segundos = ValueNotifier<int>(125);
    final pausado = ValueNotifier<bool>(false);
    final modo = ValueNotifier<ModoCronometro>(ModoCronometro.livre);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(260, 480),
          textScaler: TextScaler.linear(1.8),
        ),
        child: MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                CronometroFlutuanteWidget(
                  segundosNotifier: segundos,
                  isPausedNotifier: pausado,
                  modoNotifier: modo,
                  materiaNome: 'Matéria',
                  topicoNome: 'Tópico',
                  onMudarModo: (_) {},
                  onPauseToggle: () {},
                  onStopAndSave: (_) {},
                  onCloseDiscard: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Parar e salvar cronômetro'), findsOneWidget);
    expect(
      tester.getSize(find.byType(CronometroFlutuanteWidget)).width,
      lessThanOrEqualTo(244),
    );

    segundos.dispose();
    pausado.dispose();
    modo.dispose();
  });
}
