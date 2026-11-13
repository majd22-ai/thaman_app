import 'package:flutter/material.dart';

/// نظام الألوان الموحّد لتطبيق ثَمَن
class AppColors {
  AppColors._();

  static const Color bg     = Color(0xFF002D2B); // الخلفية الرئيسية
  static const Color card   = Color(0xFF073F3C); // خلفية البطاقات
  static const Color card2  = Color(0xFF0A504B); // خلفية أيقونات المنتجات
  static const Color gold   = Color(0xFFD4A843); // الذهبي الرئيسي
  static const Color white  = Color(0xFFE5ECEB); // النص الأساسي
  static const Color gray   = Color(0xFF9EAEAC); // النص الثانوي
  static const Color border = Color(0xFF205A55); // حدود البطاقات
}

/// اختصار للتوافق مع الكود القديم
typedef C = AppColors;
