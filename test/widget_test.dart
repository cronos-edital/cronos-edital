import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tracker_editais/main.dart';

void main() {
  testWidgets('a app inicializa sem quebrar', (WidgetTester tester) async {
    await tester.pumpWidget(const MeuRastreadorApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
