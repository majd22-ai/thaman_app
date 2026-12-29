import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../models/product.dart';
import '../../models/session_models.dart';
import '../../repositories/sqlite_product_repository.dart';
import '../auth/local_auth_service.dart';
import '../database/local_database_service.dart';
import '../security/login_rate_limiter.dart';
import 'lan_websocket_hub.dart';

/// دالة إشعار تُستدعى فقط بعد نجاح عملية الكتابة داخل معاملة SQLite.
/// مخصّصة لربط بث WebSocket لاحقاً دون تعديل مسارات REST.
typedef MutationCommittedCallback = void Function(
  String eventType,
  String shopId,
  Map<String, Object?> payload,
);

/// خادم HTTP محلي لتطبيق ثَمَن باستخدام `dart:io` المدمج فقط.
/// يقدّم `GET /api/health` والمصادقة المحلية وREST API للمنتجات والأسعار والتاريخ.
class LanServerService {
  static const int defaultPort = 8080;
  static const int protocolVersion = 1;
  static const String appIdentifier = 'thaman';

  final LocalAuthService? authService;
  final LocalDatabaseService? databaseService;
  final LoginRateLimiter rateLimiter;
  final Duration sessionTtl;
  final MutationCommittedCallback? onMutationCommitted;
  final Duration wsAuthTimeout;
  final Duration wsPingInterval;

  LanWebSocketHub? _wsHub;

  LanServerService({
    this.authService,
    this.databaseService,
    LoginRateLimiter? rateLimiter,
    this.sessionTtl = const Duration(hours: 24),
    this.onMutationCommitted,
    this.wsAuthTimeout = LanWebSocketHub.defaultAuthTimeout,
    this.wsPingInterval = LanWebSocketHub.defaultPingInterval,
  }) : rateLimiter = rateLimiter ?? LoginRateLimiter() {
    if (authService != null) {
      _wsHub = LanWebSocketHub(
        authService: authService!,
        authTimeout: wsAuthTimeout,
        pingInterval: wsPingInterval,
      );
    }
  }

  int get connectedClientsCount => _wsHub?.connectedClientsCount ?? 0;

  void broadcastEvent({
    required String shopId,
    required String eventType,
    required Map<String, Object?> data,
  }) {
    _wsHub?.broadcast(shopId: shopId, eventType: eventType, data: data);
  }

  Future<void> disconnectUserSockets(String userId) async {
    await _wsHub?.disconnectUser(userId);
  }

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;

  bool get isRunning => _server != null;
  int? get port => _server?.port;

  /// تشغيل الخادم على [address] (افتراضياً `InternetAddress.anyIPv4`).
  /// عند تمرير منفذ `0` يختار النظام منفذاً متاحاً تلقائياً.
  /// وعند انشغال المنفذ المطلوب (> 0) يحاول منافذ بديلة حتى [maxFallbackAttempts].
  Future<int> start({
    InternetAddress? address,
    int preferredPort = defaultPort,
    int maxFallbackAttempts = 10,
  }) async {
    if (_server != null) return _server!.port;
    if (preferredPort < 0 || preferredPort > 65535) {
      throw ArgumentError.value(preferredPort, 'preferredPort', 'منفذ غير صالح');
    }

    final bindAddress = address ?? InternetAddress.anyIPv4;
    final attempts = preferredPort == 0 ? 1 : (maxFallbackAttempts + 1);
    SocketException? lastError;

    for (var i = 0; i < attempts; i++) {
      final candidate = preferredPort == 0 ? 0 : preferredPort + i;
      if (candidate > 65535) break;
      try {
        final server = await HttpServer.bind(bindAddress, candidate);
        _server = server;
        _subscription = server.listen(
          _handleRequest,
          onError: (_) {},
          cancelOnError: false,
        );
        return server.port;
      } on SocketException catch (e) {
        lastError = e;
      }
    }

    throw SocketException(
      'تعذر تشغيل الخادم المحلي على المنفذ $preferredPort أو المنافذ البديلة',
      osError: lastError?.osError,
    );
  }

  /// إيقاف الخادم وإغلاق جميع الاتصالات بأمان.
  Future<void> stop() async {
    final sub = _subscription;
    final server = _server;
    _subscription = null;
    _server = null;
    await _wsHub?.closeAll();
    await sub?.cancel();
    if (server != null) {
      await server.close(force: true);
    }
  }

