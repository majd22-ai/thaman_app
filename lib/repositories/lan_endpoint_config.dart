/// إعداد عنوان خادم هاتف صاحب المحل على الشبكة المحلية (LAN).
/// يدعم الإدخال اليدوي لعنوان IP والمنفذ وتحديثهما عند تغيّر شبكة Wi-Fi أو Hotspot.
class LanEndpointConfig {
  final String host;
  final int port;

  LanEndpointConfig({
    required String host,
    this.port = 8080,
  }) : host = _validateHost(host),
       assert(port >= 1 && port <= 65535, 'رقم المنفذ يجب أن يكون بين 1 و65535');

  static String _validateHost(String value) {
    final clean = value.trim();
    if (clean.isEmpty || clean.contains('://') || clean.contains('/')) {
      throw ArgumentError('أدخل عنوان IP صحيحاً مثل 192.168.1.10');
    }
    return clean;
  }

  Uri httpUri(String path, [Map<String, String>? query]) => Uri(
    scheme: 'http',
    host: host,
    port: port,
    path: path,
    queryParameters: (query == null || query.isEmpty) ? null : query,
  );

  /// رابط WebSocket بدون أي رمز جلسة في Query String.
  Uri get wsUri => Uri(scheme: 'ws', host: host, port: port, path: '/ws');

  LanEndpointConfig copyWith({String? host, int? port}) => LanEndpointConfig(
    host: host ?? this.host,
    port: port ?? this.port,
  );

  @override
  String toString() => '$host:$port';
}

/// خطأ مهيكل لطلبات عميل LAN دون تسريب أي كلمات مرور أو رموز جلسة.
class LanApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  const LanApiException(this.statusCode, this.code, this.message);

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isRateLimited => statusCode == 429;
  bool get isNetworkError => statusCode == 0;

  @override
  String toString() => message;
}
