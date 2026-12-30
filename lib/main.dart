import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app.dart';
import 'repositories/supabase_auth_repository.dart';
import 'services/auth/local_mock_auth_gateway.dart';
import 'services/auth_controller.dart';
import 'services/database/local_database_service.dart';
import 'services/product_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final service = ProductService();
  // يعمل التطبيق محلياً بقاعدة بيانات SQLite بالكامل دون إنترنت.
  if (!kIsWeb) {
    try {
      final db = LocalDatabaseService();
      service.attachDatabase(db);
      await service.hydrateFromSqlite();
    } catch (e, st) {
      debugPrint('SQLite initialization failed: $e\n$st');
    }
  }

  // تسجيل دخول تجريبي محلي يعمل بالكامل دون إنترنت أو خادم خارجي.
  final authRepository = SupabaseAuthRepository(
    LocalMockAuthGateway(defaultShopName: service.settings.storeName),
  );
  final authController = AuthController(authRepository, isDemoMode: true);
  await authController.initialize();

  runApp(ThamanApp(service: service, authController: authController));
}
