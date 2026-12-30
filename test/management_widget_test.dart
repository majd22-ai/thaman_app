import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/core/theme/app_theme.dart';
import 'package:thaman_app/features/products/product_details_screen.dart';
import 'package:thaman_app/features/settings/settings_screen.dart';
import 'package:thaman_app/features/staff/staff_screen.dart';
import 'package:thaman_app/features/history/history_screen.dart';
import 'package:thaman_app/services/product_service.dart';
import 'package:thaman_app/services/session_scope.dart';

Future<void> mount(WidgetTester tester, ProductService s, Widget page) async {
  await tester.pumpWidget(
    SessionScope(
      service: s,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('history search text survives scrolling away and back', (
    tester,
  ) async {
    final s = ProductService();
    for (var i = 1; i <= 25; i++) {
      await s.updatePrice(id: 'p1', buy: i.toDouble(), sell: i + 10.0);
    }
    await mount(tester, s, const HistoryScreen());
    await tester.enterText(find.byType(TextField), 'ارز');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('ارز'), findsOneWidget);
  });
  testWidgets(
    'deleting a product requires confirmation and retains its history',
    (tester) async {
      final s = ProductService();
      await s.updatePrice(id: 'p1', buy: 100, sell: 125);
      await mount(tester, s, const ProductDetailsScreen(productId: 'p1'));
      await reveal(tester, find.text('حذف المنتج'));
      await tester.tap(find.text('حذف المنتج'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(s.product('p1'), isNotNull);
      await tester.tap(find.text('حذف المنتج'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();
      expect(s.product('p1'), isNull);
      expect(s.history.single.before.buy, 12000);
    },
  );
  testWidgets('user dialog creates and edits local viewer accounts', (
    tester,
  ) async {
    final s = ProductService();
    await mount(tester, s, const StaffScreen());
    await tester.tap(find.text('إضافة مستخدم'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم المستخدم'),
      'خالد',
    );
    await tester.tap(find.text('حفظ المستخدم'));
    await tester.pumpAndSettle();
    expect(s.users.length, 3);
    expect(s.users.last.name, 'خالد');
    await reveal(tester, find.text('خالد'));
    final card = find
        .ancestor(of: find.text('خالد'), matching: find.byType(Card))
        .first;
    await tester.tap(find.descendant(of: card, matching: find.text('تعديل')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم المستخدم'),
      'خالد المعدّل',
    );
    await tester.tap(find.text('حفظ المستخدم'));
    await tester.pumpAndSettle();
    expect(s.users.last.name, 'خالد المعدّل');
    expect(s.activities.length, 2);
  });
  testWidgets(
    'settings keep Yemeni Rial locked and save store name without repricing',
    (tester) async {
      final s = ProductService();
      await mount(tester, s, const SettingsScreen());
      expect(find.text('العملة: الريال اليمني (ر.ي)'), findsOneWidget);
      await reveal(tester, find.text('حفظ الإعدادات'));
      await tester.tap(find.text('حفظ الإعدادات'));
      await tester.pumpAndSettle();
      expect(s.settings.currency, 'ر.ي');
      expect(s.product('p1')!.buy, 12000);
      await reveal(tester, find.text('وحدات القياس'));
      await tester.tap(find.text('وحدات القياس'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-unit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم الوحدة'),
        'نصف كجم',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'معامل التحويل إلى المرجع'),
        '500',
      );
      await tester.tap(find.text('حفظ الوحدة'));
      await tester.pumpAndSettle();
      expect(s.convertUnits(2, 'نصف كجم', 'كجم'), 1);
    },
  );
}
