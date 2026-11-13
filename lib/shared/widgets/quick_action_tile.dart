import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// بطاقة وصول سريع قابلة للنقر
class QuickActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const QuickActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.gold, size: 28),
            const SizedBox(width: 13),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: AppColors.white)),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppColors.gray, fontSize: 12),
                ),
              ],
            ),
            const Spacer(),
            const Icon(Icons.chevron_left, color: AppColors.gray),
          ],
        ),
      ),
    );
  }
}
