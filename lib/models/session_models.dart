import 'product.dart';

enum UserRole { manager, viewer }

enum ProfitMethod { fixed, costPercent, salePercent }

/// طريقة الشراء المستخدمة عند تحديث سعر منتج.
enum PurchaseMethod { pack, piece }

extension RoleLabel on UserRole {
  String get label =>
      this == UserRole.manager ? 'مدير Manager' : 'مشاهد Viewer';
  String get permissions => this == UserRole.manager
      ? 'إدارة المنتجات والأسعار والمستخدمين والإعدادات والتصدير'
      : 'عرض المنتجات والأسعار والسجل والتقارير والبحث فقط';
  bool get isAdmin => this == UserRole.manager;
}

extension MethodLabel on ProfitMethod {
  String get label => switch (this) {
    ProfitMethod.fixed => 'مبلغ ثابت',
    ProfitMethod.costPercent => 'نسبة من التكلفة',
    ProfitMethod.salePercent => 'نسبة من سعر البيع',
  };
}

extension PurchaseMethodLabel on PurchaseMethod {
  String get label => switch (this) {
    PurchaseMethod.pack => 'الشراء بوحدة التعبئة',
    PurchaseMethod.piece => 'الشراء بالعدد (الحبة)',
  };
}

class AppUser {
  final String id, name, shopId;
  final UserRole role;
  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    this.shopId = 'local-shop',
  });
}

class MeasurementUnit {
  final String name, dimension;
  final double factor;
  const MeasurementUnit(this.name, this.dimension, this.factor);
}

class AppSettings {
  final String shopId, storeName, currency;
  final bool wholesaleEnabled, confirmExit;
  final ProfitMethod profitMethod;
  final double profitValue;
  const AppSettings({
    this.shopId = 'local-shop',
    this.storeName = 'متجر ثَمَن',
    this.currency = 'ر.ي',
    this.wholesaleEnabled = true,
    this.confirmExit = true,
    this.profitMethod = ProfitMethod.costPercent,
    this.profitValue = 15,
  });
}

class PriceChange {
  final String id, shopId, userId, userName, currency;
  final Product before, after;
  final DateTime at;
  final PurchaseMethod? purchaseMethod;
  final double? purchasedQty;
  final double? unitsPerPack;
  final double? totalPurchaseAmount;
  final ProfitMethod? profitMethod;
  final double? profitPercent;
  const PriceChange({
    required this.id,
    this.shopId = 'local-shop',
    required this.userId,
    required this.userName,
    required this.currency,
    required this.before,
    required this.after,
    required this.at,
    this.purchaseMethod,
    this.purchasedQty,
    this.unitsPerPack,
    this.totalPurchaseAmount,
    this.profitMethod,
    this.profitPercent,
  });
}

class UserActivity {
  final String userId, userName, description;
  final DateTime at;
  const UserActivity(this.userId, this.userName, this.description, this.at);
}
