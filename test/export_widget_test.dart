import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/core/theme/app_theme.dart';
import 'package:thaman_app/features/reports/reports_screen.dart';
import 'package:thaman_app/services/product_service.dart';
import 'package:thaman_app/services/session_scope.dart';

void main() {
  testWidgets(
    'Excel action sends a filtered real workbook to the Android save dialog',
    (tester) async {
      MethodCall? saved;
      const channel = MethodChannel('thaman/export');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        saved = call;
        return 'content://documents/thaman.xlsx';
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(
        SessionScope(
          service: ProductService(),
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const ReportsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ارز');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('تصدير Excel'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('تصدير Excel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تصدير Excel'));
      await tester.pumpAndSettle();
      expect(saved?.method, 'saveFile');
      final args = saved!.arguments as Map;
      expect(
        args['mimeType'],
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      expect(args['name'], endsWith('.xlsx'));
      final book = Excel.decodeBytes(args['bytes'] as Uint8List);
      expect(book.tables['الأسعار']!.rows.length, 2);
      expect(book.tables['الأسعار']!.rows[1][0]!.value.toString(), 'أرز');
      expect(find.textContaining('تم تجهيز الملف وحفظه'), findsOneWidget);
    },
  );
}
