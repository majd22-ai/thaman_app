import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:thaman_app/models/product.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/repositories/lan_endpoint_config.dart';
import 'package:thaman_app/repositories/lan_product_repository.dart';
import 'package:thaman_app/repositories/sqlite_product_repository.dart';
import 'package:thaman_app/services/runtime/thaman_lan_runtime.dart';
import 'package:thaman_app/services/security/password_hasher.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('thaman_runtime_test_');
    dbPath = p.join(tempDir.path, 'runtime_test.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('PBKDF2 async Isolate helpers hash and verify passwords accurately', () async {
    final salt = PasswordHasher.generateSalt();
    final hash = await PasswordHasher.hashPasswordAsync(
      password: 'SecretPassword99',
      salt: salt,
      iterations: 1000,
    );
    expect(hash, isNot('SecretPassword99'));
    expect(
      await PasswordHasher.verifyPasswordAsync(
        password: 'SecretPassword99',
        salt: salt,
        expectedHash: hash,
        iterations: 1000,
      ),
      isTrue,
    );
    expect(
      await PasswordHasher.verifyPasswordAsync(
        password: 'WrongPassword',
        salt: salt,
        expectedHash: hash,
        iterations: 1000,
      ),
      isFalse,
    );
  });

  test('admin host starts once, employee connects, receives live price updates, and cleans up', () async {
    final adminRuntime = ThamanLanRuntime(
      shopId: 'shop-main',
      storeName: 'متجر ثَمَن الرئيسي',
    );
    final empRuntime = ThamanLanRuntime(
      shopId: 'shop-main',
      storeName: 'متجر ثَمَن الرئيسي',
    );

    // 1. Start Admin Host (SQLite + LocalAuth + LanServer)
    final port = await adminRuntime.startAdminHost(
      databaseFactoryOverride: databaseFactoryFfi,
      dbPath: dbPath,
      bindAddress: InternetAddress.loopbackIPv4,
      preferredPort: 0,
      hashIterations: 1000,
    );
    expect(adminRuntime.mode, ThamanDeviceMode.adminHost);
    expect(adminRuntime.isServerRunning, isTrue);
    expect(adminRuntime.activeRepository, isA<SqliteProductRepository>());

    // Starting again must NOT create a second server
    final secondCallPort = await adminRuntime.startAdminHost(
      databaseFactoryOverride: databaseFactoryFfi,
      dbPath: dbPath,
      bindAddress: InternetAddress.loopbackIPv4,
      preferredPort: 0,
      hashIterations: 1000,
    );
    expect(secondCallPort, port);

    // Seed admin & employee accounts
    final auth = adminRuntime.localAuthService!;
    await auth.createUser(
      id: 'u-admin',
      shopId: 'shop-main',
      fullName: 'صاحب المحل',
      username: 'owner',
      password: 'OwnerPassword1!',
      role: 'admin',
    );
    await auth.createUser(
      id: 'u-emp',
      shopId: 'shop-main',
      fullName: 'عامل المحل',
      username: 'worker',
      password: 'WorkerPassword2!',
      role: 'employee',
    );

    final endpoint = LanEndpointConfig(host: '127.0.0.1', port: port);

    // 2. Employee logs in via REST and connects WebSocket
    final empUser = await empRuntime.loginAsEmployee(
      endpoint: endpoint,
      username: 'worker',
      password: 'WorkerPassword2!',
      reconnectBackoff: const [Duration(milliseconds: 50)],
    );
    expect(empUser.role, UserRole.viewer);
    expect(empRuntime.mode, ThamanDeviceMode.employeeClient);
    expect(empRuntime.isServerRunning, isFalse);
    expect(empRuntime.activeRepository, isA<LanProductRepository>());

    // Employee MUST NOT be allowed to start a host server
    await expectLater(
      empRuntime.startAdminHost(
        databaseFactoryOverride: databaseFactoryFfi,
        dbPath: p.join(tempDir.path, 'forbidden.db'),
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
      ),
      throwsStateError,
    );

    // Wait for WebSocket auth_ok
    for (var i = 0; i < 30 && !empRuntime.isEmployeeConnected; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    expect(empRuntime.isEmployeeConnected, isTrue);

    // 3. Employee write attempt is rejected (403)
    final empRepo = empRuntime.activeRepository as LanProductRepository;
    await expectLater(
      empRepo.add(
        const Product(
          id: 'p-bad',
          shopId: 'shop-main',
          name: 'ممنوع',
          unit: 'حبة',
          buy: 100,
          unitCost: 100,
          sell: 150,
        ),
      ),
      throwsA(isA<LanApiException>().having((e) => e.isForbidden, '403', isTrue)),
    );

    // 4. Admin adds product & updates price via REST -> Employee ProductService updates live!
    final adminSession = await auth.login(
      shopId: 'shop-main',
      username: 'owner',
      password: 'OwnerPassword1!',
    );
    final adminApi = LanProductRepository(
      endpoint: endpoint,
      tokenProvider: () => adminSession.token,
      expectedShopId: 'shop-main',
    );
    await adminApi.add(
      const Product(
        id: 'p-oil',
        shopId: 'shop-main',
        name: 'زيت طعام',
        unit: 'كرتون',
        unitsPerPack: 12,
        buy: 24000,
        unitCost: 2000,
        sell: 2400,
      ),
    );
    for (var i = 0; i < 30 && empRuntime.productService.product('p-oil') == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    expect(empRuntime.productService.product('p-oil')?.sell, 2400);

    await adminApi.updateProductPricing(
      id: 'p-oil',
      purchaseMethod: PurchaseMethod.piece,
      quantity: 4,
      totalPurchaseAmount: 2000,
      profitMethod: ProfitMethod.costPercent,
      profitValue: 20,
      sell: 600,
    );
    for (var i = 0; i < 30 && empRuntime.productService.product('p-oil')?.sell != 600; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    expect(empRuntime.productService.product('p-oil')?.unitCost, 500);
    expect(empRuntime.productService.product('p-oil')?.sell, 600);
    expect(empRuntime.productService.history.length, 1);

    // 5. Employee logout stops WebSocket cleanly
    await empRuntime.logoutEmployee();
    expect(empRuntime.isEmployeeConnected, isFalse);
    expect(empRuntime.activeUser, isNull);

    // 6. Dispose cleans up server, sockets and database
    await empRuntime.dispose();
    await adminRuntime.dispose();
    expect(adminRuntime.isServerRunning, isFalse);
  });
}
