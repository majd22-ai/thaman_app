import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/section_title.dart';

class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const AppHeader(),
        const SizedBox(height: 28),
        const SectionTitle(title: 'إدارة المناوبين'),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(
            children: [
              Icon(Icons.people_alt_outlined, color: AppColors.gold, size: 48),
              SizedBox(height: 12),
              Text(
                'حسابات المناوبين',
                style: TextStyle(color: AppColors.white, fontSize: 18),
              ),
              SizedBox(height: 8),
              Text(
                'ستتم إضافة الحسابات وتحديد الصلاحيات عند ربط قاعدة البيانات.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.gray, height: 1.6),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
