import 'dart:async';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../core/utils/formatters.dart';
import '../models/product.dart';
import '../models/session_models.dart';
import '../repositories/product_repository.dart';
import 'database/local_database_service.dart';
import 'pricing_calculator.dart';

/// المستودع المحلي للتطبيق. يعمل داخل الذاكرة افتراضياً (للاختبارات)،
/// وعند ربطه بـ [LocalDatabaseService] يحفظ جميع البيانات دائماً في SQLite دون إنترنت.
class ProductService extends ChangeNotifier implements ProductRepository {
  LocalDatabaseService? _dbService;
  Future<void> _writeChain = Future<void>.value();

  /// ربط قاعدة البيانات المحلية SQLite لحفظ التغييرات تلقائياً دون إنترنت.
  void attachDatabase(LocalDatabaseService databaseService) {
    _dbService = databaseService;
  }

  /// انتظار اكتمال جميع عمليات الكتابة المعلّقة في SQLite (مفيد للاختبارات).
  Future<void> flushPersistence() => _writeChain;

  void _persist(Future<void> Function(Database db) action) {
    final dbService = _dbService;
    if (dbService == null) return;
    _writeChain = _writeChain.then((_) async {
      try {
        final db = await dbService.database;
        await action(db);
      } catch (e) {
        debugPrint('SQLite persistence error: $e');
      }
    });
  }

