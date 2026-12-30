import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/app.dart';
import 'package:thaman_app/repositories/supabase_auth_repository.dart';
import 'package:thaman_app/services/auth/local_mock_auth_gateway.dart';
import 'package:thaman_app/services/auth_controller.dart';
import 'package:thaman_app/services/product_service.dart';

void main() {
  group('LocalMockAuthGateway & AuthController', () {
    late LocalMockAuthGateway gateway;
    late SupabaseAuthRepository repo;
    late AuthController controller;

    setUp(() {
      gateway = LocalMockAuthGateway();
      repo = SupabaseAuthRepository(gateway);
      controller = AuthController(repo, isDemoMode: true);
    });

    test('starts unauthenticated after initialize', () async {
      await controller.initialize();
      expect(controller.status, AuthStatus.unauthenticated);
      expect(controller.currentUser, isNull);
    });

    test('signs in as demo manager with full privileges', () async {
      await controller.initialize();
      final ok = await controller.signIn(
        email: LocalMockAuthGateway.demoManagerEmail,
        password: LocalMockAuthGateway.demoPassword,
      );
      expect(ok, isTrue);
      expect(controller.status, AuthStatus.authenticated);
      expect(controller.isAdmin, isTrue);
      expect(controller.currentUser?.id, 'u1');
    });

    test('signs in as demo viewer without manager privileges', () async {
      await controller.initialize();
      final ok = await controller.signIn(
        email: LocalMockAuthGateway.demoViewerEmail,
        password: LocalMockAuthGateway.demoPassword,
      );
      expect(ok, isTrue);
      expect(controller.isAdmin, isFalse);
      expect(controller.currentUser?.id, 'u2');
    });

    test('rejects invalid password with Arabic error message', () async {
      await controller.initialize();
      final ok = await controller.signIn(
        email: LocalMockAuthGateway.demoManagerEmail,
        password: 'wrong',
      );
      expect(ok, isFalse);
      expect(controller.status, AuthStatus.unauthenticated);
      expect(controller.errorMessage, isNotNull);
    });

    test('registers new shop owner locally and signs in again', () async {
      await controller.initialize();
      final registered = await controller.registerShopOwner(
        shopName: 'بقالة النور',
        fullName: 'محمد التاجر',
        email: 'owner@local.test',
        password: 'secret',
      );
      expect(registered, isTrue);
      expect(controller.currentShopName, 'بقالة النور');
      expect(controller.currentUser?.name, 'محمد التاجر');
      expect(controller.isAdmin, isTrue);

      await controller.signOut();
      expect(controller.status, AuthStatus.unauthenticated);

      final loggedInAgain = await controller.signIn(
        email: 'owner@local.test',
        password: 'secret',
      );
      expect(loggedInAgain, isTrue);
      expect(controller.currentShopName, 'بقالة النور');
    });

    test('mock Google sign-in authenticates as demo manager', () async {
      await controller.initialize();
      await controller.signInWithGoogle();
      expect(controller.status, AuthStatus.authenticated);
      expect(controller.currentUser?.id, 'u1');
    });
  });

  group('ThamanApp with local mock login widget flow', () {
    testWidgets('shows AuthScreen, quick logs in as viewer, signs out', (
      tester,
    ) async {
      final service = ProductService();
      final auth = AuthController(
        SupabaseAuthRepository(LocalMockAuthGateway()),
        isDemoMode: true,
      );
      await auth.initialize();

      await tester.pumpWidget(
        ThamanApp(service: service, authController: auth),
      );
      await tester.pumpAndSettle();

      // تمرير للأسفل لإظهار بطاقة الحسابات التجريبية والضغط على زر الدخول السريع كمشاهد
      final demoViewer = find.byKey(const Key('auth-demo-viewer'));
      await tester.scrollUntilVisible(
        demoViewer,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('auth-demo-card')), findsOneWidget);
      await tester.tap(demoViewer);
      await tester.pumpAndSettle();

      // التحقق من دخول التطبيق بصلاحية مشاهد فقط
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(service.canManage, isFalse);
      expect(service.currentUser.id, 'u2');

      // تسجيل الخروج من قائمة المستخدم
      await tester.tap(find.byKey(const Key('switch-user')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sheet-sign-out')));
      await tester.pumpAndSettle();

      // العودة لشاشة تسجيل الدخول
      expect(find.byKey(const Key('auth-submit')), findsOneWidget);
      expect(auth.status, AuthStatus.unauthenticated);

      // فتح شاشة تسجيل محل جديد المستقلة (الواجهة 2)
      await tester.tap(find.byKey(const Key('open-register-screen')));
      await tester.pumpAndSettle();
      expect(find.text('إنشاء حساب صاحب محل'), findsOneWidget);
      expect(find.byKey(const Key('auth-shop-name')), findsOneWidget);
    });
  });
}
