import '../models/product.dart';

/// واجهة مجردة لمستودع المنتجات
/// جاهزة للربط مع Supabase أو أي مصدر بيانات آخر
abstract class ProductRepository {
  /// جلب جميع المنتجات
  Future<List<Product>> getAll();

  /// جلب منتج بـ id
  Future<Product?> getById(String id);

  /// البحث في المنتجات
  Future<List<Product>> search(String query);

  /// تحديث أسعار منتج
  Future<void> updatePrice({
    required String id,
    required double buy,
    required double sell,
    double? wholesale,
  });

  /// إضافة منتج جديد
  Future<void> add(Product product);

  /// حذف منتج
  Future<void> delete(String id);
}
