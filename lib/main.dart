import 'package:flutter/material.dart';
import 'app.dart';
import 'repositories/supabase_auth_repository.dart';
import 'services/auth/local_mock_auth_gateway.dart';
import 'services/auth_controller.dart';
import 'services/product_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // يعمل التطبيق ببيانات تجريبية داخل الذاكرة فقط دون أي قاعدة بيانات.
  final service = ProductService();

  // تسجيل دخول إجباري تجريبي قبل فتح الصفحة الرئيسية.
  final authRepository = SupabaseAuthRepository(
    LocalMockAuthGateway(defaultShopName: service.settings.storeName),
  );
  final authController = AuthController(authRepository, isDemoMode: true);
  await authController.initialize();

  runApp(ThamanApp(service: service, authController: authController));
}
