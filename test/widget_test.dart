import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/app.dart';
import 'package:thaman_app/core/constants/app_colors.dart';

void main() {
  testWidgets('header follows scroll position and restores per tab', (
    tester,
  ) async {
    await tester.pumpWidget(const ThamanApp());
    await tester.pumpAndSettle();
    Color? headerColor() =>
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor;
    expect(headerColor(), AppColors.bg);

    final list = find.byType(ListView).hitTestable().first;
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(headerColor(), AppColors.deep);

    await tester.tap(find.text('المنتجات').last);
    await tester.pumpAndSettle();
    expect(headerColor(), AppColors.bg);
    await tester.tap(find.text('الرئيسية').last);
    await tester.pumpAndSettle();
    expect(headerColor(), AppColors.deep);

    await tester.drag(
      find.byType(ListView).hitTestable().first,
      const Offset(0, 1500),
    );
    await tester.pumpAndSettle();
    expect(headerColor(), AppColors.bg);
  });

  testWidgets('ThamanApp renders without errors', (WidgetTester tester) async {
    await tester.pumpWidget(const ThamanApp());
    await tester.pump(); // allow FutureBuilder to settle

    // التحقق من وجود عنوان التطبيق
    expect(find.text('ثَمَن'), findsWidgets);
  });

  testWidgets('NavigationBar has 5 destinations', (WidgetTester tester) async {
    await tester.pumpWidget(const ThamanApp());
    await tester.pump();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
  });
}
