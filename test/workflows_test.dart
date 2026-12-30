import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/app.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/services/product_service.dart';

Future<void> tab(WidgetTester tester, String label) async {
  await tester.tap(
    find
        .descendant(of: find.byType(NavigationBar), matching: find.text(label))
        .last,
  );
  await tester.pumpAndSettle();
}

Future<void> more(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const Key('more-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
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
  testWidgets('manager adds a product and opens its details', (tester) async {
    final s = ProductService();
    await tester.pumpWidget(ThamanApp(service: s));
    await tester.pumpAndSettle();
    await tab(tester, 'المنتجات');
    await tester.tap(find.byKey(const Key('add-product')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم المنتج'),
      'شاي تجريبي',
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('العلبة').last);
    await tester.pumpAndSettle();
    await reveal(
      tester,
      find.widgetWithText(TextFormField, 'إجمالي سعر الشراء (للمنتج أو العبوة)'),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'إجمالي سعر الشراء (للمنتج أو العبوة)'),
      '10.125',
    );
    await reveal(
      tester,
      find.widgetWithText(TextFormField, 'سعر بيع التجزئة للوحدة'),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'سعر بيع التجزئة للوحدة'),
      '12.500',
    );
    await reveal(
      tester,
      find.widgetWithText(TextFormField, 'سعر بيع الجملة للوحدة'),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'سعر بيع الجملة للوحدة'),
      '11.750',
    );
    await reveal(tester, find.text('حفظ المنتج'));
    await tester.tap(find.text('حفظ المنتج'));
    await tester.pumpAndSettle();
    expect(s.products.length, 7);
    await tester.enterText(find.byKey(const Key('product-search')), 'شاي');
    await tester.pumpAndSettle();
    await tester.tap(find.text('شاي تجريبي'));
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل المنتج'), findsOneWidget);
    expect(find.textContaining('2.375'), findsOneWidget);
    expect(s.products.take(6).map((p) => p.id), [
      'p1',
      'p2',
      'p3',
      'p4',
      'p5',
      'p6',
    ]);
  });
  testWidgets(
    'search and price drafts survive tab navigation and save to history',
    (tester) async {
      final s = ProductService();
      await tester.pumpWidget(ThamanApp(service: s));
      await tester.pumpAndSettle();
      await tab(tester, 'المنتجات');
      await tester.enterText(find.byKey(const Key('product-search')), '  ارز ');
      await tester.pumpAndSettle();
      expect(find.text('أرز'), findsOneWidget);
      expect(find.text('سكر'), findsNothing);
      await tab(tester, 'الأسعار');
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('أرز').last);
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('pricing-buy')));
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('pricing-buy')),
          matching: find.byType(TextFormField),
        ),
        '١٠٠٫١٢٣',
      );
      await reveal(tester, find.byKey(const Key('pricing-sell')));
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('pricing-sell')),
          matching: find.byType(TextFormField),
        ),
        '125.456',
      );
      await tab(tester, 'المنتجات');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('product-search')))
            .controller!
            .text,
        '  ارز ',
      );
      await tab(tester, 'الأسعار');
      await tester.scrollUntilVisible(
        find.byKey(const Key('pricing-buy')),
        -300,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('١٠٠٫١٢٣'), findsOneWidget);
      await reveal(tester, find.byKey(const Key('save-prices')));
      await tester.tap(find.byKey(const Key('save-prices')));
      await tester.pumpAndSettle();
      expect(s.history.length, 1);
      expect(s.product('p1')!.buy, 100.123);
      await tab(tester, 'السجل');
      expect(find.text('أرز'), findsWidgets);
      await reveal(tester, find.textContaining('12000.000').first);
      expect(find.textContaining('12000.000'), findsWidgets);
    },
  );
  testWidgets(
    'all tabs and settings reports activity routes render without errors',
    (tester) async {
      await tester.pumpWidget(const ThamanApp());
      await tester.pumpAndSettle();
      for (final label in [
        'المنتجات',
        'الأسعار',
        'السجل',
        'المناوبون',
        'الرئيسية',
      ]) {
        await tab(tester, label);
        expect(tester.takeException(), isNull, reason: label);
      }
      await more(tester, 'الإعدادات');
      expect(find.text('إعدادات المتجر'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await more(tester, 'التقارير والتصدير');
      expect(find.text('تصدير PDF'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await more(tester, 'حاسبة سعر البيع');
      expect(find.text('حساب سعر البيع والربح'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await more(tester, 'وحدات القياس');
      expect(find.text('الوحدات المعتمدة'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await more(tester, 'محوّل الوحدات');
      expect(find.text('حاسبة تحويل الوحدات'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tab(tester, 'المناوبون');
      await tester.tap(find.text('عرض النشاط').first);
      await tester.pumpAndSettle();
      expect(find.text('سجل المستخدم'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('viewer can search and inspect but has no management actions', (
    tester,
  ) async {
    final s = ProductService();
    s.selectUser('u2');
    await tester.pumpWidget(ThamanApp(service: s));
    await tester.pumpAndSettle();
    expect(find.text('إضافة منتج'), findsNothing);
    await tab(tester, 'المنتجات');
    expect(find.byKey(const Key('add-product')), findsNothing);
    await tester.enterText(find.byKey(const Key('product-search')), 'سكر');
    await tester.pumpAndSettle();
    await tester.tap(find.text('سكر').last);
    await tester.pumpAndSettle();
    expect(find.text('تعديل بيانات المنتج'), findsNothing);
    expect(find.text('حذف المنتج'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await more(tester, 'التقارير والتصدير');
    expect(find.text('تصدير PDF'), findsNothing);
    expect(s.currentUser.role, UserRole.viewer);
  });
  testWidgets(
    'role simulation changes available actions without clearing products',
    (tester) async {
      final s = ProductService();
      await tester.pumpWidget(ThamanApp(service: s));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('switch-user')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سارة — مشاهدة تجريبية').last);
      await tester.pumpAndSettle();
      expect(s.canManage, isFalse);
      expect(find.text('إضافة منتج'), findsNothing);
      expect(s.products.length, 6);
    },
  );
}
