import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:thaman_app/models/product.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/services/database/local_database_service.dart';
import 'package:thaman_app/services/product_service.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('thaman_app_sqlite_');
    dbPath = p.join(tempDir.path, 'app_test.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('offline app seeds defaults once and persists all edits across restart', () async {
    // 1. أول تشغيل للتطبيق
    final db1 = LocalDatabaseService(
      factory: databaseFactoryFfi,
      dbPath: dbPath,
    );
    final app1 = ProductService()..attachDatabase(db1);
    await app1.hydrateFromSqlite();
    expect(app1.products.length, 6);

    // إضافة منتج جديد
    app1.saveProduct(
      const Product(
        id: 'p-new',
        name: 'قهوة يمنية',
        unit: 'كجم',
        buy: 4000,
        unitCost: 4000,
        sell: 5000,
      ),
      isNew: true,
    );
    // تحديث سعر بالعدد
    app1.updateProductPricing(
      id: 'p3',
      purchaseMethod: PurchaseMethod.piece,
      quantity: 4,
      totalPurchaseAmount: 2000,
      profitMethod: ProfitMethod.costPercent,
      profitValue: 20,
      sell: 600,
    );
    // تعديل اسم المتجر
    app1.saveSettings(
      const AppSettings(storeName: 'بقالة الأمل', currency: 'ر.ي'),
    );
    // حذف منتج
    await app1.delete('p6');
    await app1.flushPersistence();
    await db1.close();

    // 2. إعادة فتح التطبيق من نفس قاعدة البيانات SQLite
    final db2 = LocalDatabaseService(
      factory: databaseFactoryFfi,
      dbPath: dbPath,
    );
    final app2 = ProductService()..attachDatabase(db2);
    await app2.hydrateFromSqlite();

    expect(app2.settings.storeName, 'بقالة الأمل');
    expect(app2.settings.currency, 'ر.ي');
    expect(app2.product('p-new')?.name, 'قهوة يمنية');
    expect(app2.product('p3')?.unitCost, 500);
    expect(app2.product('p3')?.sell, 600);
    expect(app2.product('p6'), isNull);
    expect(app2.products.length, 6); // 6 - 1 deleted + 1 added
    expect(app2.history.length, 1);

    await db2.close();
  });
}
