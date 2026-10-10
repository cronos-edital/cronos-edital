import 'package:admin_mobile/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the administrative Material 3 application shell', (
    tester,
  ) async {
    await tester.pumpWidget(const AdminMobileApp());

    expect(find.text(adminAppTitle), findsOneWidget);
    expect(adminAndroidPackage, 'com.cronoseditais.admin');
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme?.useMaterial3, isTrue);
  });
}
