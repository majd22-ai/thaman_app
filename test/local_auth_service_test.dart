import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:thaman_app/services/auth/local_auth_service.dart';
import 'package:thaman_app/services/database/local_database_service.dart';
import 'package:thaman_app/services/security/password_hasher.dart';
import 'package:thaman_app/services/server/lan_server_service.dart';

Future<({int statusCode, Map<String, dynamic> json})> _request({
  required String method,
  required int port,
  required String path,
  Map<String, Object?>? body,
  String? bearerToken,
}) async {
  final client = HttpClient();
  try {
    final uri = Uri(scheme: 'http', host: '127.0.0.1', port: port, path: path);
    final req = await client.openUrl(method, uri);
    if (bearerToken != null) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerToken');
    }
    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      req.headers.contentType = ContentType.json;
      req.headers.contentLength = bytes.length;
      req.add(bytes);
    }
    final res = await req.close();
    final raw = await utf8.decoder.bind(res).join();
    return (
      statusCode: res.statusCode,
      json: jsonDecode(raw) as Map<String, dynamic>,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late LocalDatabaseService dbService;
  late LocalAuthService auth;
  late LanServerService server;
  late int port;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('thaman_auth_test_');
    dbService = LocalDatabaseService(
      factory: databaseFactoryFfi,
      dbPath: p.join(tempDir.path, 'auth_test.db'),
    );
    await dbService.ensureDefaultShop(shopId: 'shop-a', storeName: 'متجر أ');
    await dbService.ensureDefaultShop(shopId: 'shop-b', storeName: 'متجر ب');

    auth = LocalAuthService(
      databaseService: dbService,
      defaultShopId: 'shop-a',
      // عدد تكرارات أقل داخل اختبارات الوحدة لتسريع التشغيل فقط
      hashIterations: 1000,
    );
    await auth.createUser(
      id: 'u-admin',
      shopId: 'shop-a',
      fullName: 'أحمد المدير',
      username: 'admin',
      password: 'StrongPassword123',
      role: 'admin',
    );
    await auth.createUser(
      id: 'u-emp',
      shopId: 'shop-a',
      fullName: 'سالم الموظف',
      username: 'employee',
      password: 'EmpPassword456',
      role: 'employee',
    );
    server = LanServerService(
      authService: auth,
      sessionTtl: const Duration(minutes: 5),
    );
    port = await server.start(
      address: InternetAddress.loopbackIPv4,
      preferredPort: 0,
    );
  });

  tearDown(() async {
    await server.stop();
    await dbService.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('passwords are stored as salted PBKDF2 hashes, never plaintext', () async {
    final db = await dbService.database;
    final rows = await db.query('users', where: 'id = ?', whereArgs: ['u-admin']);
    final storedHash = rows.single['password_hash'] as String;
    final storedSalt = rows.single['password_salt'] as String;

    expect(storedHash, isNot('StrongPassword123'));
    expect(storedSalt, isNotEmpty);
    expect(
      PasswordHasher.verifyPassword(
        password: 'StrongPassword123',
        salt: storedSalt,
        expectedHash: storedHash,
        iterations: 1000,
      ),
      isTrue,
    );
    expect(
      PasswordHasher.verifyPassword(
        password: 'WrongPassword',
        salt: storedSalt,
        expectedHash: storedHash,
        iterations: 1000,
      ),
      isFalse,
    );
  });

  test('valid login ignores spoofed role, /me works, logout revokes token', () async {
    final loginRes = await _request(
      method: 'POST',
      port: port,
      path: '/api/auth/login',
      body: {
        'username': 'employee',
        'password': 'EmpPassword456',
        // محاولة تزوير الدور من جهة العميل
        'role': 'admin',
      },
    );
    expect(loginRes.statusCode, HttpStatus.ok);
    final token = loginRes.json['token'] as String;
    expect(token, isNotEmpty);
    expect((loginRes.json['user'] as Map)['role'], 'employee');
    expect((loginRes.json['user'] as Map)['shop_id'], 'shop-a');

    // التأكد أن التوكن مخزّن مجزّأً داخل جدول sessions وليس نصاً صريحاً
    final db = await dbService.database;
    final sessions = await db.query('sessions');
    expect(sessions.single['token'], isNot(token));

    // /api/auth/me يعيد المستخدم الصحيح
    final meRes = await _request(
      method: 'GET',
      port: port,
      path: '/api/auth/me',
      bearerToken: token,
    );
    expect(meRes.statusCode, HttpStatus.ok);
    expect((meRes.json['user'] as Map)['id'], 'u-emp');

    // تسجيل الخروج يلغي الجلسة فوراً
    final logoutRes = await _request(
      method: 'POST',
      port: port,
      path: '/api/auth/logout',
      bearerToken: token,
    );
    expect(logoutRes.statusCode, HttpStatus.ok);

    final afterLogout = await _request(
      method: 'GET',
      port: port,
      path: '/api/auth/me',
      bearerToken: token,
    );
    expect(afterLogout.statusCode, HttpStatus.unauthorized);
  });

  test('rejects wrong password, missing/invalid token, and cross-shop login', () async {
    final badPass = await _request(
      method: 'POST',
      port: port,
      path: '/api/auth/login',
      body: {'username': 'admin', 'password': 'wrong'},
    );
    expect(badPass.statusCode, HttpStatus.unauthorized);

    final crossShop = await _request(
      method: 'POST',
      port: port,
      path: '/api/auth/login',
      body: {
        'shop_id': 'shop-b',
        'username': 'admin',
        'password': 'StrongPassword123',
      },
    );
    expect(crossShop.statusCode, HttpStatus.unauthorized);

    final missingToken = await _request(
      method: 'GET',
      port: port,
      path: '/api/auth/me',
    );
    expect(missingToken.statusCode, HttpStatus.unauthorized);

    final invalidToken = await _request(
      method: 'GET',
      port: port,
      path: '/api/auth/me',
      bearerToken: 'fake-token-123',
    );
    expect(invalidToken.statusCode, HttpStatus.unauthorized);
  });

  test('rejects expired sessions', () async {
    final shortSession = await auth.login(
      username: 'admin',
      password: 'StrongPassword123',
      sessionTtl: const Duration(milliseconds: -10),
    );
    final res = await _request(
      method: 'GET',
      port: port,
      path: '/api/auth/me',
      bearerToken: shortSession.token,
    );
    expect(res.statusCode, HttpStatus.unauthorized);
    expect(res.json['error'], 'session_expired');
  });

  test('health endpoint remains unaffected', () async {
    final health = await _request(
      method: 'GET',
      port: port,
      path: '/api/health',
    );
    expect(health.statusCode, HttpStatus.ok);
    expect(health.json['status'], 'ok');
  });
}
