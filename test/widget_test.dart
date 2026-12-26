import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cronos_edital/main.dart';

void main() {
  testWidgets('a app inicializa sem quebrar', (WidgetTester tester) async {
    await tester.pumpWidget(const CronosEditalApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
