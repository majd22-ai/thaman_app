import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../auth/local_auth_service.dart';
import '../security/password_hasher.dart';

class _ConnectedClient {
  final WebSocket socket;
  final String tokenHash;
  final String userId;
  final String shopId;
  final String role;
  StreamSubscription<dynamic>? subscription;

  _ConnectedClient({
    required this.socket,
    required this.tokenHash,
    required this.userId,
    required this.shopId,
    required this.role,
  });
}

/// مركز بث WebSocket آمن على الشبكة المحلية (LAN).
/// - يرفض أي `token` داخل Query String.
/// - يعتمد المصادقة عبر أول رسالة JSON (`{"type":"auth","token":"..."}`).
/// - يعزل البث بالكامل حسب `shop_id` المستخرج من SQLite.
/// - الخادم وحده من يبث الأحداث؛ أي حدث مزيف من العميل يُتجاهل.
class LanWebSocketHub {
  static const Duration defaultAuthTimeout = Duration(seconds: 5);
  static const Duration defaultPingInterval = Duration(seconds: 25);

  static const Set<String> allowedEventTypes = {
    'price_updated',
    'product_added',
    'product_updated',
    'product_deleted',
    'settings_updated',
    'unit_updated',
    'session_revoked',
  };

  final LocalAuthService authService;
  final Duration authTimeout;
  final Duration pingInterval;

  final List<_ConnectedClient> _clients = [];
  final Map<String, int> _shopSequence = {};
  Timer? _heartbeatTimer;

  LanWebSocketHub({
    required this.authService,
    this.authTimeout = defaultAuthTimeout,
    this.pingInterval = defaultPingInterval,
  });

  int get connectedClientsCount => _clients.length;

  int currentSequence(String shopId) => _shopSequence[shopId] ?? 0;

  void _ensureHeartbeat() {
    if (_heartbeatTimer != null) return;
    _heartbeatTimer = Timer.periodic(pingInterval, (_) {
      for (final client in List<_ConnectedClient>.from(_clients)) {
        _safeSend(client.socket, {
          'type': 'ping',
          'sent_at': DateTime.now().toIso8601String(),
        });
      }
    });
  }

