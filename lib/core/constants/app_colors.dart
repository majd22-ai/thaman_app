import 'package:flutter/material.dart';

/// نظام الألوان الموحّد لتطبيق ثَمَن
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFF0A3C3E);
  static const Color card = Color(0xFF0E4A4B);
  static const Color cardElevated = Color(0xFF125758);
  static const Color gold = Color(0xFFF49F1C);
  static const Color goldSoft = Color(0x26F49F1C);
  static const Color success = Color(0xFF4CD995);
  static const Color successSoft = Color(0x224CD995);
  static const Color danger = Color(0xFFE8705F);
  static const Color dangerSoft = Color(0x24E8705F);
  static const Color white = Color(0xFFFFFFFF);
  static const Color mint = Color(0xFFE2F1EE);
  static const Color muted = Color(0xFFB5CEC9);
  static const Color deep = Color(0xFF052627);
  static const Color card2 = deep;
  static const Color gray = mint;
  static const Color border = Color(0x29E2F1EE);
}

/// اختصار للتوافق مع الكود القديم
typedef C = AppColors;
