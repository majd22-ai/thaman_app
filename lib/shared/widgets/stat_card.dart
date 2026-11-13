import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// بطاقة إحصائية: أيقونة + رقم + عنوان
class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const StatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.gold, size: 26),
          const SizedBox(height: 17),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 27,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(title, style: const TextStyle(color: AppColors.gray)),
        ],
      ),
    );
  }
}
