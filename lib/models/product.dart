import 'package:flutter/material.dart';

class Product {
  final String id, name, unit, category, type, shopId;
  final double buy, sell, wholesale, unitsPerPack, unitCost;
  final double? profitPercent;
  final IconData icon;
  final DateTime? updatedAt;
  const Product({
    required this.id,
    required this.name,
    required this.unit,
    required this.buy,
    required this.sell,
    double? wholesale,
    this.category = '',
    this.type = '',
    this.shopId = 'local-shop',
    this.unitsPerPack = 1,
    double? unitCost,
    this.profitPercent,
    this.icon = Icons.inventory_2_outlined,
    this.updatedAt,
  }) : wholesale = wholesale ?? sell,
       unitCost = unitCost ?? buy;
  Product copyWith({
    String? id,
    String? name,
    String? unit,
    String? category,
    String? type,
    String? shopId,
    double? buy,
    double? sell,
    double? wholesale,
    double? unitsPerPack,
    double? unitCost,
    double? profitPercent,
    IconData? icon,
    DateTime? updatedAt,
  }) => Product(
    id: id ?? this.id,
    name: name ?? this.name,
    unit: unit ?? this.unit,
    category: category ?? this.category,
    type: type ?? this.type,
    shopId: shopId ?? this.shopId,
    buy: buy ?? this.buy,
    sell: sell ?? this.sell,
    wholesale: wholesale ?? this.wholesale,
    unitsPerPack: unitsPerPack ?? this.unitsPerPack,
    unitCost: unitCost ?? this.unitCost,
    profitPercent: profitPercent ?? this.profitPercent,
    icon: icon ?? this.icon,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  double get profit => sell - unitCost;

  /// Margin is measured against selling price; markup is against unit cost.
  double get profitMargin => sell > 0 ? profit / sell * 100 : 0;
  double get markup => unitCost > 0 ? profit / unitCost * 100 : 0;
  @override
  bool operator ==(Object other) => other is Product && other.id == id;
  @override
  int get hashCode => id.hashCode;
}
