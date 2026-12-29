import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:sqflite/sqflite.dart';
import '../../models/session_models.dart';
import '../../repositories/lan_endpoint_config.dart';
import '../../repositories/lan_product_repository.dart';
import '../../repositories/product_repository.dart';
import '../../repositories/sqlite_product_repository.dart';
import '../auth/local_auth_service.dart';
import '../database/local_database_service.dart';
import '../product_service.dart';
import '../server/lan_server_service.dart';
import '../sync/ws_realtime_sync_service.dart';

/// وضع تشغيل جهاز ثَمَن في الشبكة المحلية (LAN).
enum ThamanDeviceMode {
  /// هاتف صاحب المحل: يشغّل SQLite وخادم HTTP/WebSocket المحلي.
  adminHost,

  /// هاتف الموظف: يتصل بخادم صاحب المحل للعرض والمزامنة الفورية فقط.
  employeeClient,
}

/// منسّق التشغيل (Composition Root) الذي يربط SQLite وLanServerService
/// وLanProductRepository وWsRealtimeSyncService مع [ProductService]
/// دون إنشاء قواعد بيانات أو خوادم مكررة عند إعادة بناء الواجهات.
class ThamanLanRuntime {
  final ProductService productService;
  final String shopId;
  final String storeName;

  ThamanDeviceMode? _mode;
  LocalDatabaseService? _databaseService;
  LocalAuthService? _authService;
  SqliteProductRepository? _sqliteRepo;
  LanServerService? _lanServer;

  LanEndpointConfig? _employeeEndpoint;
  LanProductRepository? _lanRepo;
  WsRealtimeSyncService? _wsClient;
  String? _employeeToken;
  AppUser? _activeUser;

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _disposed = false;

  ThamanLanRuntime({
    ProductService? productService,
    this.shopId = 'local-shop',
    this.storeName = 'متجر ثَمَن',
  }) : productService = productService ?? ProductService();

  ThamanDeviceMode? get mode => _mode;
  bool get isServerRunning => _lanServer?.isRunning ?? false;
  int? get serverPort => _lanServer?.port;
  bool get isEmployeeConnected => _wsClient?.isConnected ?? false;
  AppUser? get activeUser => _activeUser;
  LocalAuthService? get localAuthService => _authService;
  ProductRepository? get activeRepository => _mode == ThamanDeviceMode.adminHost
      ? _sqliteRepo
      : _mode == ThamanDeviceMode.employeeClient
      ? _lanRepo
      : null;

  Future<List<String>> localIPv4Addresses() async {
    final server = _lanServer;
    if (server == null) return const [];
    return server.localIPv4Addresses();
  }

  /// تهيئة وضع **صاحب المحل (Admin Host)**:
  /// 1. فتح SQLite أولاً.
  /// 2. تهيئة LocalAuthService وSqliteProductRepository.
  /// 3. تشغيل LanServerService مرة واحدة فقط (لا ينشئ خادماً ثانياً).
  Future<int> startAdminHost({
    DatabaseFactory? databaseFactoryOverride,
    String? dbPath,
    InternetAddress? bindAddress,
    int preferredPort = LanServerService.defaultPort,
    int? hashIterations,
    AppUser? adminUser,
  }) async {
    if (_disposed) {
      throw StateError('تم إغلاق ThamanLanRuntime بالفعل');
    }
    if (_mode == ThamanDeviceMode.employeeClient) {
      throw StateError('لا يمكن تشغيل خادم المحل في وضع الموظف');
    }
    if (_lanServer != null && _lanServer!.isRunning) {
      return _lanServer!.port!;
    }

    final db = LocalDatabaseService(
      factory: databaseFactoryOverride,
      dbPath: dbPath,
    );
    await db.ensureDefaultShop(shopId: shopId, storeName: storeName);

    final auth = LocalAuthService(
      databaseService: db,
      defaultShopId: shopId,
      hashIterations: hashIterations ?? 100000,
    );
    final repo = SqliteProductRepository(
      databaseService: db,
      shopId: shopId,
      actorUserId: adminUser?.id ?? 'u1',
      actorUserName: adminUser?.name ?? 'مدير المحل',
      actorCanManage: true,
    );

    final server = LanServerService(
      authService: auth,
      databaseService: db,
      onMutationCommitted: (eventType, eventShopId, payload) {
        if (eventShopId == shopId) {
          unawaited(refreshFromLocalDatabase());
        }
      },
    );
    final assignedPort = await server.start(
      address: bindAddress,
      preferredPort: preferredPort,
    );

    _mode = ThamanDeviceMode.adminHost;
    _databaseService = db;
    _authService = auth;
    _sqliteRepo = repo;
    _lanServer = server;
    _activeUser =
        adminUser ??
        AppUser(
          id: 'u1',
          shopId: shopId,
          name: 'مدير المحل',
          role: UserRole.manager,
        );

    await refreshFromLocalDatabase();
    return assignedPort;
  }

  /// مزامنة `ProductService` مع أحدث البيانات المحفوظة داخل SQLite (للمدير).
  Future<void> refreshFromLocalDatabase() async {
    final repo = _sqliteRepo;
    if (repo == null) return;
    final products = await repo.getAll();
    final history = await repo.getHistory();
    productService.replaceSessionSnapshot(
      shopId: shopId,
      products: products,
      history: history,
      activeUser: _activeUser,
      storeName: storeName,
    );
  }

