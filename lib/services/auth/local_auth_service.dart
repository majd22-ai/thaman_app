import '../database/local_database_service.dart';
import '../security/password_hasher.dart';

class LocalAuthUser {
  final String id;
  final String shopId;
  final String fullName;
  final String username;
  final String role; // 'admin' | 'employee'
  final bool isActive;

  const LocalAuthUser({
    required this.id,
    required this.shopId,
    required this.fullName,
    required this.username,
    required this.role,
    this.isActive = true,
  });

  bool get isAdmin => role == 'admin';

  Map<String, Object?> toJson() => {
    'id': id,
    'shop_id': shopId,
    'full_name': fullName,
    'username': username,
    'role': role,
    'is_active': isActive,
  };
}

class LocalSession {
  final String token;
  final LocalAuthUser user;
  final String shopName;
  final String currency;
  final DateTime expiresAt;

  const LocalSession({
    required this.token,
    required this.user,
    required this.shopName,
    required this.currency,
    required this.expiresAt,
  });

  Map<String, Object?> toPublicJson({bool includeToken = false}) => {
    if (includeToken) 'token': token,
    'user': user.toJson(),
    'shop': {
      'id': user.shopId,
      'name': shopName,
      'currency': currency,
    },
    'expires_at': expiresAt.toIso8601String(),
  };
}

class LocalAuthException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  const LocalAuthException(this.statusCode, this.code, this.message);

  @override
  String toString() => message;
}

/// خدمة المصادقة والجلسات المحلية فوق SQLite.
/// - كلمات المرور تُخزَّن بـ PBKDF2-HMAC-SHA256 مع Salt عشوائي.
/// - رموز الجلسات تُخزَّن مجزّأة بـ SHA-256.
/// - الدور (`role`) و`shop_id` يُستخرجان دائماً من SQLite وليس من العميل.
class LocalAuthService {
  final LocalDatabaseService databaseService;
  final String defaultShopId;
  final int hashIterations;

  LocalAuthService({
    required this.databaseService,
    this.defaultShopId = 'local-shop',
    this.hashIterations = PasswordHasher.defaultIterations,
  });