  /// جلب عناوين IPv4 المحلية المتاحة على الجهاز (دون `127.0.0.1`).
  Future<List<String>> localIPv4Addresses() async {
    final addresses = <String>[];
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback && !addresses.contains(addr.address)) {
          addresses.add(addr.address);
        }
      }
    }
    return addresses;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (path == '/api/health') {
        if (request.method != 'GET') {
          await _sendJson(
            request.response,
            HttpStatus.methodNotAllowed,
            {'error': 'method_not_allowed'},
          );
          return;
        }
        await _sendJson(request.response, HttpStatus.ok, {
          'status': 'ok',
          'app': appIdentifier,
          'protocol_version': protocolVersion,
        });
        return;
      }

      if (path == '/ws') {
        final hub = _wsHub;
        if (hub == null) {
          await _sendJson(
            request.response,
            HttpStatus.serviceUnavailable,
            {'error': 'ws_unavailable'},
          );
          return;
        }
        await hub.handleUpgrade(request);
        return;
      }

      if (path == '/api/auth/login') {
        await _handleLogin(request);
        return;
      }
      if (path == '/api/auth/logout') {
        await _handleLogout(request);
        return;
      }
      if (path == '/api/auth/me') {
        await _handleMe(request);
        return;
      }

      if (path == '/api/products' || path.startsWith('/api/products/')) {
        await _handleProductsRoutes(request, path);
        return;
      }
      if (path == '/api/history') {
        await _handleHistory(request);
        return;
      }
      if (path == '/api/units') {
        await _handleUnits(request);
        return;
      }
      if (path == '/api/settings') {
        await _handleSettings(request);
        return;
      }

      await _sendJson(
        request.response,
        HttpStatus.notFound,
        {'error': 'not_found'},
      );
    } on LocalAuthException catch (e) {
      await _sendJson(
        request.response,
        e.statusCode,
        {'error': e.code, 'message': e.message},
      );
    } on StateError catch (e) {
      await _sendJson(
        request.response,
        HttpStatus.forbidden,
        {'error': 'forbidden', 'message': e.message},
      );
    } on ArgumentError catch (e) {
      await _sendJson(
        request.response,
        HttpStatus.badRequest,
        {'error': 'bad_request', 'message': '${e.message}'},
      );
    } catch (_) {
      try {
        await _sendJson(
          request.response,
          HttpStatus.internalServerError,
          {'error': 'internal_server_error'},
        );
      } catch (_) {
        // تم إغلاق الاستجابة بالفعل من جهة العميل.
      }
    }
  }

  Future<void> _handleLogin(HttpRequest request) async {
    if (request.method != 'POST') {
      await _sendJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }
    final auth = _requireAuthService();
    final body = await _readJsonObject(request);
    final username = (body['username'] as String?) ?? '';
    final password = (body['password'] as String?) ?? '';
    final shopId = body['shop_id'] as String?;
    final ip = request.connectionInfo?.remoteAddress.address ?? 'unknown';

    final lockout = rateLimiter.remainingLockout(ip: ip, username: username);
    if (lockout != null) {
      await _sendJson(
        request.response,
        HttpStatus.tooManyRequests,
        {
          'error': 'too_many_requests',
          'message': 'محاولات كثيرة. انتظر قليلاً ثم حاول مجدداً.',
          'retry_after_seconds': lockout.inSeconds.clamp(1, 3600),
        },
      );
      return;
    }

    try {
      // نتجاهل أي حقل `role` يرسله العميل؛ الدور وshop_id يُستخرجان من SQLite.
      final session = await auth.login(
        shopId: shopId,
        username: username,
        password: password,
        sessionTtl: sessionTtl,
      );
      rateLimiter.recordSuccess(ip: ip, username: username);
      await _sendJson(
        request.response,
        HttpStatus.ok,
        session.toPublicJson(includeToken: true),
      );
    } on LocalAuthException catch (e) {
      if (e.statusCode == HttpStatus.unauthorized) {
        rateLimiter.recordFailure(ip: ip, username: username);
      }
      rethrow;
    }
  }

  Future<void> _handleLogout(HttpRequest request) async {
    if (request.method != 'POST') {
      await _sendJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }
    final auth = _requireAuthService();
    final token = _extractBearerToken(request);
    await auth.validateSession(token);
    await _wsHub?.disconnectSessionByToken(token);
    await auth.logout(token);
    await _sendJson(request.response, HttpStatus.ok, {'status': 'logged_out'});
  }

  Future<void> _handleMe(HttpRequest request) async {
    if (request.method != 'GET') {
      await _sendJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }
    final auth = _requireAuthService();
    final token = _extractBearerToken(request);
    final session = await auth.validateSession(token);
    await _sendJson(request.response, HttpStatus.ok, session.toPublicJson());
  }

  Future<LocalSession> _authenticate(HttpRequest request) async {
    final auth = _requireAuthService();
    final token = _extractBearerToken(request);
    return auth.validateSession(token);
  }

  SqliteProductRepository _repoFor(LocalSession session) {
    final db = databaseService;
    if (db == null) {
      throw const LocalAuthException(
        HttpStatus.serviceUnavailable,
        'database_unavailable',
        'قاعدة البيانات المحلية غير مفعلة على هذا الخادم',
      );
    }
    return SqliteProductRepository(
      databaseService: db,
      shopId: session.user.shopId,
      actorUserId: session.user.id,
      actorUserName: session.user.fullName,
      actorCanManage: session.user.isAdmin,
    );
  }

  void _requireAdmin(LocalSession session) {
    if (!session.user.isAdmin) {
      throw const LocalAuthException(
        HttpStatus.forbidden,
        'forbidden',
        'هذه العملية متاحة لصاحب المحل (Admin) فقط',
      );
    }
  }

  Future<void> _handleProductsRoutes(HttpRequest request, String path) async {
    final session = await _authenticate(request);
    final repo = _repoFor(session);

    // GET /api/products/search?q=...
    if (path == '/api/products/search') {
      if (request.method != 'GET') {
        await _sendJson(
          request.response,
          HttpStatus.methodNotAllowed,
          {'error': 'method_not_allowed'},
        );
        return;
      }
      final q = request.uri.queryParameters['q'] ?? '';
      final items = await repo.search(q);
      await _sendJson(request.response, HttpStatus.ok, {
        'items': items.map(_productToJson).toList(),
      });
      return;
    }

    // GET / POST /api/products
    if (path == '/api/products') {
      if (request.method == 'GET') {
        final items = await repo.getAll();
        await _sendJson(request.response, HttpStatus.ok, {
          'items': items.map(_productToJson).toList(),
        });
        return;
      }
      if (request.method == 'POST') {
        _requireAdmin(session);
        final body = await _readJsonObject(request);
        final product = _productFromJson(body, shopId: session.user.shopId);
        await repo.add(product);
        final payload = _productToJson(product);
        _emitMutation('product_added', session.user.shopId, payload);
        await _sendJson(request.response, HttpStatus.created, payload);
        return;
      }
      await _sendJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }

    // /api/products/:id or /api/products/:id/pricing
    final rest = path.substring('/api/products/'.length);
    final segments = rest.split('/');
    if (segments.isEmpty || segments.first.isEmpty) {
      await _sendJson(
        request.response,
        HttpStatus.notFound,
        {'error': 'not_found'},
      );
      return;
    }
    final productId = Uri.decodeComponent(segments.first);

    if (segments.length == 2 && segments[1] == 'pricing') {
      if (request.method != 'POST') {
        await _sendJson(
          request.response,
          HttpStatus.methodNotAllowed,
          {'error': 'method_not_allowed'},
        );
        return;
      }
      _requireAdmin(session);
      final body = await _readJsonObject(request);
      final purchaseMethod = _parsePurchaseMethod(body['purchase_method']);
      final profitMethod = _parseProfitMethod(body['profit_method']);
      final change = await repo.updateProductPricing(
        id: productId,
        purchaseMethod: purchaseMethod,
        quantity: _requireDouble(body, 'quantity'),
        totalPurchaseAmount: _requireDouble(body, 'total_purchase_amount'),
        profitMethod: profitMethod,
        profitValue: _requireDouble(body, 'profit_value'),
        sell: _requireDouble(body, 'sell'),
        wholesale: (body['wholesale'] as num?)?.toDouble(),
      );
      final payload = _historyToJson(change);
      _emitMutation('price_updated', session.user.shopId, payload);
      await _sendJson(request.response, HttpStatus.ok, payload);
      return;
    }

    if (segments.length != 1) {
      await _sendJson(
        request.response,
        HttpStatus.notFound,
        {'error': 'not_found'},
      );
      return;
    }

    if (request.method == 'GET') {
      final product = await repo.getById(productId);
      if (product == null) {
        await _sendJson(
          request.response,
          HttpStatus.notFound,
          {'error': 'not_found'},
        );
        return;
      }
      await _sendJson(request.response, HttpStatus.ok, _productToJson(product));
      return;
    }

    if (request.method == 'PUT') {
      _requireAdmin(session);
      final body = await _readJsonObject(request);
      final product = _productFromJson(
        body,
        shopId: session.user.shopId,
        forcedId: productId,
      );
      await repo.updateProduct(product);
      final updated = (await repo.getById(productId))!;
      final payload = _productToJson(updated);
      _emitMutation('product_updated', session.user.shopId, payload);
      await _sendJson(request.response, HttpStatus.ok, payload);
      return;
    }

    if (request.method == 'DELETE') {
      _requireAdmin(session);
      await repo.delete(productId);
      _emitMutation('product_deleted', session.user.shopId, {'id': productId});
      await _sendJson(request.response, HttpStatus.ok, {'deleted': productId});
      return;
    }

    await _sendJson(
      request.response,
      HttpStatus.methodNotAllowed,
      {'error': 'method_not_allowed'},
    );
  }

  Future<void> _handleHistory(HttpRequest request) async {
    if (request.method != 'GET') {
      await _sendJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }
    final session = await _authenticate(request);
    final repo = _repoFor(session);
    final params = request.uri.queryParameters;
    final from = params['from'] == null ? null : DateTime.tryParse(params['from']!);
    final to = params['to'] == null ? null : DateTime.tryParse(params['to']!);
    final items = await repo.getHistory(
      query: params['q'] ?? '',
      productId: params['product_id'],
      from: from,
      to: to,
    );
    await _sendJson(request.response, HttpStatus.ok, {
      'items': items.map(_historyToJson).toList(),
    });
  }

  Future<void> _handleUnits(HttpRequest request) async {
    if (request.method != 'GET') {
      await _sendJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }
    final session = await _authenticate(request);
    final dbService = databaseService;
    if (dbService == null) {
      throw const LocalAuthException(
        HttpStatus.serviceUnavailable,
        'database_unavailable',
        'قاعدة البيانات المحلية غير مفعلة على هذا الخادم',
      );
    }
    final db = await dbService.database;
    final rows = await db.query(
      'units',
      where: 'shop_id = ?',
      whereArgs: [session.user.shopId],
      orderBy: 'name ASC',
    );
    await _sendJson(request.response, HttpStatus.ok, {'items': rows});
  }

  Future<void> _handleSettings(HttpRequest request) async {
    if (request.method != 'GET') {
      await _sendJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }
    final session = await _authenticate(request);
    final dbService = databaseService;
    if (dbService == null) {
      throw const LocalAuthException(
        HttpStatus.serviceUnavailable,
        'database_unavailable',
        'قاعدة البيانات المحلية غير مفعلة على هذا الخادم',
      );
    }
    final db = await dbService.database;
    final rows = await db.query(
      'shops',
      where: 'id = ?',
      whereArgs: [session.user.shopId],
      limit: 1,
    );
    if (rows.isEmpty) {
      await _sendJson(
        request.response,
        HttpStatus.notFound,
        {'error': 'not_found'},
      );
      return;
    }
    final row = rows.first;
    await _sendJson(request.response, HttpStatus.ok, {
      'shop_id': row['id'],
      'store_name': row['name'],
      'currency': row['currency'],
      'wholesale_enabled': (row['wholesale_enabled'] as int) == 1,
      'confirm_exit': (row['confirm_exit'] as int) == 1,
      'profit_method': row['profit_method'],
      'profit_value': row['profit_value'],
    });
  }

  Product _productFromJson(
    Map<String, dynamic> body, {
    required String shopId,
    String? forcedId,
  }) {
    final id = forcedId ?? (body['id'] as String?) ?? '';
    final name = (body['name'] as String?) ?? '';
    final unit = (body['unit'] as String?) ?? '';
    if (id.trim().isEmpty || name.trim().isEmpty || unit.trim().isEmpty) {
      throw ArgumentError('المعرف والاسم والوحدة مطلوبة');
    }
    final buy = _requireDouble(body, 'buy');
    final unitsPerPack = (body['units_per_pack'] as num?)?.toDouble() ?? 1;
    final unitCost = (body['unit_cost'] as num?)?.toDouble() ?? buy;
    final sell = _requireDouble(body, 'sell');
    final wholesale = (body['wholesale'] as num?)?.toDouble() ?? sell;
    return Product(
      id: id.trim(),
      shopId: shopId,
      name: name.trim(),
      category: (body['category'] as String?) ?? '',
      type: (body['product_type'] as String?) ?? '',
      unit: unit.trim(),
      unitsPerPack: unitsPerPack,
      buy: buy,
      unitCost: unitCost,
      sell: sell,
      wholesale: wholesale,
      profitPercent: (body['profit_percent'] as num?)?.toDouble(),
    );
  }

  double _requireDouble(Map<String, dynamic> body, String key) {
    final value = body[key];
    if (value is num) return value.toDouble();
    throw ArgumentError('الحقل $key مطلوب ويجب أن يكون رقماً');
  }

  PurchaseMethod _parsePurchaseMethod(Object? value) => switch (value) {
    'pack' => PurchaseMethod.pack,
    'piece' => PurchaseMethod.piece,
    _ => throw ArgumentError('طريقة الشراء يجب أن تكون pack أو piece'),
  };

  ProfitMethod _parseProfitMethod(Object? value) => switch (value) {
    'fixed' => ProfitMethod.fixed,
    'cost_percent' => ProfitMethod.costPercent,
    'sale_percent' => ProfitMethod.salePercent,
    _ => throw ArgumentError(
      'طريقة الربح يجب أن تكون fixed أو cost_percent أو sale_percent',
    ),
  };

  Map<String, Object?> _productToJson(Product p) => {
    'id': p.id,
    'shop_id': p.shopId,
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
    'updated_at': p.updatedAt?.toIso8601String(),
  };

  Map<String, Object?> _historyToJson(PriceChange h) => {
    'id': h.id,
    'shop_id': h.shopId,
    'product_id': h.after.id,
    'product_name_before': h.before.name,
    'product_name_after': h.after.name,
    'currency': h.currency,
    'user_id': h.userId,
    'user_name': h.userName,
    'purchase_method': h.purchaseMethod == null
        ? null
        : (h.purchaseMethod == PurchaseMethod.pack ? 'pack' : 'piece'),
    'purchased_qty': h.purchasedQty,
    'units_per_pack': h.unitsPerPack,
    'total_purchase_amount': h.totalPurchaseAmount,
    'old_buy': h.before.buy,
    'new_buy': h.after.buy,
    'old_unit_cost': h.before.unitCost,
    'new_unit_cost': h.after.unitCost,
    'old_sell': h.before.sell,
    'new_sell': h.after.sell,
    'old_wholesale': h.before.wholesale,
    'new_wholesale': h.after.wholesale,
    'profit_method': h.profitMethod == null
        ? null
        : switch (h.profitMethod!) {
            ProfitMethod.fixed => 'fixed',
            ProfitMethod.costPercent => 'cost_percent',
            ProfitMethod.salePercent => 'sale_percent',
          },
    'profit_percent': h.profitPercent,
    'old_unit': h.before.unit,
    'new_unit': h.after.unit,
    'at': h.at.toIso8601String(),
  };

  void _emitMutation(
    String eventType,
    String shopId,
    Map<String, Object?> payload,
  ) {
    _wsHub?.broadcast(shopId: shopId, eventType: eventType, data: payload);
    onMutationCommitted?.call(eventType, shopId, payload);
  }

  LocalAuthService _requireAuthService() {
    final auth = authService;
    if (auth == null) {
      throw const LocalAuthException(
        HttpStatus.serviceUnavailable,
        'auth_unavailable',
        'خدمة المصادقة غير مفعلة على هذا الخادم',
      );
    }
    return auth;
  }

  String _extractBearerToken(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    const prefix = 'Bearer ';
    if (!header.startsWith(prefix)) {
      throw const LocalAuthException(
        HttpStatus.unauthorized,
        'missing_token',
        'رمز الجلسة مفقود',
      );
    }
    final token = header.substring(prefix.length).trim();
    if (token.isEmpty) {
      throw const LocalAuthException(
        HttpStatus.unauthorized,
        'missing_token',
        'رمز الجلسة مفقود',
      );
    }
    return token;
  }

  Future<Map<String, dynamic>> _readJsonObject(HttpRequest request) async {
    try {
      final raw = await utf8.decoder.bind(request).join();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    throw const LocalAuthException(
      HttpStatus.badRequest,
      'invalid_json',
      'صيغة JSON غير صالحة',
    );
  }

  Future<void> _sendJson(
    HttpResponse response,
    int statusCode,
    Map<String, Object?> payload,
  ) async {
    final body = utf8.encode(jsonEncode(payload));
    response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.json
      ..headers.contentLength = body.length
      ..add(body);
    await response.close();
  }
}
