import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

class AppHeader extends StatelessWidget {
  const AppHeader({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: 24),
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.deep,
          child: Icon(Icons.storefront_outlined),
        ),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ثَمَن',
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
              ),
              Text(
                'THAMAN · إدارة أسعار المتجر',
                style: TextStyle(fontSize: 11, color: AppColors.mint),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
