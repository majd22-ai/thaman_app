import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/core/theme/app_theme.dart';
import 'package:thaman_app/features/pricing/update_screen.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/services/product_service.dart';
import 'package:thaman_app/services/session_scope.dart';

Future<void> openPricing(WidgetTester tester, ProductService service) async {
  await tester.pumpWidget(
    SessionScope(
      service: service,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Scaffold(body: UpdateScreen(productId: 'p1')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'canceling product change keeps displayed selection and target consistent',
    (tester) async {
      final s = ProductService();
      await openPricing(tester, s);
      await tester.scrollUntilVisible(
        find.byKey(const Key('pricing-buy')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('pricing-buy')),
          matching: find.byType(TextFormField),
        ),
        '100',
      );
      await tester.scrollUntilVisible(
        find.byType(DropdownButtonFormField<String>),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('سكر').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byType(DropdownButton<String>).first,
            )
            .value,
        'p1',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('save-prices')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save-prices')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-prices')));
      await tester.pumpAndSettle();
      expect(s.history.single.after.id, 'p1');
      expect(s.product('p2')!.buy, 9500);
    },
  );
  testWidgets(
    'updated default profit settings reach untouched retained calculator',
    (tester) async {
      final s = ProductService();
      await openPricing(tester, s);
      await tester.scrollUntilVisible(
        find.byKey(const Key('pricing-buy')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('pricing-buy')),
          matching: find.byType(TextFormField),
        ),
        '100',
      );
      s.saveSettings(
        const AppSettings(profitMethod: ProfitMethod.fixed, profitValue: 20),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('حاسبة سعر البيع'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('سعر البيع المقترح: 120.000 ر.ي'), findsOneWidget);
    },
  );
}
