import 'package:flutter/material.dart';
import '../models/product.dart';
import '../repositories/product_repository.dart';

/// تنفيذ مؤقت بيانات تجريبية — سيُستبدل بـ Supabase
class ProductService implements ProductRepository {
  /// البيانات التجريبية الستة — محفوظة مؤقتاً حتى ربط Supabase
  static final List<Product> _sampleProducts = [
    const Product(
      id: 'p1',
      name: 'أرز',
      unit: 'الكيس',
      buy: 12000,
      sell: 13500,
      icon: Icons.grain,
    ),
    const Product(
      id: 'p2',
      name: 'سكر',
      unit: 'الكيس',
      buy: 9500,
      sell: 11000,
      icon: Icons.inventory_2,
    ),
    const Product(
      id: 'p3',
      name: 'زيت طعام',
      unit: 'الجالون',
      buy: 6500,
      sell: 7500,
      icon: Icons.water_drop,
    ),
    const Product(
      id: 'p4',
      name: 'دقيق',
      unit: 'الكيس',
      buy: 8000,
      sell: 9000,
      icon: Icons.bakery_dining,
    ),
    const Product(
      id: 'p5',
      name: 'حليب',
      unit: 'العلبة',
      buy: 1800,
      sell: 2200,
      icon: Icons.local_drink,
    ),
    const Product(
      id: 'p6',
      name: 'مكرونة',
      unit: 'الكرتون',
      buy: 7000,
      sell: 8200,
      icon: Icons.ramen_dining,
    ),
  ];

  @override
  Future<List<Product>> getAll() async => List.unmodifiable(_sampleProducts);

  @override
  Future<Product?> getById(String id) async {
    try {
      return _sampleProducts.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<Product>> search(String query) async {
    if (query.isEmpty) return getAll();
    return _sampleProducts.where((p) => p.name.contains(query)).toList();
  }

  @override
  Future<void> updatePrice({
    required String id,
    required double buy,
    required double sell,
  }) async {
    // TODO: ربط Supabase في المرحلة الثانية
    final index = _sampleProducts.indexWhere((p) => p.id == id);
    if (index != -1) {
      _sampleProducts[index] = _sampleProducts[index].copyWith(
        buy: buy,
        sell: sell,
        updatedAt: DateTime.now(),
      );
    }
  }

  @override
  Future<void> add(Product product) async {
    // TODO: ربط Supabase في المرحلة الثانية
    _sampleProducts.add(product);
  }

  @override
  Future<void> delete(String id) async {
    // TODO: ربط Supabase في المرحلة الثانية
    _sampleProducts.removeWhere((p) => p.id == id);
  }
}
