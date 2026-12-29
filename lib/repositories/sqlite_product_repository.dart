import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/utils/formatters.dart';
import '../models/product.dart';
import '../models/session_models.dart';
import '../services/database/local_database_service.dart';
import '../services/pricing_calculator.dart';
import 'product_repository.dart';

/// تنفيذ [ProductRepository] على قاعدة بيانات SQLite محلية.
/// يضمن عزل `shop_id` وذرية تحديث السعر وتسجيل التاريخ داخل Transaction واحدة.
class SqliteProductRepository implements ProductRepository {
  final LocalDatabaseService databaseService;
  final String shopId;
  final String actorUserId;
  final String actorUserName;
  final bool actorCanManage;

  int _seq = 0;

  SqliteProductRepository({
    required this.databaseService,
    required this.shopId,
    this.actorUserId = 'u1',
    this.actorUserName = 'أحمد — مدير محلي',
    this.actorCanManage = true,
  });

  String _nextId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_seq++}';

  void _requireManager() {
    if (!actorCanManage) {
      throw StateError('هذه العملية متاحة لصاحب المحل (Admin) فقط');
    }
  }

  void _validatePrice(double value) {
    if (!value.isFinite ||
        value < 0 ||
        value > 999999999 ||
        (value - roundPrice(value)).abs() > 0.0000001) {
      throw ArgumentError('أدخل سعراً غير سالب بثلاث منازل عشرية كحد أقصى');
    }
  }

  String _profitMethodToDb(ProfitMethod m) => switch (m) {
    ProfitMethod.fixed => 'fixed',
    ProfitMethod.costPercent => 'cost_percent',
    ProfitMethod.salePercent => 'sale_percent',
  };

  ProfitMethod? _profitMethodFromDb(String? v) => switch (v) {
    'fixed' => ProfitMethod.fixed,
    'cost_percent' => ProfitMethod.costPercent,
    'sale_percent' => ProfitMethod.salePercent,
    _ => null,
  };

  String _purchaseMethodToDb(PurchaseMethod m) =>
      m == PurchaseMethod.pack ? 'pack' : 'piece';

  PurchaseMethod? _purchaseMethodFromDb(String? v) => switch (v) {
    'pack' => PurchaseMethod.pack,
    'piece' => PurchaseMethod.piece,
    _ => null,
  };

  Product _productFromRow(Map<String, Object?> row) => Product(
    id: row['id'] as String,
    shopId: row['shop_id'] as String,
    name: row['name'] as String,
    category: (row['category'] as String?) ?? '',
    type: (row['product_type'] as String?) ?? '',
    unit: row['unit'] as String,
    unitsPerPack: (row['units_per_pack'] as num?)?.toDouble() ?? 1,
    buy: (row['buy'] as num).toDouble(),
    unitCost: (row['unit_cost'] as num).toDouble(),
    sell: (row['sell'] as num).toDouble(),
    wholesale: (row['wholesale'] as num).toDouble(),
    profitPercent: (row['profit_percent'] as num?)?.toDouble(),
    icon: Icons.inventory_2_outlined,
    updatedAt: row['updated_at'] == null
        ? null
        : DateTime.tryParse(row['updated_at'] as String),
  );

  PriceChange _historyFromRow(Map<String, Object?> row) {
    final productId = (row['product_id'] as String?) ?? '';
    final before = Product(
      id: productId,
      shopId: row['shop_id'] as String,
      name: row['product_name_before'] as String,
      unit: row['old_unit'] as String,
      buy: (row['old_buy'] as num).toDouble(),
      unitCost: (row['old_unit_cost'] as num).toDouble(),
      sell: (row['old_sell'] as num).toDouble(),
      wholesale: (row['old_wholesale'] as num).toDouble(),
    );
    final after = Product(
      id: productId,
      shopId: row['shop_id'] as String,
      name: row['product_name_after'] as String,
      unit: row['new_unit'] as String,
      buy: (row['new_buy'] as num).toDouble(),
      unitCost: (row['new_unit_cost'] as num).toDouble(),
      sell: (row['new_sell'] as num).toDouble(),
      wholesale: (row['new_wholesale'] as num).toDouble(),
      unitsPerPack: (row['units_per_pack'] as num?)?.toDouble() ?? 1,
      profitPercent: (row['profit_percent'] as num?)?.toDouble(),
    );
    return PriceChange(
      id: row['id'] as String,
      shopId: row['shop_id'] as String,
      userId: (row['user_id'] as String?) ?? '',
      userName: row['user_name'] as String,
      currency: row['currency'] as String,
      before: before,
      after: after,
      at: DateTime.parse(row['at'] as String),
      purchaseMethod: _purchaseMethodFromDb(row['purchase_method'] as String?),
      purchasedQty: (row['purchased_qty'] as num?)?.toDouble(),
      unitsPerPack: (row['units_per_pack'] as num?)?.toDouble(),
      totalPurchaseAmount: (row['total_purchase_amount'] as num?)?.toDouble(),
      profitMethod: _profitMethodFromDb(row['profit_method'] as String?),
      profitPercent: (row['profit_percent'] as num?)?.toDouble(),
    );
  }

  Future<Database> _db() => databaseService.database;

  @override
  Future<List<Product>> getAll() async {
    final db = await _db();
    final rows = await db.query(
      'products',
      where: 'shop_id = ?',
      whereArgs: [shopId],
      orderBy: 'name ASC',
    );
    return rows.map(_productFromRow).toList();
  }

  @override
  Future<Product?> getById(String id) async {
    final db = await _db();
    final rows = await db.query(
      'products',
      where: 'shop_id = ? AND id = ?',
      whereArgs: [shopId, id],
      limit: 1,
    );
    return rows.isEmpty ? null : _productFromRow(rows.first);
  }

  @override
  Future<List<Product>> search(String query) async {
    final all = await getAll();
    final q = normalizeSearch(query);
    if (q.isEmpty) return all;
    return all.where((p) => normalizeSearch(p.name).contains(q)).toList();
  }

  @override
  Future<void> add(Product product) async {
    _requireManager();
    final cleanName = product.name.trim();
    if (cleanName.isEmpty || product.unit.trim().isEmpty) {
      throw ArgumentError('اسم المنتج والوحدة مطلوبان');
    }
    if (!product.unitsPerPack.isFinite || product.unitsPerPack <= 0) {
      throw ArgumentError('عدد الوحدات داخل العبوة يجب أن يكون أكبر من صفر');
    }
    _validatePrice(product.buy);
    _validatePrice(product.unitCost);
    _validatePrice(product.sell);
    _validatePrice(product.wholesale);

    final db = await _db();
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.insert('products', {
        'id': product.id,
        'shop_id': shopId,
        'name': cleanName,
        'category': product.category.trim(),
        'product_type': product.type.trim(),
        'unit': product.unit,
        'units_per_pack': product.unitsPerPack,
        'buy': roundPrice(product.buy),
        'unit_cost': roundPrice(product.unitCost),
        'sell': roundPrice(product.sell),
        'wholesale': roundPrice(product.wholesale),
        'profit_percent': product.profitPercent,
        'icon_code_point': product.icon.codePoint,
        'updated_at': product.updatedAt?.toIso8601String(),
        'created_at': now,
      });
      await txn.insert('user_activities', {
        'id': _nextId('act'),
        'shop_id': shopId,
        'user_id': null,
        'user_name': actorUserName,
        'description': 'إضافة المنتج $cleanName',
        'at': now,
      });
    });
  }

  /// تعديل بيانات المنتج داخل معاملة ذرية (مع تسجيل السجل إذا تغيرت الأسعار).
  Future<void> updateProduct(Product product) async {
    _requireManager();
    final cleanName = product.name.trim();
    if (cleanName.isEmpty || product.unit.trim().isEmpty) {
      throw ArgumentError('اسم المنتج والوحدة مطلوبان');
    }
    if (!product.unitsPerPack.isFinite || product.unitsPerPack <= 0) {
      throw ArgumentError('عدد الوحدات داخل العبوة يجب أن يكون أكبر من صفر');
    }
    _validatePrice(product.buy);
    _validatePrice(product.unitCost);
    _validatePrice(product.sell);
    _validatePrice(product.wholesale);

    final db = await _db();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'products',
        where: 'shop_id = ? AND id = ?',
        whereArgs: [shopId, product.id],
        limit: 1,
      );
      if (existing.isEmpty) {
        throw ArgumentError('المنتج غير موجود في هذا المحل');
      }
      final old = _productFromRow(existing.first);
      final priceChanged =
          old.buy != roundPrice(product.buy) ||
          old.unitCost != roundPrice(product.unitCost) ||
          old.sell != roundPrice(product.sell) ||
          old.wholesale != roundPrice(product.wholesale);
      final now = DateTime.now().toIso8601String();

      await txn.update(
        'products',
        {
          'name': cleanName,
          'category': product.category.trim(),
          'product_type': product.type.trim(),
          'unit': product.unit,
          'units_per_pack': product.unitsPerPack,
          'buy': roundPrice(product.buy),
          'unit_cost': roundPrice(product.unitCost),
          'sell': roundPrice(product.sell),
          'wholesale': roundPrice(product.wholesale),
          'profit_percent': product.profitPercent,
          'updated_at': priceChanged ? now : old.updatedAt?.toIso8601String(),
        },
        where: 'shop_id = ? AND id = ?',
        whereArgs: [shopId, product.id],
      );

      if (priceChanged) {
        await txn.insert('price_history', {
          'id': _nextId('hist'),
          'shop_id': shopId,
          'product_id': product.id,
          'product_name_before': old.name,
          'product_name_after': cleanName,
          'currency': 'ر.ي',
          'user_id': null,
          'user_name': actorUserName,
          'old_buy': old.buy,
          'new_buy': roundPrice(product.buy),
          'old_unit_cost': old.unitCost,
          'new_unit_cost': roundPrice(product.unitCost),
          'old_sell': old.sell,
          'new_sell': roundPrice(product.sell),
          'old_wholesale': old.wholesale,
          'new_wholesale': roundPrice(product.wholesale),
          'old_unit': old.unit,
          'new_unit': product.unit,
          'at': now,
        });
      }

      await txn.insert('user_activities', {
        'id': _nextId('act'),
        'shop_id': shopId,
        'user_id': null,
        'user_name': actorUserName,
        'description': '${priceChanged ? 'تحديث أسعار' : 'تعديل بيانات'} $cleanName',
        'at': now,
      });
    });
  }

  @override
  Future<void> updatePrice({
    required String id,
    required double buy,
    required double sell,
    double? wholesale,
  }) async {
    final old = await getById(id);
    if (old == null) throw ArgumentError('المنتج غير موجود في هذا المحل');
    await updateProductPricing(
      id: id,
      purchaseMethod: PurchaseMethod.pack,
      quantity: 1,
      totalPurchaseAmount: buy,
      profitMethod: ProfitMethod.costPercent,
      profitValue: buy > 0 ? roundPrice(((sell - buy) / buy * 100).clamp(0, 999999)) : 0,
      sell: sell,
      wholesale: wholesale ?? old.wholesale,
    );
  }

  /// تحديث سعر منتج وفق طريقة الشراء (وحدة التعبئة أو بالعدد) وحفظ سجل التغيير
  /// في معاملة SQLite ذرية واحدة (Transaction).
  Future<PriceChange> updateProductPricing({
    required String id,
    required PurchaseMethod purchaseMethod,
    required double quantity,
    required double totalPurchaseAmount,
    required ProfitMethod profitMethod,
    required double profitValue,
    required double sell,
    double? wholesale,
  }) async {
    _requireManager();
    _validatePrice(totalPurchaseAmount);
    _validatePrice(sell);
    if (wholesale != null) _validatePrice(wholesale);

    final calc = PricingCalculator.calculateUpdate(
      purchaseMethod: purchaseMethod,
      totalPurchaseAmount: totalPurchaseAmount,
      quantity: quantity,
      profitMethod: profitMethod,
      profitValue: profitValue,
    );
    _validatePrice(calc.unitCost);

    final db = await _db();
    return db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        where: 'shop_id = ? AND id = ?',
        whereArgs: [shopId, id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw ArgumentError('المنتج غير موجود في هذا المحل');
      }
      final old = _productFromRow(rows.first);
      final nextWholesale = roundPrice(wholesale ?? old.wholesale);
      final nextPack = purchaseMethod == PurchaseMethod.pack
          ? quantity
          : old.unitsPerPack;
      final nowDt = DateTime.now();
      final now = nowDt.toIso8601String();
      final nextTotal = roundPrice(totalPurchaseAmount);
      final nextSell = roundPrice(sell);
      final nextProfit = roundPrice(profitValue);

      await txn.update(
        'products',
        {
          'buy': nextTotal,
          'unit_cost': calc.unitCost,
          'sell': nextSell,
          'wholesale': nextWholesale,
          'units_per_pack': nextPack,
          'profit_percent': nextProfit,
          'updated_at': now,
        },
        where: 'shop_id = ? AND id = ?',
        whereArgs: [shopId, id],
      );

      final historyId = _nextId('hist');
      await txn.insert('price_history', {
        'id': historyId,
        'shop_id': shopId,
        'product_id': id,
        'product_name_before': old.name,
        'product_name_after': old.name,
        'currency': 'ر.ي',
        'user_id': null,
        'user_name': actorUserName,
        'purchase_method': _purchaseMethodToDb(purchaseMethod),
        'purchased_qty': quantity,
        'units_per_pack': purchaseMethod == PurchaseMethod.pack ? quantity : null,
        'total_purchase_amount': nextTotal,
        'old_buy': old.buy,
        'new_buy': nextTotal,
        'old_unit_cost': old.unitCost,
        'new_unit_cost': calc.unitCost,
        'old_sell': old.sell,
        'new_sell': nextSell,
        'old_wholesale': old.wholesale,
        'new_wholesale': nextWholesale,
        'profit_method': _profitMethodToDb(profitMethod),
        'profit_percent': nextProfit,
        'old_unit': old.unit,
        'new_unit': old.unit,
        'at': now,
      });

      await txn.insert('user_activities', {
        'id': _nextId('act'),
        'shop_id': shopId,
        'user_id': null,
        'user_name': actorUserName,
        'description': 'تحديث أسعار ${old.name} (${purchaseMethod.label})',
        'at': now,
      });

      return PriceChange(
        id: historyId,
        shopId: shopId,
        userId: actorUserId,
        userName: actorUserName,
        currency: 'ر.ي',
        before: old,
        after: old.copyWith(
          buy: nextTotal,
          unitCost: calc.unitCost,
          sell: nextSell,
          wholesale: nextWholesale,
          unitsPerPack: nextPack,
          profitPercent: nextProfit,
          updatedAt: nowDt,
        ),
        at: nowDt,
        purchaseMethod: purchaseMethod,
        purchasedQty: quantity,
        unitsPerPack: purchaseMethod == PurchaseMethod.pack ? quantity : null,
        totalPurchaseAmount: nextTotal,
        profitMethod: profitMethod,
        profitPercent: nextProfit,
      );
    });
  }

  @override
  Future<void> delete(String id) async {
    _requireManager();
    final db = await _db();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        where: 'shop_id = ? AND id = ?',
        whereArgs: [shopId, id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw ArgumentError('المنتج غير موجود في هذا المحل');
      }
      final oldName = rows.first['name'] as String;
      await txn.delete(
        'products',
        where: 'shop_id = ? AND id = ?',
        whereArgs: [shopId, id],
      );
      await txn.insert('user_activities', {
        'id': _nextId('act'),
        'shop_id': shopId,
        'user_id': null,
        'user_name': actorUserName,
        'description': 'حذف المنتج $oldName',
        'at': DateTime.now().toIso8601String(),
      });
    });
  }

  Future<List<PriceChange>> getHistory({
    String query = '',
    String? productId,
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await _db();
    final rows = await db.query(
      'price_history',
      where: 'shop_id = ?',
      whereArgs: [shopId],
      orderBy: 'at DESC',
    );
    final q = normalizeSearch(query);
    return rows.map(_historyFromRow).where((h) {
      final matchesProduct = productId == null || h.after.id == productId;
      final matchesQuery =
          q.isEmpty ||
          normalizeSearch('${h.before.name} ${h.after.name}').contains(q);
      return matchesProduct && matchesQuery && inDateRange(h.at, from, to);
    }).toList();
  }
}
