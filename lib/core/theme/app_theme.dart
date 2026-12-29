import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

class AppTheme {
  AppTheme._();
  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Thmanyah',
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.gold,
      onPrimary: AppColors.deep,
      secondary: AppColors.mint,
      surface: AppColors.card,
      onSurface: AppColors.white,
      error: AppColors.gold,
      onError: AppColors.deep,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.deep,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: AppColors.white,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.deep,
      labelStyle: const TextStyle(color: AppColors.mint),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.gold),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.deep,
      indicatorColor: AppColors.gold,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? AppColors.deep
              : AppColors.mint,
        ),
      ),
      labelTextStyle: WidgetStatePropertyAll(
        const TextStyle(
          fontFamily: 'Thmanyah',
          fontSize: 11,
          color: AppColors.white,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: AppColors.border, space: 28),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.mint,
      contentTextStyle: TextStyle(fontFamily: 'Thmanyah', color: AppColors.deep),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
