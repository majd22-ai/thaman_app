import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../models/product.dart';
import '../models/session_models.dart';
import 'lan_endpoint_config.dart';
import 'product_repository.dart';

/// تنفيذ [ProductRepository] لهاتف الموظف عبر خادم HTTP LAN المحلي.
/// - لا يخزّن البيانات محلياً كمصدر رئيسي.
/// - يفرض صلاحيات الخادم ويتحقق من مطابقة `shop_id`.
/// - لا يسجّل أي رموز جلسة أو كلمات مرور في logs.
class LanProductRepository implements ProductRepository {
  LanEndpointConfig _endpoint;
  final String expectedShopId;
  final Duration timeout;

  LanProductRepository({
    required LanEndpointConfig endpoint,
    required this.tokenProvider,
    required this.expectedShopId,
    this.timeout = const Duration(seconds: 10),
  }) : _endpoint = endpoint;

  final String? Function() tokenProvider;

  LanEndpointConfig get endpoint => _endpoint;

  /// تحديث عنوان IP أو المنفذ عند تغيّر شبكة Wi-Fi أو Hotspot.
  void updateEndpoint(LanEndpointConfig next) {
    _endpoint = next;
  }

  String _requireToken() {
    final token = tokenProvider()?.trim();
    if (token == null || token.isEmpty) {
      throw const LanApiException(
        401,
        'missing_token',
        'يلزم تسجيل الدخول أولاً.',
      );
    }
    return token;
  }

