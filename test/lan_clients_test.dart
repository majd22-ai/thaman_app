import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:thaman_app/models/product.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/repositories/lan_endpoint_config.dart';
import 'package:thaman_app/repositories/lan_product_repository.dart';
import 'package:thaman_app/services/auth/local_auth_service.dart';
import 'package:thaman_app/services/database/local_database_service.dart';
import 'package:thaman_app/services/security/login_rate_limiter.dart';
import 'package:thaman_app/services/server/lan_server_service.dart';
import 'package:thaman_app/services/sync/ws_realtime_sync_service.dart';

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
  late LanEndpointConfig endpoint;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('thaman_lan_client_');
    dbService = LocalDatabaseService(
      factory: databaseFactoryFfi,
      dbPath: p.join(tempDir.path, 'client_test.db'),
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
      rateLimiter: LoginRateLimiter(maxAttempts: 5),
      wsPingInterval: const Duration(seconds: 30),
    );
    port = await server.start(
      address: InternetAddress.loopbackIPv4,
      preferredPort: 0,
    );
    endpoint = LanEndpointConfig(host: '127.0.0.1', port: port);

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

  test('LanProductRepository reads, searches Arabic, updates pricing and maps 401/403/404', () async {
    final adminRepo = LanProductRepository(
      endpoint: endpoint,
      tokenProvider: () => adminAToken,
      expectedShopId: 'shop-a',
    );
    final empRepo = LanProductRepository(
      endpoint: endpoint,
      tokenProvider: () => empAToken,
      expectedShopId: 'shop-a',
    );
    final noAuthRepo = LanProductRepository(
      endpoint: endpoint,
      tokenProvider: () => null,
      expectedShopId: 'shop-a',
    );

    // 401 when missing token
    await expectLater(
      noAuthRepo.getAll(),
      throwsA(isA<LanApiException>().having((e) => e.isUnauthorized, '401', isTrue)),
    );

    // Admin adds product
    await adminRepo.add(
      const Product(
        id: 'p-rice',
        shopId: 'shop-a',
        name: 'أرز بسمتي',
        unit: 'كرتون',
        unitsPerPack: 12,
        buy: 24000,
        unitCost: 2000,
        sell: 2400,
      ),
    );

    // Employee reads & searches Arabic
    final all = await empRepo.getAll();
    expect(all.length, 1);
    expect(all.first.name, 'أرز بسمتي');

    final found = await empRepo.search('  ارز ');
    expect(found.length, 1);

    // 404 returns null for getById
    expect(await empRepo.getById('nonexistent'), isNull);

    // 403 when employee tries to write
    await expectLater(
      empRepo.delete('p-rice'),
      throwsA(isA<LanApiException>().having((e) => e.isForbidden, '403', isTrue)),
    );
    await expectLater(
      empRepo.updateProductPricing(
        id: 'p-rice',
        purchaseMethod: PurchaseMethod.piece,
        quantity: 4,
        totalPurchaseAmount: 2000,
        profitMethod: ProfitMethod.costPercent,
        profitValue: 20,
        sell: 600,
      ),
      throwsA(isA<LanApiException>().having((e) => e.isForbidden, '403', isTrue)),
    );

    // Admin succeeds on piece pricing update
    final change = await adminRepo.updateProductPricing(
      id: 'p-rice',
      purchaseMethod: PurchaseMethod.piece,
      quantity: 4,
      totalPurchaseAmount: 2000,
      profitMethod: ProfitMethod.costPercent,
      profitValue: 20,
      sell: 600,
    );
    expect(change.after.unitCost, 500);
    expect((await empRepo.getHistory()).length, 1);
  });

  test('LanProductRepository handles 429 rate-limited response and endpoint change', () async {
    // Exhaust login limiter indirectly isn't via getAll; verify 429 mapping via a tiny stub server.
    final stub = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    stub.listen((req) async {
      req.response
        ..statusCode = HttpStatus.tooManyRequests
        ..headers.contentType = ContentType.json
        ..write('{"error":"too_many_requests","message":"انتظر قليلاً"}');
      await req.response.close();
    });

    final repo = LanProductRepository(
      endpoint: endpoint,
      tokenProvider: () => empAToken,
      expectedShopId: 'shop-a',
    );
    repo.updateEndpoint(LanEndpointConfig(host: '127.0.0.1', port: stub.port));
    await expectLater(
      repo.getAll(),
      throwsA(isA<LanApiException>().having((e) => e.isRateLimited, '429', isTrue)),
    );
    await stub.close(force: true);
  });

  test('WsRealtimeSyncService receives shop-scoped events, detects sequence gaps, and closes cleanly', () async {
    final gaps = <(int, int)>[];
    final syncA = WsRealtimeSyncService(
      endpoint: endpoint,
      tokenProvider: () => empAToken,
      reconnectBackoff: const [Duration(milliseconds: 50)],
      onGapDetected: (expected, received) => gaps.add((expected, received)),
    );
    final syncB = WsRealtimeSyncService(
      endpoint: endpoint,
      tokenProvider: () => empBToken,
      reconnectBackoff: const [Duration(milliseconds: 50)],
    );

    final addedFuture = syncA.onProductUpdated.first;
    final priceFuture = syncA.onPriceChanged.first;
    final bEvents = <Map<String, dynamic>>[];
    final bSub = syncB.onEvent.listen(bEvents.add);

    await syncA.connect(shopId: 'shop-a');
    await syncB.connect(shopId: 'shop-b');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(syncA.isConnected, isTrue);
    expect(syncB.isConnected, isTrue);

    final adminRepo = LanProductRepository(
      endpoint: endpoint,
      tokenProvider: () => adminAToken,
      expectedShopId: 'shop-a',
    );
    await adminRepo.add(
      const Product(
        id: 'p-sync',
        shopId: 'shop-a',
        name: 'سكر',
        unit: 'كيس',
        buy: 9500,
        unitCost: 9500,
        sell: 11000,
      ),
    );
    final added = await addedFuture.timeout(const Duration(seconds: 3));
    expect(added.id, 'p-sync');
    expect(syncA.lastSequence, 1);

    await adminRepo.updateProductPricing(
      id: 'p-sync',
      purchaseMethod: PurchaseMethod.pack,
      quantity: 1,
      totalPurchaseAmount: 10000,
      profitMethod: ProfitMethod.costPercent,
      profitValue: 15,
      sell: 11500,
    );
    final price = await priceFuture.timeout(const Duration(seconds: 3));
    expect(price.after.sell, 11500);
    expect(syncA.lastSequence, 2);

    // Shop B received ZERO events from Shop A
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(bEvents, isEmpty);

    // Simulate a missed event (server advances seq to 3 while client reconnects)
    server.broadcastEvent(
      shopId: 'shop-a',
      eventType: 'settings_updated',
      data: {'currency': 'ر.ي'},
    );
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(syncA.lastSequence, 3);

    // Drop server briefly, emit seq 4 on restart-equivalent hub, and verify gap detection
    await syncA.disconnect();
    expect(syncA.isConnected, isFalse);
    server.broadcastEvent(
      shopId: 'shop-a',
      eventType: 'unit_updated',
      data: {'name': 'كرتون'},
    );
    await syncA.connect(shopId: 'shop-a');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(gaps, isNotEmpty);
    expect(syncA.lastSequence, 4);

    await bSub.cancel();
    await syncA.dispose();
    await syncB.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(server.connectedClientsCount, 0);
  });

  test('WsRealtimeSyncService auto-reconnects after server restart and stops on session_revoked', () async {
    final revokedReasons = <String>[];
    final sync = WsRealtimeSyncService(
      endpoint: endpoint,
      tokenProvider: () => empAToken,
      reconnectBackoff: const [Duration(milliseconds: 40), Duration(milliseconds: 80)],
    );
    final revSub = sync.onSessionRevoked.listen(revokedReasons.add);

    await sync.connect(shopId: 'shop-a');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(sync.isConnected, isTrue);

    // Restart server on the same port to test automatic reconnection
    await server.stop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(sync.isConnected, isFalse);

    await server.start(address: InternetAddress.loopbackIPv4, preferredPort: port);
    for (var i = 0; i < 40 && !sync.isConnected; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(sync.isConnected, isTrue);

    // Revoking user session closes socket and prevents reconnect
    await server.disconnectUserSockets('emp-a');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(revokedReasons, contains('session_revoked'));
    expect(sync.isConnected, isFalse);

    await revSub.cancel();
    await sync.dispose();
  });
}