  /// تحميل البيانات المحفوظة من SQLite عند تشغيل التطبيق.
  /// إذا كانت القاعدة فارغة عند أول تشغيل، تُضاف المنتجات التجريبية الافتراضية مرة واحدة فقط.
  Future<void> hydrateFromSqlite() async {
    final dbService = _dbService;
    if (dbService == null) return;
    await dbService.ensureDefaultShop(
      shopId: settings.shopId,
      storeName: settings.storeName,
    );
    final db = await dbService.database;
    final now = DateTime.now().toIso8601String();

    // تحميل إعدادات المتجر المحفوظة
    final shopRows = await db.query(
      'shops',
      where: 'id = ?',
      whereArgs: [settings.shopId],
      limit: 1,
    );
    if (shopRows.isNotEmpty) {
      final row = shopRows.first;
      _settings = AppSettings(
        shopId: row['id'] as String,
        storeName: row['name'] as String,
        currency: yemeniRial,
        wholesaleEnabled: (row['wholesale_enabled'] as int) == 1,
        confirmExit: (row['confirm_exit'] as int) == 1,
        profitMethod: _profitMethodFromDb(row['profit_method'] as String?),
        profitValue: (row['profit_value'] as num?)?.toDouble() ?? 15,
      );
    }

    // بذر المنتجات الافتراضية مرة واحدة فقط عند أول تشغيل
    final existingProducts = await db.query(
      'products',
      where: 'shop_id = ?',
      whereArgs: [settings.shopId],
      orderBy: 'created_at ASC',
    );
    final existingHistoryCount = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM price_history WHERE shop_id = ?',
        [settings.shopId],
      ),
    ) ?? 0;

    if (existingProducts.isEmpty && existingHistoryCount == 0) {
      final batch = db.batch();
      for (final p in _products) {
        batch.insert(
          'products',
          {
            'id': p.id,
            'shop_id': settings.shopId,
            'name': p.name,
            'category': p.category,
            'product_type': p.type,
            'unit': p.unit,
            'units_per_pack': p.unitsPerPack,
            'buy': p.buy,
            'unit_cost': p.unitCost,
            'sell': p.sell,
            'wholesale': p.wholesale,
            'profit_percent': p.profitPercent,
            'icon_code_point': p.icon.codePoint,
            'updated_at': p.updatedAt?.toIso8601String(),
            'created_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    } else {
      _products
        ..clear()
        ..addAll(existingProducts.map(_productFromDbRow));
    }

    // تحميل سجل تغييرات الأسعار المحفوظ
    final historyRows = await db.query(
      'price_history',
      where: 'shop_id = ?',
      whereArgs: [settings.shopId],
      orderBy: 'at ASC',
    );
    _history
      ..clear()
      ..addAll(historyRows.map(_historyFromDbRow));
    _seenChangeIds
      ..clear()
      ..addAll(_history.map((h) => h.id));

    notifyListeners();
  }

  ProfitMethod _profitMethodFromDb(String? v) => switch (v) {
    'fixed' => ProfitMethod.fixed,
    'sale_percent' => ProfitMethod.salePercent,
    _ => ProfitMethod.costPercent,
  };

  String _profitMethodToDb(ProfitMethod m) => switch (m) {
    ProfitMethod.fixed => 'fixed',
    ProfitMethod.costPercent => 'cost_percent',
    ProfitMethod.salePercent => 'sale_percent',
  };

  Product _productFromDbRow(Map<String, Object?> row) => Product(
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

  PriceChange _historyFromDbRow(Map<String, Object?> row) {
    final pid = (row['product_id'] as String?) ?? '';
    final sid = row['shop_id'] as String;
    return PriceChange(
      id: row['id'] as String,
      shopId: sid,
      userId: (row['user_id'] as String?) ?? '',
      userName: row['user_name'] as String,
      currency: row['currency'] as String,
      before: Product(
        id: pid,
        shopId: sid,
        name: row['product_name_before'] as String,
        unit: row['old_unit'] as String,
        buy: (row['old_buy'] as num).toDouble(),
        unitCost: (row['old_unit_cost'] as num).toDouble(),
        sell: (row['old_sell'] as num).toDouble(),
        wholesale: (row['old_wholesale'] as num).toDouble(),
      ),
      after: Product(
        id: pid,
        shopId: sid,
        name: row['product_name_after'] as String,
        unit: row['new_unit'] as String,
        buy: (row['new_buy'] as num).toDouble(),
        unitCost: (row['new_unit_cost'] as num).toDouble(),
        sell: (row['new_sell'] as num).toDouble(),
        wholesale: (row['new_wholesale'] as num).toDouble(),
        unitsPerPack: (row['units_per_pack'] as num?)?.toDouble() ?? 1,
        profitPercent: (row['profit_percent'] as num?)?.toDouble(),
      ),
      at: DateTime.parse(row['at'] as String),
      purchaseMethod: switch (row['purchase_method']) {
        'pack' => PurchaseMethod.pack,
        'piece' => PurchaseMethod.piece,
        _ => null,
      },
      purchasedQty: (row['purchased_qty'] as num?)?.toDouble(),
      unitsPerPack: (row['units_per_pack'] as num?)?.toDouble(),
      totalPurchaseAmount: (row['total_purchase_amount'] as num?)?.toDouble(),
      profitMethod: switch (row['profit_method']) {
        'fixed' => ProfitMethod.fixed,
        'cost_percent' => ProfitMethod.costPercent,
        'sale_percent' => ProfitMethod.salePercent,
        _ => null,
      },
      profitPercent: (row['profit_percent'] as num?)?.toDouble(),
    );
  }
  final List<Product> _products = [
    const Product(
      id: 'p1',
      name: 'أرز',
      unit: 'الكيس',
      buy: 12000,
      sell: 13500,
      icon: Icons.grain,
    ),
    const Product(
      id: 'p2',
      name: 'سكر',
      unit: 'الكيس',
      buy: 9500,
      sell: 11000,
      icon: Icons.inventory_2,
    ),
    const Product(
      id: 'p3',
      name: 'زيت طعام',
      unit: 'الجالون',
      buy: 6500,
      sell: 7500,
      icon: Icons.water_drop,
    ),
    const Product(
      id: 'p4',
      name: 'دقيق',
      unit: 'الكيس',
      buy: 8000,
      sell: 9000,
      icon: Icons.bakery_dining,
    ),
    const Product(
      id: 'p5',
      name: 'حليب',
      unit: 'العلبة',
      buy: 1800,
      sell: 2200,
      icon: Icons.local_drink,
    ),
    const Product(
      id: 'p6',
      name: 'مكرونة',
      unit: 'الكرتون',
      buy: 7000,
      sell: 8200,
      icon: Icons.ramen_dining,
    ),
  ];
  final List<AppUser> _users = [
    const AppUser(id: 'u1', name: 'أحمد — مدير تجريبي', role: UserRole.manager),
    const AppUser(
      id: 'u2',
      name: 'سارة — مشاهدة تجريبية',
      role: UserRole.viewer,
    ),
  ];
  final List<MeasurementUnit> _units = [
    const MeasurementUnit('حبة', 'عبوات', 1),
    const MeasurementUnit('درزن', 'عبوات', 12),
    const MeasurementUnit('كرتون', 'عبوات', 12),
    const MeasurementUnit('شدة', 'عبوات', 6),
    const MeasurementUnit('الكيس', 'عبوات', 1),
    const MeasurementUnit('الجالون', 'حجم', 3.785),
    const MeasurementUnit('جالون', 'حجم', 3.785),
    const MeasurementUnit('العلبة', 'عبوات', 1),
    const MeasurementUnit('الكرتون', 'عبوات', 12),
    const MeasurementUnit('كجم', 'وزن', 1000),
    const MeasurementUnit('جرام', 'وزن', 1),
    const MeasurementUnit('لتر', 'حجم', 1),
    const MeasurementUnit('ملليلتر', 'حجم', 0.001),
    const MeasurementUnit('متر', 'طول', 1),
  ];
  final List<PriceChange> _history = [];
  final Set<String> _seenChangeIds = {};
  final List<UserActivity> _activities = [];
  String _currentUserId = 'u1';
  AppSettings _settings = const AppSettings();
  int _counter = 0;
  List<Product> get products => List.unmodifiable(_products);
  List<AppUser> get users => List.unmodifiable(_users);
  List<MeasurementUnit> get units => List.unmodifiable(_units);
  List<PriceChange> get history => List.unmodifiable(_history.reversed);
  List<UserActivity> get activities => List.unmodifiable(_activities.reversed);
  AppSettings get settings => _settings;
  AppUser get currentUser => _users.firstWhere((u) => u.id == _currentUserId);
  bool get canManage => currentUser.role == UserRole.manager;
  String newId() => '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
  void requireManager() {
    if (!canManage) throw StateError('هذه العملية متاحة للمدير فقط');
  }

  void selectUser(String id) {
    if (!_users.any((u) => u.id == id)) {
      throw ArgumentError('المستخدم غير موجود');
    }
    _currentUserId = id;
    notifyListeners();
  }

  /// مزامنة المستخدم المسجّل دخوله (مثلاً من شاشة الدخول المحلية) مع الجلسة النشطة.
  void syncAuthenticatedUser(AppUser user, {String? storeName}) {
    final index = _users.indexWhere((u) => u.id == user.id);
    if (index < 0) {
      _users.add(
        AppUser(
          id: user.id,
          name: user.name,
          role: user.role,
          shopId: user.shopId,
        ),
      );
    }
    _currentUserId = user.id;
    final cleanStore = storeName?.trim();
    if (cleanStore != null &&
        cleanStore.isNotEmpty &&
        cleanStore != _settings.storeName) {
      _settings = AppSettings(
        shopId: _settings.shopId,
        storeName: cleanStore,
        currency: _settings.currency,
        wholesaleEnabled: _settings.wholesaleEnabled,
        confirmExit: _settings.confirmExit,
        profitMethod: _settings.profitMethod,
        profitValue: _settings.profitValue,
      );
    }
    notifyListeners();
  }

  Product? product(String id) {
    for (final p in _products) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<Product> findProducts(String query) {
    final q = normalizeSearch(query);
    return products.where((p) => normalizeSearch(p.name).contains(q)).toList();
  }

  @override
  Future<List<Product>> getAll() async => products;
  @override
  Future<Product?> getById(String id) async => product(id);
  @override
  Future<List<Product>> search(String query) async => findProducts(query);
  void _price(double n) {
    if (!n.isFinite ||
        n < 0 ||
        n > 999999999 ||
        (n - roundPrice(n)).abs() > 0.0000001) {
      throw ArgumentError('أدخل سعراً غير سالب بثلاث منازل عشرية كحد أقصى');
    }
  }

  void _validate(Product p) {
    if (p.name.trim().isEmpty ||
        p.id.isEmpty ||
        !_units.any((u) => u.name == p.unit)) {
      throw ArgumentError('اسم المنتج والوحدة مطلوبان');
    }
    if (_products.any(
      (other) =>
          other.id != p.id &&
          normalizeSearch(other.name) == normalizeSearch(p.name),
    )) {
      throw ArgumentError('يوجد منتج بهذا الاسم');
    }
    _price(p.buy);
    _price(p.sell);
    _price(p.wholesale);
  }

  void _record(String description) => _activities.add(
    UserActivity(currentUser.id, currentUser.name, description, DateTime.now()),
  );
  void saveProduct(Product p, {bool isNew = false}) {
    requireManager();
    _validate(p);
    final old = product(p.id);
    final cleanName = p.name.trim();
    if (isNew) {
      if (old != null) throw ArgumentError('معرّف مكرر');
      final saved = p.copyWith(name: cleanName, shopId: settings.shopId);
      _products.add(saved);
      _record('إضافة المنتج $cleanName');
      _persist((db) async {
        await db.insert('products', {
          'id': saved.id,
          'shop_id': saved.shopId,
          'name': saved.name,
          'category': saved.category,
          'product_type': saved.type,
          'unit': saved.unit,
          'units_per_pack': saved.unitsPerPack,
          'buy': saved.buy,
          'unit_cost': saved.unitCost,
          'sell': saved.sell,
          'wholesale': saved.wholesale,
          'profit_percent': saved.profitPercent,
          'icon_code_point': saved.icon.codePoint,
          'updated_at': saved.updatedAt?.toIso8601String(),
          'created_at': DateTime.now().toIso8601String(),
        });
      });
    } else {
      if (old == null) throw ArgumentError('المنتج غير موجود');
      final changed =
          old.buy != p.buy ||
          old.unitCost != p.unitCost ||
          old.sell != p.sell ||
          old.wholesale != p.wholesale;
      final next = p.copyWith(
        name: cleanName,
        shopId: settings.shopId,
        updatedAt: changed ? DateTime.now() : old.updatedAt,
      );
      _products[_products.indexWhere((x) => x.id == p.id)] = next;
      PriceChange? recordedChange;
      if (changed) {
        final changeId = newId();
        _seenChangeIds.add(changeId);
        recordedChange = PriceChange(
          id: changeId,
          shopId: settings.shopId,
          userId: currentUser.id,
          userName: currentUser.name,
          currency: settings.currency,
          before: old,
          after: next,
          at: next.updatedAt!,
        );
        _history.add(recordedChange);
      }
      _record('${changed ? 'تحديث أسعار' : 'تعديل بيانات'} $cleanName');
      _persist((db) async {
        await db.transaction((txn) async {
          await txn.update(
            'products',
            {
              'name': next.name,
              'category': next.category,
              'product_type': next.type,
              'unit': next.unit,
              'units_per_pack': next.unitsPerPack,
              'buy': next.buy,
              'unit_cost': next.unitCost,
              'sell': next.sell,
              'wholesale': next.wholesale,
              'profit_percent': next.profitPercent,
              'updated_at': next.updatedAt?.toIso8601String(),
            },
            where: 'shop_id = ? AND id = ?',
            whereArgs: [settings.shopId, next.id],
          );
          if (recordedChange != null) {
            await txn.insert('price_history', {
              'id': recordedChange.id,
              'shop_id': recordedChange.shopId,
              'product_id': next.id,
              'product_name_before': recordedChange.before.name,
              'product_name_after': recordedChange.after.name,
              'currency': yemeniRial,
              'user_id': null,
              'user_name': recordedChange.userName,
              'old_buy': recordedChange.before.buy,
              'new_buy': recordedChange.after.buy,
              'old_unit_cost': recordedChange.before.unitCost,
              'new_unit_cost': recordedChange.after.unitCost,
              'old_sell': recordedChange.before.sell,
              'new_sell': recordedChange.after.sell,
              'old_wholesale': recordedChange.before.wholesale,
              'new_wholesale': recordedChange.after.wholesale,
              'old_unit': recordedChange.before.unit,
              'new_unit': recordedChange.after.unit,
              'at': recordedChange.at.toIso8601String(),
            });
          }
        });
      });
    }
    notifyListeners();
  }

  /// تحديث سعر منتج وفق طريقة الشراء (وحدة التعبئة أو بالعدد) مع حفظ سجل كامل
  /// دون تغيير وحدة القياس الأساسية للمنتج.
  PriceChange updateProductPricing({
    required String id,
    required PurchaseMethod purchaseMethod,
    required double quantity,
    required double totalPurchaseAmount,
    required ProfitMethod profitMethod,
    required double profitValue,
    required double sell,
    double? wholesale,
  }) {
    requireManager();
    final old = product(id);
    if (old == null) throw ArgumentError('المنتج غير موجود');
    if (old.shopId != settings.shopId) {
      throw StateError('لا يمكن تعديل منتج يخص محلاً آخر');
    }
    if (!quantity.isFinite || quantity <= 0) {
      throw ArgumentError(
        purchaseMethod == PurchaseMethod.pack
            ? 'عدد الوحدات داخل العبوة يجب أن يكون أكبر من صفر'
            : 'عدد الحبات المشتراة يجب أن يكون أكبر من صفر',
      );
    }
    _price(totalPurchaseAmount);
    _price(sell);
    final nextWholesale = wholesale ?? old.wholesale;
    _price(nextWholesale);

    final calc = PricingCalculator.calculateUpdate(
      purchaseMethod: purchaseMethod,
      totalPurchaseAmount: totalPurchaseAmount,
      quantity: quantity,
      profitMethod: profitMethod,
      profitValue: profitValue,
    );
    _price(calc.unitCost);

    final now = DateTime.now();
    final next = old.copyWith(
      buy: totalPurchaseAmount,
      unitCost: calc.unitCost,
      sell: sell,
      wholesale: nextWholesale,
      unitsPerPack: purchaseMethod == PurchaseMethod.pack
          ? quantity
          : old.unitsPerPack,
      profitPercent: profitValue,
      updatedAt: now,
    );
    final idx = _products.indexWhere((x) => x.id == id);
    _products[idx] = next;

    final changeId = newId();
    _seenChangeIds.add(changeId);
    final change = PriceChange(
      id: changeId,
      shopId: settings.shopId,
      userId: currentUser.id,
      userName: currentUser.name,
      currency: settings.currency,
      before: old,
      after: next,
      at: now,
      purchaseMethod: purchaseMethod,
      purchasedQty: quantity,
      unitsPerPack: purchaseMethod == PurchaseMethod.pack ? quantity : null,
      totalPurchaseAmount: totalPurchaseAmount,
      profitMethod: profitMethod,
      profitPercent: profitValue,
    );
    _history.add(change);
    _record('تحديث أسعار ${old.name} (${purchaseMethod.label})');
    _persist((db) async {
      await db.transaction((txn) async {
        await txn.update(
          'products',
          {
            'buy': next.buy,
            'unit_cost': next.unitCost,
            'sell': next.sell,
            'wholesale': next.wholesale,
            'units_per_pack': next.unitsPerPack,
            'profit_percent': next.profitPercent,
            'updated_at': now.toIso8601String(),
          },
          where: 'shop_id = ? AND id = ?',
          whereArgs: [settings.shopId, id],
        );
        await txn.insert('price_history', {
          'id': change.id,
          'shop_id': change.shopId,
          'product_id': id,
          'product_name_before': old.name,
          'product_name_after': next.name,
          'currency': yemeniRial,
          'user_id': null,
          'user_name': change.userName,
          'purchase_method': purchaseMethod == PurchaseMethod.pack
              ? 'pack'
              : 'piece',
          'purchased_qty': quantity,
          'units_per_pack': purchaseMethod == PurchaseMethod.pack
              ? quantity
              : null,
          'total_purchase_amount': totalPurchaseAmount,
          'old_buy': old.buy,
          'new_buy': next.buy,
          'old_unit_cost': old.unitCost,
          'new_unit_cost': next.unitCost,
          'old_sell': old.sell,
          'new_sell': next.sell,
          'old_wholesale': old.wholesale,
          'new_wholesale': next.wholesale,
          'profit_method': _profitMethodToDb(profitMethod),
          'profit_percent': profitValue,
          'old_unit': old.unit,
          'new_unit': next.unit,
          'at': now.toIso8601String(),
        });
      });
    });
    notifyListeners();
    return change;
  }

  /// استقبال تحديث سجل أسعار وارد عبر Realtime مع منع التكرار وعزل shop_id.
  /// يُرجع true إذا كان التحديث جديداً وطُبّق، وfalse إذا كان مكرراً أو لمحل آخر.
  bool applyRemotePriceChange(PriceChange change) {
    if (change.shopId != settings.shopId) return false;
    if (!_seenChangeIds.add(change.id)) return false;
    _history.add(change);
    final idx = _products.indexWhere((p) => p.id == change.after.id);
    if (idx >= 0) {
      _products[idx] = change.after;
    }
    notifyListeners();
    return true;
  }

  /// إضافة أو تحديث منتج وارد عبر WebSocket ضمن نفس `shop_id`.
  bool applyRemoteProductUpsert(Product product) {
    if (product.shopId != settings.shopId) return false;
    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx >= 0) {
      _products[idx] = product;
    } else {
      _products.add(product);
    }
    notifyListeners();
    return true;
  }

  /// حذف منتج وارد عبر WebSocket مع بقاء سجل أسعاره محفوظاً.
  bool applyRemoteProductDelete(String productId, {required String shopId}) {
    if (shopId != settings.shopId) return false;
    final before = _products.length;
    _products.removeWhere((p) => p.id == productId);
    if (_products.length != before) {
      notifyListeners();
      return true;
    }
    return false;
  }

  /// استبدال حالة المنتجات والسجل من مصدر البيانات الفعلي (SQLite أو REST LAN).
  void replaceSessionSnapshot({
    required String shopId,
    required List<Product> products,
    required List<PriceChange> history,
    AppUser? activeUser,
    String? storeName,
  }) {
    _settings = AppSettings(
      shopId: shopId,
      storeName: storeName ?? _settings.storeName,
      currency: yemeniRial,
      wholesaleEnabled: _settings.wholesaleEnabled,
      confirmExit: _settings.confirmExit,
      profitMethod: _settings.profitMethod,
      profitValue: _settings.profitValue,
    );
    _products
      ..clear()
      ..addAll(products.where((p) => p.shopId == shopId));
    _history
      ..clear()
      ..addAll(history.reversed.where((h) => h.shopId == shopId));
    _seenChangeIds
      ..clear()
      ..addAll(_history.map((h) => h.id));
    if (activeUser != null) {
      final idx = _users.indexWhere((u) => u.id == activeUser.id);
      if (idx >= 0) {
        _users[idx] = activeUser;
      } else {
        _users.add(activeUser);
      }
      _currentUserId = activeUser.id;
    }
    notifyListeners();
  }

  @override
  Future<void> updatePrice({
    required String id,
    required double buy,
    required double sell,
    double? wholesale,
  }) async {
    requireManager();
    _price(buy);
    _price(sell);
    if (wholesale != null) _price(wholesale);
    final old = product(id);
    if (old == null) throw ArgumentError('المنتج غير موجود');
    saveProduct(old.copyWith(buy: buy, sell: sell, wholesale: wholesale));
  }

  @override
  Future<void> add(Product product) async => saveProduct(product, isNew: true);
  @override
  Future<void> delete(String id) async {
    requireManager();
    final old = product(id);
    if (old == null) throw ArgumentError('المنتج غير موجود');
    _products.removeWhere((p) => p.id == id);
    _record('حذف المنتج ${old.name}');
    _persist((db) async {
      await db.delete(
        'products',
        where: 'shop_id = ? AND id = ?',
        whereArgs: [settings.shopId, id],
      );
    });
    notifyListeners();
  }

  List<PriceChange> filterHistory({
    String query = '',
    String? productId,
    DateTime? from,
    DateTime? to,
  }) => history
      .where(
        (h) =>
            (productId == null || h.after.id == productId) &&
            normalizeSearch(
              '${h.before.name} ${h.after.name}',
            ).contains(normalizeSearch(query)) &&
            inDateRange(h.at, from, to),
      )
      .toList();
  void saveUser(AppUser user, {bool isNew = false}) {
    requireManager();
    if (user.name.trim().isEmpty) throw ArgumentError('اسم المستخدم مطلوب');
    final index = _users.indexWhere((u) => u.id == user.id);
    if ((!isNew && index < 0) || (isNew && index >= 0)) {
      throw ArgumentError('معرّف المستخدم غير صالح');
    }
    if (user.id == currentUser.id && user.role != UserRole.manager) {
      throw StateError('لا يمكنك تغيير دور حسابك الحالي');
    }
    final clean = AppUser(id: user.id, name: user.name.trim(), role: user.role);
    _record('${isNew ? 'إضافة' : 'تعديل'} المستخدم ${user.name}');
    if (isNew) {
      _users.add(clean);
    } else {
      _users[index] = clean;
    }
    notifyListeners();
  }

  void deleteUser(String id) {
    requireManager();
    if (id == currentUser.id) throw StateError('لا يمكنك حذف المستخدم الحالي');
    if (!_users.any((u) => u.id == id)) {
      throw ArgumentError('المستخدم غير موجود');
    }
    _record('حذف المستخدم ${_users.firstWhere((u) => u.id == id).name}');
    _users.removeWhere((u) => u.id == id);
    notifyListeners();
  }

  /// العملة المعتمدة والوحيدة في التطبيق: الريال اليمني
  static const String yemeniRial = 'ر.ي';

  void saveSettings(AppSettings value) {
    requireManager();
    if (value.storeName.trim().isEmpty) {
      throw ArgumentError('اسم المتجر مطلوب');
    }
    if (value.currency.trim() != yemeniRial) {
      throw ArgumentError('العملة المعتمدة في التطبيق هي الريال اليمني (ر.ي) فقط');
    }
    PricingCalculator.sellingPrice(1, value.profitMethod, value.profitValue);
    _settings = AppSettings(
      shopId: value.shopId,
      storeName: value.storeName.trim(),
      currency: yemeniRial,
      wholesaleEnabled: value.wholesaleEnabled,
      confirmExit: value.confirmExit,
      profitMethod: value.profitMethod,
      profitValue: value.profitValue,
    );
    _record('تعديل الإعدادات');
    final savedSettings = _settings;
    _persist((db) async {
      await db.update(
        'shops',
        {
          'name': savedSettings.storeName,
          'currency': yemeniRial,
          'wholesale_enabled': savedSettings.wholesaleEnabled ? 1 : 0,
          'confirm_exit': savedSettings.confirmExit ? 1 : 0,
          'profit_method': _profitMethodToDb(savedSettings.profitMethod),
          'profit_value': savedSettings.profitValue,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [savedSettings.shopId],
      );
    });
    notifyListeners();
  }

  void addUnit(MeasurementUnit unit) {
    requireManager();
    if (unit.name.trim().isEmpty ||
        unit.dimension.trim().isEmpty ||
        !unit.factor.isFinite ||
        unit.factor <= 0 ||
        unit.factor > 999999999) {
      throw ArgumentError('الوحدة ومعامل تحويل موجب مطلوبان');
    }
    if (_units.any(
      (u) => normalizeSearch(u.name) == normalizeSearch(unit.name),
    )) {
      throw ArgumentError('الوحدة موجودة');
    }
    _units.add(MeasurementUnit(unit.name.trim(), unit.dimension, unit.factor));
    _record('إضافة وحدة ${unit.name}');
    notifyListeners();
  }

  double convertUnits(double amount, String from, String to) {
    final fromIdx = _units.indexWhere((u) => u.name == from);
    final toIdx = _units.indexWhere((u) => u.name == to);
    if (fromIdx < 0 || toIdx < 0) {
      throw ArgumentError('إحدى وحدات القياس غير موجودة');
    }
    final a = _units[fromIdx], b = _units[toIdx];
    if (a.dimension != b.dimension || !amount.isFinite || amount < 0) {
      throw ArgumentError('وحدات غير متوافقة');
    }
    return amount * a.factor / b.factor;
  }

  void updateUnit(MeasurementUnit unit) {
    requireManager();
    final index = _units.indexWhere((u) => u.name == unit.name);
    if (index < 0 ||
        _units[index].dimension != unit.dimension ||
        !unit.factor.isFinite ||
        unit.factor <= 0 ||
        unit.factor > 999999999) {
      throw ArgumentError('معامل التحويل غير صالح');
    }
    _units[index] = unit;
    _record('تعديل معامل ${unit.name}');
    notifyListeners();
  }
}
