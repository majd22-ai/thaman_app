import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// خدمة إدارة قاعدة البيانات المحلية SQLite لتطبيق ثَمَن.
/// تدعم حقن [databaseFactory] و[dbPath] لتسهيل الاختبارات على ملف فعلي دون التأثير على بيانات الجهاز.
class LocalDatabaseService {
  static const String defaultDbFileName = 'thaman_local.db';
  static const int schemaVersion = 1;

  final DatabaseFactory _factory;
  final String? _customPath;
  Database? _db;

  LocalDatabaseService({
    DatabaseFactory? factory,
    String? dbPath,
  }) : _factory = factory ?? databaseFactory,
       _customPath = dbPath;

  bool get isOpen => _db != null && _db!.isOpen;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final path =
        _customPath ?? p.join(await _factory.getDatabasesPath(), defaultDbFileName);
    _db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
      ),
    );
    return _db!;
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON;');
    try {
      await db.execute('PRAGMA journal_mode = WAL;');
    } catch (_) {
      // بعض بيئات الاختبار المؤقتة قد لا تدعم WAL؛ تبقى القاعدة تعمل بشكل طبيعي.
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    // 1. المحلات (العملة مقفلة على الريال اليمني ر.ي فقط)
    batch.execute('''
      CREATE TABLE shops (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        currency TEXT NOT NULL DEFAULT 'ر.ي' CHECK (currency = 'ر.ي'),
        wholesale_enabled INTEGER NOT NULL DEFAULT 1,
        confirm_exit INTEGER NOT NULL DEFAULT 1,
        profit_method TEXT NOT NULL DEFAULT 'cost_percent',
        profit_value REAL NOT NULL DEFAULT 15 CHECK (profit_value >= 0),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');

    // 2. المستخدمون (المدير admin / الموظف employee)
    batch.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        username TEXT,
        password_hash TEXT,
        password_salt TEXT,
        role TEXT NOT NULL CHECK (role IN ('admin', 'employee')),
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      );
    ''');
    batch.execute(
      'CREATE UNIQUE INDEX idx_users_shop_username ON users (shop_id, username) WHERE username IS NOT NULL;',
    );

    // 3. الأصناف
    batch.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE (shop_id, name),
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      );
    ''');

    // 4. وحدات القياس
    batch.execute('''
      CREATE TABLE units (
        id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        dimension TEXT NOT NULL,
        factor REAL NOT NULL CHECK (factor > 0),
        is_system INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        UNIQUE (shop_id, name),
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      );
    ''');

    // 5. المنتجات
    batch.execute('''
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        category_id TEXT,
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT '',
        product_type TEXT NOT NULL DEFAULT '',
        unit TEXT NOT NULL,
        units_per_pack REAL NOT NULL DEFAULT 1 CHECK (units_per_pack > 0),
        buy REAL NOT NULL CHECK (buy >= 0),
        unit_cost REAL NOT NULL CHECK (unit_cost >= 0),
        sell REAL NOT NULL CHECK (sell >= 0),
        wholesale REAL NOT NULL CHECK (wholesale >= 0),
        profit_percent REAL,
        icon_code_point INTEGER,
        updated_at TEXT,
        created_at TEXT NOT NULL,
        UNIQUE (shop_id, name),
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE,
        FOREIGN KEY (category_id) REFERENCES categories (id) ON DELETE SET NULL
      );
    ''');
    batch.execute(
      'CREATE INDEX idx_products_shop_name ON products (shop_id, name);',
    );
    batch.execute(
      'CREATE INDEX idx_products_shop_updated ON products (shop_id, updated_at DESC);',
    );

    // 6. سجل تغييرات الأسعار والمشتريات (يبقى حتى بعد حذف المنتج)
    batch.execute('''
      CREATE TABLE price_history (
        id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        product_id TEXT,
        product_name_before TEXT NOT NULL,
        product_name_after TEXT NOT NULL,
        currency TEXT NOT NULL DEFAULT 'ر.ي' CHECK (currency = 'ر.ي'),
        user_id TEXT,
        user_name TEXT NOT NULL,
        purchase_method TEXT CHECK (purchase_method IS NULL OR purchase_method IN ('pack', 'piece')),
        purchased_qty REAL CHECK (purchased_qty IS NULL OR purchased_qty > 0),
        units_per_pack REAL CHECK (units_per_pack IS NULL OR units_per_pack > 0),
        total_purchase_amount REAL CHECK (total_purchase_amount IS NULL OR total_purchase_amount >= 0),
        old_buy REAL NOT NULL CHECK (old_buy >= 0),
        new_buy REAL NOT NULL CHECK (new_buy >= 0),
        old_unit_cost REAL NOT NULL CHECK (old_unit_cost >= 0),
        new_unit_cost REAL NOT NULL CHECK (new_unit_cost >= 0),
        old_sell REAL NOT NULL CHECK (old_sell >= 0),
        new_sell REAL NOT NULL CHECK (new_sell >= 0),
        old_wholesale REAL NOT NULL CHECK (old_wholesale >= 0),
        new_wholesale REAL NOT NULL CHECK (new_wholesale >= 0),
        profit_method TEXT,
        profit_percent REAL,
        old_unit TEXT NOT NULL,
        new_unit TEXT NOT NULL,
        at TEXT NOT NULL,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE SET NULL,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE SET NULL
      );
    ''');
    batch.execute(
      'CREATE INDEX idx_price_history_shop_at ON price_history (shop_id, at DESC);',
    );
    batch.execute(
      'CREATE INDEX idx_price_history_product ON price_history (product_id);',
    );

    // 7. سجل أنشطة المستخدمين
    batch.execute('''
      CREATE TABLE user_activities (
        id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        user_id TEXT,
        user_name TEXT NOT NULL,
        description TEXT NOT NULL,
        at TEXT NOT NULL,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE SET NULL
      );
    ''');
    batch.execute(
      'CREATE INDEX idx_activities_shop_at ON user_activities (shop_id, at DESC);',
    );

    // 8. الجلسات المحلية (للمرحلة التالية مع الخادم المحلي)
    batch.execute('''
      CREATE TABLE sessions (
        token TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        shop_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      );
    ''');

    await batch.commit(noResult: true);
  }

  /// تهيئة المحل والوحدات الافتراضية عند أول تشغيل دون استبدال أي بيانات موجودة.
  Future<void> ensureDefaultShop({
    required String shopId,
    String storeName = 'متجر ثَمَن',
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.insert(
      'shops',
      {
        'id': shopId,
        'name': storeName,
        'currency': 'ر.ي',
        'wholesale_enabled': 1,
        'confirm_exit': 1,
        'profit_method': 'cost_percent',
        'profit_value': 15.0,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
