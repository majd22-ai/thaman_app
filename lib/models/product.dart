import 'package:flutter/material.dart';

/// نموذج المنتج — محدّث بـ id وتاريخ آخر تحديث
class Product {
  final String id;
  final String name;
  final String unit;
  final double buy;
  final double sell;
  final IconData icon;
  final DateTime? updatedAt;

  const Product({
    required this.id,
    required this.name,
    required this.unit,
    required this.buy,
    required this.sell,
    required this.icon,
    this.updatedAt,
  });

  /// نسخ المنتج مع تعديل بعض الحقول
  Product copyWith({
    String? id,
    String? name,
    String? unit,
    double? buy,
    double? sell,
    IconData? icon,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      unit: unit ?? this.unit,
      buy: buy ?? this.buy,
      sell: sell ?? this.sell,
      icon: icon ?? this.icon,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// هامش الربح
  double get profit => sell - buy;

  /// نسبة الربح كنسبة مئوية
  double get profitMargin => buy > 0 ? (profit / buy) * 100 : 0;

  @override
  String toString() => 'Product(id: $id, name: $name, buy: $buy, sell: $sell)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Product && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
