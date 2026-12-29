import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/utils/formatters.dart';
import '../models/product.dart';
import '../models/session_models.dart';
import 'product_repository.dart';

/// تنفيذ [ProductRepository] المتصل بـ Supabase PostgreSQL مع عزل `shop_id` وسياسات RLS.
/// يعتمد على RPC الذرية `update_product_price` عند تحديث الأسعار.
class SupabaseProductRepository implements ProductRepository {
  final SupabaseClient client;
  final String shopId;

  const SupabaseProductRepository({
    required this.client,
    required this.shopId,
  });

  static const _productColumns =
      'id, shop_id, name, category, product_type, unit, units_per_pack, '
      'buy, unit_cost, sell, wholesale, profit_percent, updated_at';

  Product _fromRow(Map<String, dynamic> row) => Product(
    id: row['id'] as String,
    shopId: row['shop_id'] as String,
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

  String _profitMethodToDb(ProfitMethod m) => switch (m) {
    ProfitMethod.fixed => 'fixed',
    ProfitMethod.costPercent => 'cost_percent',
    ProfitMethod.salePercent => 'sale_percent',
  };

  @override
  Future<List<Product>> getAll() async {
    final rows = await client
        .from('products')
        .select(_productColumns)
        .eq('shop_id', shopId)
        .order('name');
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(_fromRow)
        .toList();
  }

  @override
  Future<Product?> getById(String id) async {
    final row = await client
        .from('products')
        .select(_productColumns)
        .eq('shop_id', shopId)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<List<Product>> search(String query) async {
    final clean = normalizeSearch(query);
    if (clean.isEmpty) return getAll();
    final escaped = query
        .trim()
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final rows = await client
        .from('products')
        .select(_productColumns)
        .eq('shop_id', shopId)
        .ilike('name', '%$escaped%')
        .order('name');
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(_fromRow)
        .toList();
  }

  @override
  Future<void> add(Product product) async {
    await client.from('products').insert({
      'shop_id': shopId,
      'name': product.name.trim(),
      'category': product.category.trim(),
      'product_type': product.type.trim(),
      'unit': product.unit,
      'units_per_pack': product.unitsPerPack,
      'buy': product.buy,
      'unit_cost': product.unitCost,
      'sell': product.sell,
      'wholesale': product.wholesale,
      'profit_percent': product.profitPercent,
    });
  }

  @override
  Future<void> updatePrice({
    required String id,
    required double buy,
    required double sell,
    double? wholesale,
  }) async {
    final current = await getById(id);
    if (current == null) {
      throw ArgumentError('المنتج غير موجود في هذا المحل');
    }
    await updateProductPricingRpc(
      productId: id,
      purchaseMethod: PurchaseMethod.pack,
      quantity: 1,
      totalPurchaseAmount: buy,
      sell: sell,
      wholesale: wholesale ?? current.wholesale,
      profitMethod: ProfitMethod.costPercent,
      profitPercent: buy > 0 ? ((sell - buy) / buy * 100).clamp(0, 999999) : 0,
    );
  }

  /// استدعاء الدالة الذرية `update_product_price` لدعم الشراء بالعبوة وبالعدد.
  Future<String> updateProductPricingRpc({
    required String productId,
    required PurchaseMethod purchaseMethod,
    required double quantity,
    required double totalPurchaseAmount,
    required double sell,
    required double wholesale,
    required ProfitMethod profitMethod,
    required double profitPercent,
  }) async {
    final res = await client.rpc(
      'update_product_price',
      params: {
        'p_product_id': productId,
        'p_purchase_method': purchaseMethod == PurchaseMethod.pack
            ? 'pack'
            : 'piece',
        'p_purchased_qty': quantity,
        'p_units_per_pack': purchaseMethod == PurchaseMethod.pack
            ? quantity
            : null,
        'p_total_purchase_amount': totalPurchaseAmount,
        'p_new_buy': totalPurchaseAmount,
        'p_new_unit_cost': 0, // يُحسب داخل الخادم بنوع numeric
        'p_new_sell': sell,
        'p_new_wholesale': wholesale,
        'p_profit_method': _profitMethodToDb(profitMethod),
        'p_profit_percent': profitPercent,
      },
    );
    return res as String;
  }

  @override
  Future<void> delete(String id) async {
    await client
        .from('products')
        .delete()
        .eq('shop_id', shopId)
        .eq('id', id);
  }
}