  /// تسجيل دخول **الموظف (Employee Client)** إلى خادم صاحب المحل عبر REST،
  /// ثم تحميل المنتجات وبدء WebSocket للتحديث الفوري.
  /// لا ينشئ خادماً محلياً ولا يفتح قاعدة بيانات خادم.
  Future<AppUser> loginAsEmployee({
    required LanEndpointConfig endpoint,
    required String username,
    required String password,
    List<Duration> reconnectBackoff = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
    ],
  }) async {
    if (_disposed) {
      throw StateError('تم إغلاق ThamanLanRuntime بالفعل');
    }
    if (_mode == ThamanDeviceMode.adminHost) {
      throw StateError('لا يمكن التحول لوضع الموظف أثناء تشغيل خادم المدير');
    }

    await logoutEmployee();

    final httpClient = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    Map<String, dynamic> loginJson;
    try {
      final req = await httpClient
          .postUrl(endpoint.httpUri('/api/auth/login'))
          .timeout(const Duration(seconds: 10));
      final payload = utf8.encode(
        jsonEncode({
          'shop_id': shopId,
          'username': username.trim(),
          'password': password,
        }),
      );
      req.headers.contentType = ContentType.json;
      req.headers.contentLength = payload.length;
      req.add(payload);

      final res = await req.close().timeout(const Duration(seconds: 10));
      final raw = await utf8.decoder.bind(res).join();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw LanApiException(
          res.statusCode,
          (decoded['error'] as String?) ?? 'login_failed',
          (decoded['message'] as String?) ?? 'فشل تسجيل الدخول إلى خادم المحل.',
        );
      }
      loginJson = decoded;
    } finally {
      httpClient.close(force: true);
    }

    final token = (loginJson['token'] as String?) ?? '';
    final userMap = (loginJson['user'] as Map).cast<String, dynamic>();
    final userShopId = (userMap['shop_id'] as String?) ?? '';
    if (token.isEmpty || userShopId != shopId) {
      throw const LanApiException(
        403,
        'shop_mismatch',
        'رفض الاتصال: الحساب لا ينتمي إلى هذا المحل.',
      );
    }

    final role = (userMap['role'] as String?) == 'admin'
        ? UserRole.manager
        : UserRole.viewer;
    final user = AppUser(
      id: userMap['id'] as String,
      shopId: userShopId,
      name: userMap['full_name'] as String,
      role: role,
    );

    _mode = ThamanDeviceMode.employeeClient;
    _employeeEndpoint = endpoint;
    _employeeToken = token;
    _activeUser = user;

    final repo = LanProductRepository(
      endpoint: endpoint,
      tokenProvider: () => _employeeToken,
      expectedShopId: shopId,
    );
    _lanRepo = repo;

    final ws = WsRealtimeSyncService(
      endpoint: endpoint,
      tokenProvider: () => _employeeToken,
      reconnectBackoff: reconnectBackoff,
    );
    _wsClient = ws;

    await refreshFromLanServer();

    _subscriptions.addAll([
      ws.onProductUpdated.listen(productService.applyRemoteProductUpsert),
      ws.onPriceChanged.listen(productService.applyRemotePriceChange),
      ws.onEvent.listen((event) {
        if (event['type'] == 'product_deleted') {
          final data = event['data'];
          if (data is Map<String, dynamic> && data['id'] is String) {
            productService.applyRemoteProductDelete(
              data['id'] as String,
              shopId: shopId,
            );
          }
        }
      }),
      ws.onResyncNeeded.listen((_) => unawaited(refreshFromLanServer())),
      ws.onSessionRevoked.listen((_) => unawaited(logoutEmployee())),
    ]);

    await ws.connect(shopId: shopId);
    return user;
  }

  /// تحديث لقطة المنتجات والسجل في وضع الموظف من REST API.
  Future<void> refreshFromLanServer() async {
    final repo = _lanRepo;
    if (repo == null) return;
    final products = await repo.getAll();
    final history = await repo.getHistory();
    productService.replaceSessionSnapshot(
      shopId: shopId,
      products: products,
      history: history,
      activeUser: _activeUser,
      storeName: storeName,
    );
  }

  /// تسجيل خروج الموظف وإيقاف WebSocket ومسح رمز الجلسة من الذاكرة.
  Future<void> logoutEmployee() async {
    final token = _employeeToken;
    final endpoint = _employeeEndpoint;
    _employeeToken = null;
    _activeUser = null;

    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();

    final ws = _wsClient;
    _wsClient = null;
    await ws?.dispose();
    _lanRepo = null;

    if (token != null && endpoint != null) {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      try {
        final req = await client
            .postUrl(endpoint.httpUri('/api/auth/logout'))
            .timeout(const Duration(seconds: 3));
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        final res = await req.close().timeout(const Duration(seconds: 3));
        await res.drain<void>();
      } catch (_) {
        // الخادم قد يكون غير متاح أثناء الخروج؛ تم إلغاء التوكن محلياً.
      } finally {
        client.close(force: true);
      }
    }
  }

  /// إيقاف الخادم/الاتصالات وإغلاق قاعدة البيانات وتنظيف جميع الموارد بأمان.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await logoutEmployee();
    final server = _lanServer;
    _lanServer = null;
    await server?.stop();
    final db = _databaseService;
    _databaseService = null;
    await db?.close();
    _authService = null;
    _sqliteRepo = null;
  }
}