  /// إنشاء مستخدم محلي جديد بكلمة مرور مجزّأة.
  Future<LocalAuthUser> createUser({
    required String id,
    required String shopId,
    required String fullName,
    required String username,
    required String password,
    required String role,
    bool isActive = true,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final cleanName = fullName.trim();
    if (cleanUsername.isEmpty || cleanName.isEmpty || password.length < 4) {
      throw const LocalAuthException(
        400,
        'invalid_input',
        'الاسم واسم المستخدم وكلمة المرور (4 أحرف على الأقل) مطلوبة',
      );
    }
    if (role != 'admin' && role != 'employee') {
      throw const LocalAuthException(400, 'invalid_role', 'الدور غير صالح');
    }

    final salt = PasswordHasher.generateSalt();
    final hash = PasswordHasher.hashPassword(
      password: password,
      salt: salt,
      iterations: hashIterations,
    );
    final db = await databaseService.database;
    await db.insert('users', {
      'id': id,
      'shop_id': shopId,
      'full_name': cleanName,
      'username': cleanUsername,
      'password_hash': hash,
      'password_salt': salt,
      'role': role,
      'is_active': isActive ? 1 : 0,
      'created_at': DateTime.now().toIso8601String(),
    });
    return LocalAuthUser(
      id: id,
      shopId: shopId,
      fullName: cleanName,
      username: cleanUsername,
      role: role,
      isActive: isActive,
    );
  }

  /// التحقق من بيانات الدخول وإصدار جلسة عشوائية مرتبطة بـ `user_id` و`shop_id`.
  Future<LocalSession> login({
    String? shopId,
    required String username,
    required String password,
    Duration sessionTtl = const Duration(hours: 24),
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final targetShop = (shopId == null || shopId.trim().isEmpty)
        ? defaultShopId
        : shopId.trim();

    if (cleanUsername.isEmpty || password.isEmpty) {
      throw const LocalAuthException(
        400,
        'invalid_input',
        'اسم المستخدم وكلمة المرور مطلوبان',
      );
    }

    final db = await databaseService.database;
    final rows = await db.rawQuery(
      '''
      SELECT u.id, u.shop_id, u.full_name, u.username, u.password_hash,
             u.password_salt, u.role, u.is_active,
             s.name AS shop_name, s.currency AS shop_currency
      FROM users u
      INNER JOIN shops s ON s.id = u.shop_id
      WHERE u.shop_id = ? AND u.username = ?
      LIMIT 1
      ''',
      [targetShop, cleanUsername],
    );

    if (rows.isEmpty) {
      throw const LocalAuthException(
        401,
        'invalid_credentials',
        'اسم المستخدم أو كلمة المرور غير صحيحة',
      );
    }

    final row = rows.first;
    final isActive = (row['is_active'] as int) == 1;
    final salt = row['password_salt'] as String?;
    final expectedHash = row['password_hash'] as String?;

    if (!isActive || salt == null || expectedHash == null) {
      throw const LocalAuthException(
        401,
        'invalid_credentials',
        'اسم المستخدم أو كلمة المرور غير صحيحة',
      );
    }

    final valid = PasswordHasher.verifyPassword(
      password: password,
      salt: salt,
      expectedHash: expectedHash,
      iterations: hashIterations,
    );
    if (!valid) {
      throw const LocalAuthException(
        401,
        'invalid_credentials',
        'اسم المستخدم أو كلمة المرور غير صحيحة',
      );
    }

    final token = PasswordHasher.generateSessionToken();
    final tokenHash = PasswordHasher.hashToken(token);
    final now = DateTime.now();
    final expiresAt = now.add(sessionTtl);

    await db.insert('sessions', {
      'token': tokenHash,
      'user_id': row['id'] as String,
      'shop_id': row['shop_id'] as String,
      'created_at': now.toIso8601String(),
      'expires_at': expiresAt.toIso8601String(),
    });

    final user = LocalAuthUser(
      id: row['id'] as String,
      shopId: row['shop_id'] as String,
      fullName: row['full_name'] as String,
      username: row['username'] as String,
      role: row['role'] as String,
      isActive: true,
    );

    return LocalSession(
      token: token,
      user: user,
      shopName: row['shop_name'] as String,
      currency: row['shop_currency'] as String,
      expiresAt: expiresAt,
    );
  }

  /// التحقق من صحة الجلسة وجلب الدور و`shop_id` الحاليين من SQLite مباشرة.
  Future<LocalSession> validateSession(String token) async {
    if (token.trim().isEmpty) {
      throw const LocalAuthException(401, 'missing_token', 'رمز الجلسة مفقود');
    }

    final db = await databaseService.database;
    final tokenHash = PasswordHasher.hashToken(token);
    final rows = await db.rawQuery(
      '''
      SELECT se.token, se.expires_at,
             u.id, u.shop_id, u.full_name, u.username, u.role, u.is_active,
             s.name AS shop_name, s.currency AS shop_currency
      FROM sessions se
      INNER JOIN users u ON u.id = se.user_id AND u.shop_id = se.shop_id
      INNER JOIN shops s ON s.id = se.shop_id
      WHERE se.token = ?
      LIMIT 1
      ''',
      [tokenHash],
    );

    if (rows.isEmpty) {
      throw const LocalAuthException(401, 'invalid_token', 'الجلسة غير صالحة');
    }

    final row = rows.first;
    final expiresAt = DateTime.parse(row['expires_at'] as String);
    if (!expiresAt.isAfter(DateTime.now())) {
      await db.delete('sessions', where: 'token = ?', whereArgs: [tokenHash]);
      throw const LocalAuthException(401, 'session_expired', 'انتهت صلاحية الجلسة');
    }

    if ((row['is_active'] as int) != 1) {
      await db.delete('sessions', where: 'token = ?', whereArgs: [tokenHash]);
      throw const LocalAuthException(403, 'account_disabled', 'الحساب معطّل');
    }

    return LocalSession(
      token: token,
      user: LocalAuthUser(
        id: row['id'] as String,
        shopId: row['shop_id'] as String,
        fullName: row['full_name'] as String,
        username: row['username'] as String,
        role: row['role'] as String,
        isActive: true,
      ),
      shopName: row['shop_name'] as String,
      currency: row['shop_currency'] as String,
      expiresAt: expiresAt,
    );
  }

  /// إلغاء الجلسة الحالية عند تسجيل الخروج.
  Future<void> logout(String token) async {
    if (token.trim().isEmpty) return;
    final db = await databaseService.database;
    final tokenHash = PasswordHasher.hashToken(token);
    await db.delete('sessions', where: 'token = ?', whereArgs: [tokenHash]);
  }

  /// إلغاء جميع جلسات مستخدم معيّن (عند تعطيله أو تغيير كلمة مروره).
  Future<void> revokeUserSessions(String userId) async {
    final db = await databaseService.database;
    await db.delete('sessions', where: 'user_id = ?', whereArgs: [userId]);
  }

  /// حذف الجلسات المنتهية دورياً.
  Future<int> pruneExpiredSessions() async {
    final db = await databaseService.database;
    return db.delete(
      'sessions',
      where: 'expires_at <= ?',
      whereArgs: [DateTime.now().toIso8601String()],
    );
  }
}
