import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../models/product.dart';
import '../../models/session_models.dart';
import '../../repositories/lan_endpoint_config.dart';
import 'realtime_sync_service.dart';

/// تنفيذ [RealtimeSyncService] عبر WebSocket محلي (`/ws`).
/// - يرسل التوكن في أول رسالة مصادقة فقط (دون Query String).
/// - يتابع `sequence` ويكتشف الفجوات لإبلاغ طبقة المزامنة بطلب REST لاحق.
/// - يعيد الاتصال تلقائياً بتأخير تصاعدي وحد أقصى عند انقطاع الشبكة.
/// - يتوقف فوراً عند `session_revoked` أو `disconnect()`.
/// - يتحقق من `shop_id` لكل حدث ويتجاهل أي حدث لمحل آخر.
class WsRealtimeSyncService implements RealtimeSyncService {
  LanEndpointConfig _endpoint;
  final String? Function() tokenProvider;
  final List<Duration> reconnectBackoff;
  final void Function(int expectedSequence, int receivedSequence)? onGapDetected;

  final StreamController<Product> _productUpdates =
      StreamController<Product>.broadcast();
  final StreamController<PriceChange> _priceChanges =
      StreamController<PriceChange>.broadcast();
  final StreamController<Map<String, dynamic>> _rawEvents =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _sessionRevoked =
      StreamController<String>.broadcast();
  final StreamController<int> _resyncNeeded =
      StreamController<int>.broadcast();

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  String? _expectedShopId;
  bool _shouldReconnect = false;
  bool _connected = false;
  bool _disposed = false;
  int _reconnectAttempt = 0;
  int _lastSequence = 0;

