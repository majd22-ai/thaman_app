import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/core/theme/app_theme.dart';
import 'package:thaman_app/features/home/home_screen.dart';
import 'package:thaman_app/features/products/product_details_screen.dart';
import 'package:thaman_app/features/settings/settings_screen.dart';
import 'package:thaman_app/features/staff/staff_screen.dart';
import 'package:thaman_app/services/product_service.dart';
import 'package:thaman_app/services/session_scope.dart';

void main() {
  testWidgets('home details settings and staff fit a narrow Arabic viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final page in [
      const HomeScreen(),
      const ProductDetailsScreen(productId: 'p1'),
      const SettingsScreen(),
      const StaffScreen(),
    ]) {
      await tester.pumpWidget(
        SessionScope(
          service: ProductService(),
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Scaffold(body: page),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: page.runtimeType.toString(),
      );
      await tester.pumpWidget(const SizedBox());
    }
  });
}
