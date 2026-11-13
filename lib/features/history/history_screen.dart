import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/section_title.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const AppHeader(),
        const SizedBox(height: 28),
        const SectionTitle(title: 'سجل الأسعار'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(
            children: [
              Icon(Icons.history, color: AppColors.gold, size: 48),
              SizedBox(height: 12),
              Text(
                'لا توجد تحديثات بعد',
                style: TextStyle(color: AppColors.white, fontSize: 17),
              ),
              SizedBox(height: 7),
              Text(
                'ستظهر هنا تغييرات أسعار المنتجات',
                style: TextStyle(color: AppColors.gray),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