  WsRealtimeSyncService({
    required LanEndpointConfig endpoint,
    required this.tokenProvider,
    this.reconnectBackoff = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
    ],
    this.onGapDetected,
  }) : _endpoint = endpoint;

  LanEndpointConfig get endpoint => _endpoint;
  int get lastSequence => _lastSequence;

  @override
  Stream<Product> get onProductUpdated => _productUpdates.stream;

  @override
  Stream<PriceChange> get onPriceChanged => _priceChanges.stream;

  Stream<Map<String, dynamic>> get onEvent => _rawEvents.stream;
  Stream<String> get onSessionRevoked => _sessionRevoked.stream;

  /// يُبث رقم `lastSequence` عند اكتشاف فجوة، ليتولى المستدعي مزامنة REST.
  Stream<int> get onResyncNeeded => _resyncNeeded.stream;

  @override
  bool get isConnected => _connected;

  void updateEndpoint(LanEndpointConfig next) {
    _endpoint = next;
  }

  @override
  Future<void> connect({required String shopId}) async {
    if (_disposed) return;
    _expectedShopId = shopId;
    _shouldReconnect = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _openSocket();
  }

  Future<void> _openSocket() async {
    if (_disposed || !_shouldReconnect) return;
    final token = tokenProvider()?.trim();
    if (token == null || token.isEmpty) {
      _shouldReconnect = false;
      return;
    }

    await _closeSocketOnly();
    try {
      final socket = await WebSocket.connect(_endpoint.wsUri.toString());
      if (_disposed || !_shouldReconnect) {
        await socket.close();
        return;
      }
      _socket = socket;
      _subscription = socket.listen(
        _handleMessage,
        onDone: _handleClosed,
        onError: (_) => _handleClosed(),
        cancelOnError: true,
      );
      // المصادقة بأول رسالة فقط دون تمرير التوكن في Query String.
      socket.add(jsonEncode({'type': 'auth', 'token': token}));
    } catch (_) {
      _handleClosed();
    }
  }

  void _handleMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      msg = decoded;
    } catch (_) {
      return;
    }

    final type = msg['type'] as String?;
    if (type == 'auth_ok') {
      final shopId = msg['shop_id'] as String?;
      if (shopId != _expectedShopId) {
        _shouldReconnect = false;
        _connected = false;
        _safeEmit(_sessionRevoked, 'shop_mismatch');
        unawaited(_closeSocketOnly());
        return;
      }
      _connected = true;
      _reconnectAttempt = 0;
      final serverSeq = (msg['sequence'] as num?)?.toInt() ?? 0;
      if (_lastSequence == 0) {
        _lastSequence = serverSeq;
      } else if (serverSeq > _lastSequence) {
        // حدثت تحديثات أثناء الانقطاع؛ بلّغ المستدعي لطلب مزامنة REST.
        onGapDetected?.call(_lastSequence + 1, serverSeq);
        _safeEmit(_resyncNeeded, _lastSequence);
        _lastSequence = serverSeq;
      }
      return;
    }

    if (type == 'auth_error' || type == 'session_revoked') {
      _shouldReconnect = false;
      _connected = false;
      final reason = (msg['error'] ?? msg['reason'] ?? 'session_revoked')
          .toString();
      _safeEmit(_sessionRevoked, reason);
      unawaited(_closeSocketOnly());
      return;
    }

    if (type == 'ping' || type == 'pong') {
      if (type == 'ping') {
        try {
          _socket?.add(jsonEncode({'type': 'pong'}));
        } catch (_) {}
      }
      return;
    }

    // التحقق من عزل المحل لكل حدث وارد.
    final eventShopId = msg['shop_id'] as String?;
    if (eventShopId == null || eventShopId != _expectedShopId) return;

    final seq = (msg['sequence'] as num?)?.toInt();
    if (seq != null) {
      if (seq <= _lastSequence) return; // تجاهل الحدث المكرر أو القديم
      if (_lastSequence > 0 && seq > _lastSequence + 1) {
        onGapDetected?.call(_lastSequence + 1, seq);
        _safeEmit(_resyncNeeded, _lastSequence);
      }
      _lastSequence = seq;
    }

    _safeEmit(_rawEvents, msg);
    final data = msg['data'];
    if (data is! Map<String, dynamic>) return;

    if (type == 'price_updated') {
      final change = _priceChangeFromData(data);
      if (change != null) _safeEmit(_priceChanges, change);
    } else if (type == 'product_added' || type == 'product_updated') {
      final product = _productFromData(data);
      if (product != null) _safeEmit(_productUpdates, product);
    }
  }

  void _handleClosed() {
    _connected = false;
    unawaited(_closeSocketOnly());
    if (_disposed || !_shouldReconnect || reconnectBackoff.isEmpty) return;

    final idx = _reconnectAttempt.clamp(0, reconnectBackoff.length - 1);
    final delay = reconnectBackoff[idx];
    _reconnectAttempt++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (_shouldReconnect && !_disposed) {
        unawaited(_openSocket());
      }
    });
  }

  Future<void> _closeSocketOnly() async {
    final sub = _subscription;
    final socket = _socket;
    _subscription = null;
    _socket = null;
    await sub?.cancel();
    if (socket != null) {
      try {
        await socket.close();
      } catch (_) {}
    }
  }

  @override
  Future<void> disconnect() async {
    _shouldReconnect = false;
    _connected = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _closeSocketOnly();
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _productUpdates.close();
    await _priceChanges.close();
    await _rawEvents.close();
    await _sessionRevoked.close();
    await _resyncNeeded.close();
  }

  void _safeEmit<T>(StreamController<T> controller, T event) {
    if (!controller.isClosed) controller.add(event);
  }

  Product? _productFromData(Map<String, dynamic> row) {
    final shopId = row['shop_id'] as String?;
    if (shopId != _expectedShopId) return null;
    try {
      return Product(
        id: row['id'] as String,
        shopId: shopId!,
        name: row['name'] as String,
        category: (row['category'] as String?) ?? '',
        type: (row['product_type'] as String?) ?? '',
        unit: row['unit'] as String,
        unitsPerPack: (row['units_per_pack'] as num?)?.toDouble() ?? 1,
        buy: (row['buy'] as num).toDouble(),
        unitCost: (row['unit_cost'] as num?)?.toDouble(),
        sell: (row['sell'] as num).toDouble(),
        wholesale: (row['wholesale'] as num?)?.toDouble(),
        profitPercent: (row['profit_percent'] as num?)?.toDouble(),
        icon: Icons.inventory_2_outlined,
        updatedAt: row['updated_at'] == null
            ? null
            : DateTime.tryParse(row['updated_at'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  PriceChange? _priceChangeFromData(Map<String, dynamic> row) {
    final shopId = row['shop_id'] as String?;
    if (shopId != _expectedShopId) return null;
    try {
      final productId = (row['product_id'] as String?) ?? '';
      return PriceChange(
        id: row['id'] as String,
        shopId: shopId!,
        userId: (row['user_id'] as String?) ?? '',
        userName: (row['user_name'] as String?) ?? '',
        currency: (row['currency'] as String?) ?? 'ر.ي',
        before: Product(
          id: productId,
          shopId: shopId,
          name: (row['product_name_before'] as String?) ?? '',
          unit: (row['old_unit'] as String?) ?? '',
          buy: (row['old_buy'] as num).toDouble(),
          unitCost: (row['old_unit_cost'] as num).toDouble(),
          sell: (row['old_sell'] as num).toDouble(),
          wholesale: (row['old_wholesale'] as num).toDouble(),
        ),
        after: Product(
          id: productId,
          shopId: shopId,
          name: (row['product_name_after'] as String?) ?? '',
          unit: (row['new_unit'] as String?) ?? '',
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
    } catch (_) {
      return null;
    }
  }
}
