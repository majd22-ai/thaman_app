import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:thaman_app/services/auth/local_auth_service.dart';
import 'package:thaman_app/services/database/local_database_service.dart';
import 'package:thaman_app/services/security/login_rate_limiter.dart';
import 'package:thaman_app/services/server/lan_server_service.dart';

Future<({int statusCode, Map<String, dynamic> json})> _req({
  required String method,
  required int port,
  required String path,
  Map<String, String>? query,
  Map<String, Object?>? body,
  String? token,
}) async {
  final client = HttpClient();
  try {
    final uri = Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: port,
      path: path,
      queryParameters: query,
    );
    final req = await client.openUrl(method, uri);
    if (token != null) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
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
  late String adminAToken;
  late String empAToken;
  late String adminBToken;
  final events = <({String type, String shopId})>[];
  var fakeNow = DateTime(2026, 12, 23, 12, 0);

  setUp(() async {
    events.clear();
    fakeNow = DateTime(2026, 12, 23, 12, 0);
    tempDir = await Directory.systemTemp.createTemp('thaman_rest_test_');
    dbService = LocalDatabaseService(
      factory: databaseFactoryFfi,
      dbPath: p.join(tempDir.path, 'rest_test.db'),
    );
    await dbService.ensureDefaultShop(shopId: 'shop-a', storeName: 'متجر أ');
    await dbService.ensureDefaultShop(shopId: 'shop-b', storeName: 'متجر ب');
    final db = await dbService.database;
    await db.insert('units', {
      'id': 'u-kg-a',
      'shop_id': 'shop-a',
      'name': 'كجم',
      'dimension': 'وزن',
      'factor': 1000.0,
      'is_system': 1,
      'created_at': fakeNow.toIso8601String(),
    });

    auth = LocalAuthService(
      databaseService: dbService,
      defaultShopId: 'shop-a',
      hashIterations: 1000,
    );
    await auth.createUser(
      id: 'admin-a',
      shopId: 'shop-a',
      fullName: 'مدير أ',
      username: 'admin_a',
      password: 'Password1!',
      role: 'admin',
    );
    await auth.createUser(
      id: 'emp-a',
      shopId: 'shop-a',
      fullName: 'موظف أ',
      username: 'emp_a',
      password: 'Password2!',
      role: 'employee',
    );
    await auth.createUser(
      id: 'admin-b',
      shopId: 'shop-b',
      fullName: 'مدير ب',
      username: 'admin_b',
      password: 'Password3!',
      role: 'admin',
    );

    server = LanServerService(
      authService: auth,
      databaseService: dbService,
      rateLimiter: LoginRateLimiter(maxAttempts: 5, clock: () => fakeNow),
      onMutationCommitted: (type, shopId, payload) {
        events.add((type: type, shopId: shopId));
      },
    );
    port = await server.start(
      address: InternetAddress.loopbackIPv4,
      preferredPort: 0,
    );

    adminAToken = (await auth.login(
      shopId: 'shop-a',
      username: 'admin_a',
      password: 'Password1!',
    )).token;
    empAToken = (await auth.login(
      shopId: 'shop-a',
      username: 'emp_a',
      password: 'Password2!',
    )).token;
    adminBToken = (await auth.login(
      shopId: 'shop-b',
      username: 'admin_b',
      password: 'Password3!',
    )).token;
  });

  tearDown(() async {
    await server.stop();
    await dbService.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('requires valid session (401) for all protected endpoints', () async {
    for (final path in [
      '/api/products',
      '/api/products/p1',
      '/api/products/search',
      '/api/history',
      '/api/units',
      '/api/settings',
    ]) {
      final res = await _req(method: 'GET', port: port, path: path);
      expect(res.statusCode, HttpStatus.unauthorized, reason: path);
    }
  });

  test('admin CRUD, pack & piece pricing, Arabic search, atomic rollback and shop isolation', () async {
    // Admin creates product (client-supplied shop_id is ignored)
    final created = await _req(
      method: 'POST',
      port: port,
      path: '/api/products',
      token: adminAToken,
      body: {
        'id': 'p-oil',
        'shop_id': 'shop-b',
        'name': 'أرز بسمتي',
        'category': 'حبوب',
        'product_type': 'هندي',
        'unit': 'كرتون',
        'units_per_pack': 12,
        'buy': 24000,
        'unit_cost': 2000,
        'sell': 2400,
        'wholesale': 2250,
      },
    );
    expect(created.statusCode, HttpStatus.created);
    expect(created.json['shop_id'], 'shop-a');

    // Arabic normalized search
    final search = await _req(
      method: 'GET',
      port: port,
      path: '/api/products/search',
      query: {'q': '  ارز '},
      token: empAToken,
    );
    expect(search.statusCode, HttpStatus.ok);
    expect((search.json['items'] as List).length, 1);

    // Employee can read units & settings
    final units = await _req(
      method: 'GET',
      port: port,
      path: '/api/units',
      token: empAToken,
    );
    expect(units.statusCode, HttpStatus.ok);
    expect((units.json['items'] as List).length, 1);

    final settings = await _req(
      method: 'GET',
      port: port,
      path: '/api/settings',
      token: empAToken,
    );
    expect(settings.statusCode, HttpStatus.ok);
    expect(settings.json['currency'], 'ر.ي');

    // Employee blocked from all write endpoints (403)
    expect(
      (await _req(
        method: 'POST',
        port: port,
        path: '/api/products',
        token: empAToken,
        body: {'id': 'px', 'name': 'x', 'unit': 'حبة', 'buy': 10, 'sell': 20},
      )).statusCode,
      HttpStatus.forbidden,
    );
    expect(
      (await _req(
        method: 'PUT',
        port: port,
        path: '/api/products/p-oil',
        token: empAToken,
        body: {'name': 'hacked', 'unit': 'حبة', 'buy': 1, 'sell': 2},
      )).statusCode,
      HttpStatus.forbidden,
    );
    expect(
      (await _req(
        method: 'DELETE',
        port: port,
        path: '/api/products/p-oil',
        token: empAToken,
      )).statusCode,
      HttpStatus.forbidden,
    );
    expect(
      (await _req(
        method: 'POST',
        port: port,
        path: '/api/products/p-oil/pricing',
        token: empAToken,
        body: {
          'purchase_method': 'piece',
          'quantity': 4,
          'total_purchase_amount': 2000,
          'profit_method': 'cost_percent',
          'profit_value': 20,
          'sell': 600,
        },
      )).statusCode,
      HttpStatus.forbidden,
    );

    // Shop isolation: shop-b sees nothing
    final bList = await _req(
      method: 'GET',
      port: port,
      path: '/api/products',
      token: adminBToken,
    );
    expect((bList.json['items'] as List), isEmpty);
    expect(
      (await _req(
        method: 'GET',
        port: port,
        path: '/api/products/p-oil',
        token: adminBToken,
      )).statusCode,
      HttpStatus.notFound,
    );

    // Pack pricing (24000 / 12 = 2000)
    final pack = await _req(
      method: 'POST',
      port: port,
      path: '/api/products/p-oil/pricing',
      token: adminAToken,
      body: {
        'purchase_method': 'pack',
        'quantity': 12,
        'total_purchase_amount': 24000,
        'profit_method': 'cost_percent',
        'profit_value': 25,
        'sell': 2500,
      },
    );
    expect(pack.statusCode, HttpStatus.ok);
    expect(pack.json['new_unit_cost'], 2000);

    // Piece pricing (2000 / 4 = 500) without changing base unit
    final piece = await _req(
      method: 'POST',
      port: port,
      path: '/api/products/p-oil/pricing',
      token: adminAToken,
      body: {
        'purchase_method': 'piece',
        'quantity': 4,
        'total_purchase_amount': 2000,
        'profit_method': 'cost_percent',
        'profit_value': 20,
        'sell': 600,
      },
    );
    expect(piece.statusCode, HttpStatus.ok);
    expect(piece.json['new_unit_cost'], 500);
    expect(piece.json['new_unit'], 'كرتون');

    // Failed pricing leaves no partial history
    final failed = await _req(
      method: 'POST',
      port: port,
      path: '/api/products/p-oil/pricing',
      token: adminAToken,
      body: {
        'purchase_method': 'piece',
        'quantity': 0,
        'total_purchase_amount': 2000,
        'profit_method': 'cost_percent',
        'profit_value': 20,
        'sell': 600,
      },
    );
    expect(failed.statusCode, HttpStatus.badRequest);

    final history = await _req(
      method: 'GET',
      port: port,
      path: '/api/history',
      token: empAToken,
    );
    expect((history.json['items'] as List).length, 2);

    // Admin updates & deletes product; history stays
    final updated = await _req(
      method: 'PUT',
      port: port,
      path: '/api/products/p-oil',
      token: adminAToken,
      body: {
        'name': 'أرز ممتاز',
        'unit': 'كرتون',
        'buy': 2000,
        'unit_cost': 500,
        'sell': 600,
        'wholesale': 580,
      },
    );
    expect(updated.statusCode, HttpStatus.ok);
    expect(updated.json['name'], 'أرز ممتاز');

    final deleted = await _req(
      method: 'DELETE',
      port: port,
      path: '/api/products/p-oil',
      token: adminAToken,
    );
    expect(deleted.statusCode, HttpStatus.ok);
    expect(events.map((e) => e.type).toList(), [
      'product_added',
      'price_updated',
      'price_updated',
      'product_updated',
      'product_deleted',
    ]);
  });

  test('login rate limiting locks out after 5 failed attempts without leaking user existence', () async {
    String? msgKnown;
    String? msgUnknown;
    for (var i = 0; i < 5; i++) {
      final r = await _req(
        method: 'POST',
        port: port,
        path: '/api/auth/login',
        body: {'username': 'admin_a', 'password': 'wrong'},
      );
      expect(r.statusCode, HttpStatus.unauthorized);
      msgKnown = r.json['message'] as String?;
    }
    final lockedKnown = await _req(
      method: 'POST',
      port: port,
      path: '/api/auth/login',
      body: {'username': 'admin_a', 'password': 'Password1!'},
    );
    expect(lockedKnown.statusCode, HttpStatus.tooManyRequests);

    for (var i = 0; i < 5; i++) {
      final r = await _req(
        method: 'POST',
        port: port,
        path: '/api/auth/login',
        body: {'username': 'ghost_user', 'password': 'wrong'},
      );
      expect(r.statusCode, HttpStatus.unauthorized);
      msgUnknown = r.json['message'] as String?;
    }
    final lockedUnknown = await _req(
      method: 'POST',
      port: port,
      path: '/api/auth/login',
      body: {'username': 'ghost_user', 'password': 'wrong'},
    );
    expect(lockedUnknown.statusCode, HttpStatus.tooManyRequests);
    expect(msgKnown, msgUnknown);

    // After lockout expires, valid login succeeds again
    fakeNow = fakeNow.add(const Duration(seconds: 31));
    final unlocked = await _req(
      method: 'POST',
      port: port,
      path: '/api/auth/login',
      body: {'username': 'admin_a', 'password': 'Password1!'},
    );
    expect(unlocked.statusCode, HttpStatus.ok);
  });

  test('rejects session immediately after disabling user account', () async {
    final db = await dbService.database;
    await db.update(
      'users',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: ['emp-a'],
    );
    final res = await _req(
      method: 'GET',
      port: port,
      path: '/api/products',
      token: empAToken,
    );
    expect(res.statusCode, HttpStatus.forbidden);
    expect(res.json['error'], 'account_disabled');
  });
}
