import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/app.dart';

void main() {
  testWidgets('ThamanApp renders without errors', (WidgetTester tester) async {
    await tester.pumpWidget(const ThamanApp());
    await tester.pump(); // allow FutureBuilder to settle

    // التحقق من وجود عنوان التطبيق
    expect(find.text('ثمن'), findsWidgets);
  });

  testWidgets('NavigationBar has 5 destinations', (WidgetTester tester) async {
    await tester.pumpWidget(const ThamanApp());
    await tester.pump();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
  });
}
