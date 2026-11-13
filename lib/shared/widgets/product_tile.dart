import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/product.dart';

/// صف عرض منتج مع أسعار الشراء والبيع
class ProductTile extends StatelessWidget {
  final Product product;

  const ProductTile({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: AppColors.card2,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(product.icon, color: AppColors.gold),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  product.unit,
                  style: const TextStyle(color: AppColors.gray, fontSize: 12),
                ),
                const SizedBox(height: 7),
                Text(
                  'شراء: ${formatMoney(product.buy)}',
                  style: const TextStyle(color: AppColors.gray, fontSize: 12),
                ),
                Text(
                  'بيع: ${formatMoney(product.sell)}',
                  style: const TextStyle(color: AppColors.gold, fontSize: 13),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_left, color: AppColors.gray),
        ],
      ),
    );
  }
}
