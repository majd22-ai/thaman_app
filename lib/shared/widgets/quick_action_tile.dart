import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

class QuickActionTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  const QuickActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: Icon(icon, color: AppColors.gold),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: AppColors.mint, fontSize: 12),
      ),
      trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
      onTap: onTap,
    ),
  );
}
