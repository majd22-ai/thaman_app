import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app.dart';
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

  runApp(ThamanApp(service: service));
}
