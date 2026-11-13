import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// عنوان قسم بارز
class SectionTitle extends StatelessWidget {
  final String title;

  const SectionTitle({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: AppColors.white,
        fontSize: 19,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}
