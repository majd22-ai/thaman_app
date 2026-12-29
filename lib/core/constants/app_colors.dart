import 'package:flutter/material.dart';

/// نظام الألوان الموحّد لتطبيق ثَمَن
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFF0A3C3E);
  static const Color card = Color(0xFF0E4A4B);
  static const Color gold = Color(0xFFF49F1C);
  static const Color white = Color(0xFFFFFFFF);
  static const Color mint = Color(0xFFE2F1EE);
  static const Color deep = Color(0xFF052627);
  static const Color card2 = deep;
  static const Color gray = mint;
  static const Color border = Color(0x29E2F1EE);
}

/// اختصار للتوافق مع الكود القديم
typedef C = AppColors;
