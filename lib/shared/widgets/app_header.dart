import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// رأس الصفحة الموحّد — يظهر في جميع الشاشات
class AppHeader extends StatelessWidget {
  const AppHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 49,
          height: 49,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.storefront, color: AppColors.gold, size: 28),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ثمن',
              style: TextStyle(
                color: AppColors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'إدارة أسعار المتجر',
              style: TextStyle(color: AppColors.gray, fontSize: 11),
            ),
          ],
        ),
        const Spacer(),
        const Icon(Icons.notifications_none, color: AppColors.white, size: 27),
      ],
    );
  }
}
