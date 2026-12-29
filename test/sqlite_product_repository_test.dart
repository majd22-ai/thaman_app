import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:thaman_app/models/product.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/repositories/sqlite_product_repository.dart';
import 'package:thaman_app/services/database/local_database_service.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('thaman_sqlite_test_');
    dbPath = p.join(tempDir.path, 'thaman_test.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<({LocalDatabaseService db, SqliteProductRepository repo})> openShop(
    String shopId, {
    bool canManage = true,
  }) async {
    final db = LocalDatabaseService(
      factory: databaseFactoryFfi,
      dbPath: dbPath,
    );
    await db.ensureDefaultShop(shopId: shopId, storeName: 'متجر $shopId');
    final repo = SqliteProductRepository(
      databaseService: db,
      shopId: shopId,
      actorCanManage: canManage,
    );
    return (db: db, repo: repo);
  }

  test('adds, edits, updates prices (pack & piece), persists across reopen, and deletes', () async {
    final session1 = await openShop('shop-a');

    // 1. إضافة منتج وحفظه
    await session1.repo.add(
      const Product(
        id: 'p1',
        shopId: 'shop-a',
        name: 'زيت طعام',
        category: 'زيوت',
        type: 'نباتي',
        unit: 'كرتون',
        unitsPerPack: 12,
        buy: 24000,
        unitCost: 2000,
        sell: 2400,
        wholesale: 2250,
      ),
    );
    expect((await session1.repo.getAll()).length, 1);

    // 2. تعديل المنتج وحفظ التعديل
    final added = (await session1.repo.getById('p1'))!;
    await session1.repo.updateProduct(added.copyWith(name: 'زيت ذرة'));
    expect((await session1.repo.getById('p1'))!.name, 'زيت ذرة');

    // 3. تحديث السعر بالشراء بالعبوة (24000 / 12 = 2000)
    final packChange = await session1.repo.updateProductPricing(
      id: 'p1',
      purchaseMethod: PurchaseMethod.pack,
      quantity: 12,
      totalPurchaseAmount: 24000,
      profitMethod: ProfitMethod.costPercent,
      profitValue: 25,
      sell: 2500,
    );
    expect(packChange.after.unitCost, 2000);
    expect(packChange.purchaseMethod, PurchaseMethod.pack);

    // 4. تحديث السعر بالشراء بالعدد (2000 / 4 = 500) دون تغيير الوحدة الأساسية
    final pieceChange = await session1.repo.updateProductPricing(
      id: 'p1',
      purchaseMethod: PurchaseMethod.piece,
      quantity: 4,
      totalPurchaseAmount: 2000,
      profitMethod: ProfitMethod.costPercent,
      profitValue: 20,
      sell: 600,
    );
    final updated = (await session1.repo.getById('p1'))!;
    expect(updated.unit, 'كرتون');
    expect(updated.unitsPerPack, 12);
    expect(updated.unitCost, 500);
    expect(updated.sell, 600);
    expect(pieceChange.currency, 'ر.ي');

    // 5. إغلاق القاعدة وإعادة فتحها للتحقق من بقاء البيانات والسجل
    await session1.db.close();
    final session2 = await openShop('shop-a');
    final reloaded = await session2.repo.getById('p1');
    expect(reloaded, isNotNull);
    expect(reloaded!.name, 'زيت ذرة');
    expect(reloaded.unitCost, 500);
    expect((await session2.repo.getHistory()).length, 2);

    // 6. حذف المنتج مع بقاء السجل محفوظاً
    await session2.repo.delete('p1');
    expect(await session2.repo.getById('p1'), isNull);
    expect((await session2.repo.getHistory()).length, 2);

    await session2.db.close();
  });

  test('rolls back atomically on invalid pricing update without partial history', () async {
    final session = await openShop('shop-a');
    await session.repo.add(
      const Product(
        id: 'p2',
        shopId: 'shop-a',
        name: 'سكر',
        unit: 'كيس',
        buy: 9500,
        unitCost: 9500,
        sell: 11000,
      ),
    );

    await expectLater(
      session.repo.updateProductPricing(
        id: 'p2',
        purchaseMethod: PurchaseMethod.piece,
        quantity: 0,
        totalPurchaseAmount: 2000,
        profitMethod: ProfitMethod.costPercent,
        profitValue: 10,
        sell: 500,
      ),
      throwsArgumentError,
    );

    await expectLater(
      session.repo.updateProductPricing(
        id: 'p2',
        purchaseMethod: PurchaseMethod.pack,
        quantity: 12,
        totalPurchaseAmount: 12000,
        profitMethod: ProfitMethod.salePercent,
        profitValue: 100,
        sell: 1500,
      ),
      throwsArgumentError,
    );

    expect((await session.repo.getById('p2'))!.buy, 9500);
    expect(await session.repo.getHistory(), isEmpty);
    await session.db.close();
  });

  test('enforces shop isolation and read-only employee role', () async {
    final shopA = await openShop('shop-a');
    final shopB = await openShop('shop-b');
    final employeeA = await openShop('shop-a', canManage: false);

    await shopA.repo.add(
      const Product(
        id: 'pa',
        shopId: 'shop-a',
        name: 'أرز',
        unit: 'كيس',
        buy: 12000,
        unitCost: 12000,
        sell: 13500,
      ),
    );

    expect(await shopB.repo.getAll(), isEmpty);
    expect(await shopB.repo.getById('pa'), isNull);
    await expectLater(
      employeeA.repo.delete('pa'),
      throwsStateError,
    );

    await shopA.db.close();
    await shopB.db.close();
    await employeeA.db.close();
  });
}