  /// معالجة ترقية اتصال `GET /ws` مع رفض تمرير التوكن في Query String.
  Future<void> handleUpgrade(HttpRequest request) async {
    if (request.uri.queryParameters.containsKey('token')) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'error': 'token_in_query_forbidden',
            'message': 'ممنوع إرسال رمز الجلسة في الرابط؛ أرسله في رسالة المصادقة الأولى.',
          }),
        );
      await request.response.close();
      return;
    }

    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response
        ..statusCode = HttpStatus.upgradeRequired
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'error': 'upgrade_required'}));
      await request.response.close();
      return;
    }

    final socket = await WebSocketTransformer.upgrade(request);
    socket.pingInterval = pingInterval;
    _awaitAuthentication(socket);
  }

  void _awaitAuthentication(WebSocket socket) {
    _ConnectedClient? client;
    var closed = false;
    StreamSubscription<dynamic>? sub;

    final timer = Timer(authTimeout, () async {
      if (client == null && !closed) {
        closed = true;
        await sub?.cancel();
        _safeSend(socket, {'type': 'auth_error', 'error': 'auth_timeout'});
        await _safeClose(socket, WebSocketStatus.policyViolation, 'auth_timeout');
      }
    });

    sub = socket.listen(
      (raw) async {
        if (closed) return;
        final active = client;
        if (active != null) {
          _handleAuthenticatedMessage(active, raw);
          return;
        }

        final msg = _parseJson(raw);
        if (msg == null || msg['type'] != 'auth' || msg['token'] is! String) {
          closed = true;
          timer.cancel();
          await sub?.cancel();
          _safeSend(socket, {'type': 'auth_error', 'error': 'auth_required'});
          await _safeClose(socket, WebSocketStatus.policyViolation, 'auth_required');
          return;
        }

        final token = (msg['token'] as String).trim();
        try {
          final session = await authService.validateSession(token);
          if (closed) return;
          timer.cancel();

          final created = _ConnectedClient(
            socket: socket,
            tokenHash: PasswordHasher.hashToken(token),
            userId: session.user.id,
            shopId: session.user.shopId,
            role: session.user.role,
          )..subscription = sub;
          client = created;
          _clients.add(created);
          _ensureHeartbeat();

          _safeSend(socket, {
            'type': 'auth_ok',
            'shop_id': created.shopId,
            'user_id': created.userId,
            'role': created.role,
            'sequence': currentSequence(created.shopId),
          });
        } on LocalAuthException catch (e) {
          closed = true;
          timer.cancel();
          await sub?.cancel();
          _safeSend(socket, {
            'type': 'auth_error',
            'error': e.code,
            'message': e.message,
          });
          await _safeClose(socket, WebSocketStatus.policyViolation, e.code);
        } catch (_) {
          closed = true;
          timer.cancel();
          await sub?.cancel();
          _safeSend(socket, {'type': 'auth_error', 'error': 'auth_failed'});
          await _safeClose(socket, WebSocketStatus.policyViolation, 'auth_failed');
        }
      },
      onDone: () {
        closed = true;
        timer.cancel();
        if (client != null) _removeClient(client!);
      },
      onError: (_) {
        closed = true;
        timer.cancel();
        if (client != null) _removeClient(client!);
      },
      cancelOnError: true,
    );
  }

  /// العميل المصادق لا يستطيع بث أي أحداث؛ يُسمح فقط بـ `ping`/`pong`.
  void _handleAuthenticatedMessage(_ConnectedClient client, dynamic raw) {
    final msg = _parseJson(raw);
    if (msg == null) return;
    if (msg['type'] == 'ping') {
      _safeSend(client.socket, {
        'type': 'pong',
        'sent_at': DateTime.now().toIso8601String(),
      });
    }
    // أي رسائل أخرى من العميل تُتجاهل تماماً لمنع الأحداث المزيفة.
  }

  /// بث حدث إلى جميع الاتصالات المصادقة في نفس `shop_id` فقط.
  void broadcast({
    required String shopId,
    required String eventType,
    required Map<String, Object?> data,
  }) {
    if (!allowedEventTypes.contains(eventType)) {
      throw ArgumentError.value(eventType, 'eventType', 'نوع حدث غير مدعوم');
    }
    final nextSeq = (_shopSequence[shopId] ?? 0) + 1;
    _shopSequence[shopId] = nextSeq;
    final envelope = <String, Object?>{
      'event_id': '$shopId-$nextSeq',
      'sequence': nextSeq,
      'type': eventType,
      'shop_id': shopId,
      'sent_at': DateTime.now().toIso8601String(),
      'data': data,
    };
    for (final client in List<_ConnectedClient>.from(_clients)) {
      if (client.shopId == shopId) {
        _safeSend(client.socket, envelope);
      }
    }
  }

  /// إغلاق اتصال جلسة معيّنة (عند تسجيل الخروج) مع إرسال حدث `session_revoked`.
  Future<void> disconnectSessionByToken(String rawToken) async {
    final tokenHash = PasswordHasher.hashToken(rawToken);
    final targets = _clients.where((c) => c.tokenHash == tokenHash).toList();
    for (final client in targets) {
      await _revokeAndClose(client, 'session_revoked');
    }
  }

  /// إغلاق جميع اتصالات مستخدم معيّن (عند تعطيل الحساب أو إلغاء جلساته).
  Future<void> disconnectUser(String userId) async {
    final targets = _clients.where((c) => c.userId == userId).toList();
    for (final client in targets) {
      await _revokeAndClose(client, 'session_revoked');
    }
  }

  /// إغلاق جميع الاتصالات وتنظيف الموارد عند إيقاف الخادم.
  Future<void> closeAll() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final snapshot = List<_ConnectedClient>.from(_clients);
    _clients.clear();
    for (final client in snapshot) {
      await client.subscription?.cancel();
      await _safeClose(client.socket, WebSocketStatus.goingAway, 'server_stopped');
    }
  }

  Future<void> _revokeAndClose(_ConnectedClient client, String reason) async {
    _removeClient(client);
    await client.subscription?.cancel();
    _safeSend(client.socket, {
      'type': 'session_revoked',
      'shop_id': client.shopId,
      'sent_at': DateTime.now().toIso8601String(),
      'reason': reason,
    });
    await _safeClose(client.socket, WebSocketStatus.policyViolation, reason);
  }

  void _removeClient(_ConnectedClient client) {
    _clients.remove(client);
    if (_clients.isEmpty) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    }
  }

  Map<String, dynamic>? _parseJson(dynamic raw) {
    if (raw is! String) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  void _safeSend(WebSocket socket, Map<String, Object?> payload) {
    try {
      if (socket.readyState == WebSocket.open) {
        socket.add(jsonEncode(payload));
      }
    } catch (_) {
      // تم إغلاق الاتصال من جهة العميل.
    }
  }

  Future<void> _safeClose(WebSocket socket, int code, String reason) async {
    try {
      await socket.close(code, reason);
    } catch (_) {
      // الاتصال مغلق بالفعل.
    }
  }
}
