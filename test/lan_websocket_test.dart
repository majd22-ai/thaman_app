import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:thaman_app/services/auth/local_auth_service.dart';
import 'package:thaman_app/services/database/local_database_service.dart';
import 'package:thaman_app/services/server/lan_server_service.dart';

Future<({int statusCode, Map<String, dynamic> json})> _httpReq({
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

class _WsTestClient {
  final WebSocket socket;
  final List<Map<String, dynamic>> messages = [];
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();
  late final StreamSubscription<dynamic> _sub;
  final Completer<void> done = Completer<void>();

  _WsTestClient(this.socket) {
    _sub = socket.listen(
      (raw) {
        if (raw is String) {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          messages.add(map);
          _controller.add(map);
        }
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
    );
  }

  static Future<_WsTestClient> connect(int port) async {
    final socket = await WebSocket.connect('ws://127.0.0.1:$port/ws');
    return _WsTestClient(socket);
  }

  void send(Map<String, Object?> payload) => socket.add(jsonEncode(payload));

  Future<Map<String, dynamic>> waitForType(
    String type, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    for (final msg in messages) {
      if (msg['type'] == type) return msg;
    }
    return _controller.stream
        .firstWhere((m) => m['type'] == type)
        .timeout(timeout);
  }

  Future<void> close() async {
    await _sub.cancel();
    await _controller.close();
    await socket.close();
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
  late String empBToken;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('thaman_ws_test_');
    dbService = LocalDatabaseService(
      factory: databaseFactoryFfi,
      dbPath: p.join(tempDir.path, 'ws_test.db'),
    );
    await dbService.ensureDefaultShop(shopId: 'shop-a', storeName: 'متجر أ');
    await dbService.ensureDefaultShop(shopId: 'shop-b', storeName: 'متجر ب');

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
      id: 'emp-b',
      shopId: 'shop-b',
      fullName: 'موظف ب',
      username: 'emp_b',
      password: 'Password3!',
      role: 'employee',
    );

    server = LanServerService(
      authService: auth,
      databaseService: dbService,
      wsAuthTimeout: const Duration(milliseconds: 500),
      wsPingInterval: const Duration(seconds: 30),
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
    empBToken = (await auth.login(
      shopId: 'shop-b',
      username: 'emp_b',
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

  test('rejects token in query string', () async {
    final res = await _httpReq(
      method: 'GET',
      port: port,
      path: '/ws',
      query: {'token': 'secret'},
    );
    expect(res.statusCode, HttpStatus.badRequest);
    expect(res.json['error'], 'token_in_query_forbidden');
  });

  test('rejects unauthenticated, invalid, expired and disabled sessions', () async {
    // No auth message -> timeout close
    final silent = await _WsTestClient.connect(port);
    final timeoutMsg = await silent.waitForType('auth_error');
    expect(timeoutMsg['error'], 'auth_timeout');
    await silent.done.future.timeout(const Duration(seconds: 2));
    await silent.close();

    // Invalid token
    final bad = await _WsTestClient.connect(port);
    bad.send({'type': 'auth', 'token': 'invalid-token'});
    final badMsg = await bad.waitForType('auth_error');
    expect(badMsg['error'], 'invalid_token');
    await bad.done.future.timeout(const Duration(seconds: 2));
    await bad.close();

    // Expired session
    final expired = await auth.login(
      shopId: 'shop-a',
      username: 'emp_a',
      password: 'Password2!',
      sessionTtl: const Duration(milliseconds: -5),
    );
    final expClient = await _WsTestClient.connect(port);
    expClient.send({'type': 'auth', 'token': expired.token});
    final expMsg = await expClient.waitForType('auth_error');
    expect(expMsg['error'], 'session_expired');
    await expClient.done.future.timeout(const Duration(seconds: 2));
    await expClient.close();

    // Disabled account
    await auth.createUser(
      id: 'emp-off',
      shopId: 'shop-a',
      fullName: 'معطّل',
      username: 'emp_off',
      password: 'Password9!',
      role: 'employee',
      isActive: true,
    );
    final offSession = await auth.login(
      shopId: 'shop-a',
      username: 'emp_off',
      password: 'Password9!',
    );
    final db = await dbService.database;
    await db.update('users', {'is_active': 0}, where: 'id = ?', whereArgs: ['emp-off']);

    final offClient = await _WsTestClient.connect(port);
    offClient.send({'type': 'auth', 'token': offSession.token});
    final offMsg = await offClient.waitForType('auth_error');
    expect(offMsg['error'], 'account_disabled');
    await offClient.done.future.timeout(const Duration(seconds: 2));
    await offClient.close();
  });

  test('broadcasts ordered events per shop only, ignores fake client events and skips rollbacks', () async {
    final empA = await _WsTestClient.connect(port);
    final empB = await _WsTestClient.connect(port);
    empA.send({'type': 'auth', 'token': empAToken});
    empB.send({'type': 'auth', 'token': empBToken});

    final okA = await empA.waitForType('auth_ok');
    final okB = await empB.waitForType('auth_ok');
    expect(okA['shop_id'], 'shop-a');
    expect(okB['shop_id'], 'shop-b');
    expect(server.connectedClientsCount, 2);

    // Ping/pong works
    empA.send({'type': 'ping'});
    await empA.waitForType('pong');

    // Fake event from client must be ignored
    empA.send({'type': 'price_updated', 'data': {'sell': 1}});

    // 1. Add product -> seq 1
    await _httpReq(
      method: 'POST',
      port: port,
      path: '/api/products',
      token: adminAToken,
      body: {
        'id': 'p1',
        'name': 'زيت',
        'unit': 'كرتون',
        'units_per_pack': 12,
        'buy': 24000,
        'unit_cost': 2000,
        'sell': 2400,
      },
    );
    final added = await empA.waitForType('product_added');
    expect(added['sequence'], 1);

    // 2. Rolled-back pricing update must NOT broadcast any event
    final badPricing = await _httpReq(
      method: 'POST',
      port: port,
      path: '/api/products/p1/pricing',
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
    expect(badPricing.statusCode, HttpStatus.badRequest);

    // 3. Valid piece pricing update -> seq 2
    await _httpReq(
      method: 'POST',
      port: port,
      path: '/api/products/p1/pricing',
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
    final priceEv = await empA.waitForType('price_updated');
    expect(priceEv['sequence'], 2);
    expect((priceEv['data'] as Map)['new_unit_cost'], 500);

    // 4. Update, delete, settings_updated, unit_updated -> seq 3..6
    await _httpReq(
      method: 'PUT',
      port: port,
      path: '/api/products/p1',
      token: adminAToken,
      body: {'name': 'زيت ممتاز', 'unit': 'كرتون', 'buy': 2000, 'unit_cost': 500, 'sell': 600},
    );
    expect((await empA.waitForType('product_updated'))['sequence'], 3);

    await _httpReq(
      method: 'DELETE',
      port: port,
      path: '/api/products/p1',
      token: adminAToken,
    );
    expect((await empA.waitForType('product_deleted'))['sequence'], 4);

    server.broadcastEvent(shopId: 'shop-a', eventType: 'settings_updated', data: {'currency': 'ر.ي'});
    expect((await empA.waitForType('settings_updated'))['sequence'], 5);

    server.broadcastEvent(shopId: 'shop-a', eventType: 'unit_updated', data: {'name': 'كرتون'});
    expect((await empA.waitForType('unit_updated'))['sequence'], 6);

    // Shop B must NOT have received any of Shop A's events
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(
      empB.messages.where((m) => m['type'] != 'auth_ok'),
      isEmpty,
    );

    // Only real server events (no fake client event)
    final empAEvents = empA.messages
        .where((m) => m['type'] != 'auth_ok' && m['sequence'] != null)
        .map((m) => '${m['sequence']}:${m['type']}')
        .toList();
    expect(empAEvents, [
      '1:product_added',
      '2:price_updated',
      '3:product_updated',
      '4:product_deleted',
      '5:settings_updated',
      '6:unit_updated',
    ]);

    await empA.close();
    await empB.close();
  });

  test('closes socket on session revocation (logout) and server stop', () async {
    final c1 = await _WsTestClient.connect(port);
    c1.send({'type': 'auth', 'token': empAToken});
    await c1.waitForType('auth_ok');

    // Logout triggers session_revoked and closes socket
    await _httpReq(
      method: 'POST',
      port: port,
      path: '/api/auth/logout',
      token: empAToken,
    );
    final revoked = await c1.waitForType('session_revoked');
    expect(revoked['type'], 'session_revoked');
    await c1.done.future.timeout(const Duration(seconds: 2));
    await c1.close();

    // Server stop cleans up remaining connected sockets
    final c2 = await _WsTestClient.connect(port);
    c2.send({'type': 'auth', 'token': adminAToken});
    await c2.waitForType('auth_ok');
    expect(server.connectedClientsCount, 1);

    await server.stop();
    expect(server.connectedClientsCount, 0);
    await c2.done.future.timeout(const Duration(seconds: 2));
    await c2.close();
  });
}