  Future<Map<String, dynamic>> _send({
    required String method,
    required String path,
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) async {
    final token = _requireToken();
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = _endpoint.httpUri(path, query);
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        final encoded = utf8.encode(jsonEncode(body));
        req.headers.contentType = ContentType.json;
        req.headers.contentLength = encoded.length;
        req.add(encoded);
      }

      final res = await req.close().timeout(timeout);
      final raw = await utf8.decoder.bind(res).join().timeout(timeout);
      Map<String, dynamic> json = const {};
      if (raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          json = decoded;
        }
      }

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return json;
      }
      throw _mapHttpError(res.statusCode, json);
    } on LanApiException {
      rethrow;
    } on SocketException {
      throw const LanApiException(
        0,
        'network_unreachable',
        'تعذر الاتصال بخادم صاحب المحل. تأكد من الاتصال بنفس الشبكة وعنوان IP.',
      );
    } on HttpException {
      throw const LanApiException(
        0,
        'http_error',
        'تعذر إتمام الطلب مع الخادم المحلي.',
      );
    } on FormatException {
      throw const LanApiException(
        0,
        'invalid_response',
        'استجابة غير صالحة من الخادم المحلي.',
      );
    } catch (_) {
      throw const LanApiException(
        0,
        'network_error',
        'انقطع الاتصال بالخادم المحلي أو انتهت المهلة.',
      );
    } finally {
      client.close(force: true);
    }
  }

  LanApiException _mapHttpError(int status, Map<String, dynamic> body) {
    final code = (body['error'] as String?) ?? 'http_$status';
    final serverMessage = body['message'] as String?;
    final fallback = switch (status) {
      400 => 'بيانات الطلب غير صالحة.',
      401 => 'انتهت الجلسة أو رمز الدخول غير صالح. سجّل الدخول مجدداً.',
      403 => 'ليست لديك صلاحية لتنفيذ هذه العملية.',
      404 => 'العنصر المطلوب غير موجود.',
      429 => 'محاولات كثيرة. انتظر قليلاً ثم حاول مجدداً.',
      _ => 'حدث خطأ في الخادم المحلي.',
    };
    return LanApiException(status, code, serverMessage ?? fallback);
  }

  void _verifyShop(String? shopId) {
    if (shopId != expectedShopId) {
      throw const LanApiException(
        403,
        'shop_mismatch',
        'تم رفض البيانات: معرّف المحل لا يطابق جلستك الحالية.',
      );
    }
  }

  Product _productFromJson(Map<String, dynamic> row) {
    final shopId = row['shop_id'] as String?;
    _verifyShop(shopId);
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
  }

  PriceChange _historyFromJson(Map<String, dynamic> row) {
    final shopId = row['shop_id'] as String?;
    _verifyShop(shopId);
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
  }

  Map<String, Object?> _productToBody(Product p) => {
    'id': p.id,
    'name': p.name.trim(),
    'category': p.category.trim(),
    'product_type': p.type.trim(),
    'unit': p.unit,
    'units_per_pack': p.unitsPerPack,
    'buy': p.buy,
    'unit_cost': p.unitCost,
    'sell': p.sell,
    'wholesale': p.wholesale,
    'profit_percent': p.profitPercent,
  };

  @override
  Future<List<Product>> getAll() async {
    final json = await _send(method: 'GET', path: '/api/products');
    final items = (json['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return items.map(_productFromJson).toList();
  }

  @override
  Future<Product?> getById(String id) async {
    try {
      final json = await _send(
        method: 'GET',
        path: '/api/products/${Uri.encodeComponent(id)}',
      );
      return _productFromJson(json);
    } on LanApiException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  @override
  Future<List<Product>> search(String query) async {
    final json = await _send(
      method: 'GET',
      path: '/api/products/search',
      query: {'q': query},
    );
    final items = (json['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return items.map(_productFromJson).toList();
  }

  @override
  Future<void> add(Product product) async {
    await _send(
      method: 'POST',
      path: '/api/products',
      body: _productToBody(product),
    );
  }

  Future<Product> updateProduct(Product product) async {
    final json = await _send(
      method: 'PUT',
      path: '/api/products/${Uri.encodeComponent(product.id)}',
      body: _productToBody(product),
    );
    return _productFromJson(json);
  }

  @override
  Future<void> updatePrice({
    required String id,
    required double buy,
    required double sell,
    double? wholesale,
  }) async {
    await updateProductPricing(
      id: id,
      purchaseMethod: PurchaseMethod.pack,
      quantity: 1,
      totalPurchaseAmount: buy,
      profitMethod: ProfitMethod.costPercent,
      profitValue: buy > 0 ? ((sell - buy) / buy * 100).clamp(0, 999999) : 0,
      sell: sell,
      wholesale: wholesale,
    );
  }

  /// تحديث الأسعار عبر `POST /api/products/:id/pricing` وفق صلاحيات الخادم.
  Future<PriceChange> updateProductPricing({
    required String id,
    required PurchaseMethod purchaseMethod,
    required double quantity,
    required double totalPurchaseAmount,
    required ProfitMethod profitMethod,
    required double profitValue,
    required double sell,
    double? wholesale,
  }) async {
    final json = await _send(
      method: 'POST',
      path: '/api/products/${Uri.encodeComponent(id)}/pricing',
      body: {
        'purchase_method': purchaseMethod == PurchaseMethod.pack
            ? 'pack'
            : 'piece',
        'quantity': quantity,
        'total_purchase_amount': totalPurchaseAmount,
        'profit_method': switch (profitMethod) {
          ProfitMethod.fixed => 'fixed',
          ProfitMethod.costPercent => 'cost_percent',
          ProfitMethod.salePercent => 'sale_percent',
        },
        'profit_value': profitValue,
        'sell': sell,
        if (wholesale != null) 'wholesale': wholesale,
      },
    );
    return _historyFromJson(json);
  }

  @override
  Future<void> delete(String id) async {
    await _send(
      method: 'DELETE',
      path: '/api/products/${Uri.encodeComponent(id)}',
    );
  }

  Future<List<PriceChange>> getHistory({
    String query = '',
    String? productId,
    DateTime? from,
    DateTime? to,
  }) async {
    final params = <String, String>{
      if (query.isNotEmpty) 'q': query,
      if (productId != null) 'product_id': productId,
      if (from != null) 'from': from.toIso8601String(),
      if (to != null) 'to': to.toIso8601String(),
    };
    final json = await _send(
      method: 'GET',
      path: '/api/history',
      query: params,
    );
    final items = (json['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return items.map(_historyFromJson).toList();
  }

  Future<Map<String, dynamic>> getSettings() async {
    final json = await _send(method: 'GET', path: '/api/settings');
    _verifyShop(json['shop_id'] as String?);
    return json;
  }

  Future<List<MeasurementUnit>> getUnits() async {
    final json = await _send(method: 'GET', path: '/api/units');
    final items = (json['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return items.map((row) {
      _verifyShop(row['shop_id'] as String?);
      return MeasurementUnit(
        row['name'] as String,
        row['dimension'] as String,
        (row['factor'] as num).toDouble(),
      );
    }).toList();
  }
}
