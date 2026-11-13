import 'package:flutter/material.dart';
import 'core/constants/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_screen.dart';
import 'features/products/products_screen.dart';
import 'features/pricing/update_screen.dart';
import 'features/history/history_screen.dart';
import 'features/staff/staff_screen.dart';

/// نقطة دخول التطبيق الرئيسية
class ThamanApp extends StatelessWidget {
  const ThamanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ثمن',
      theme: AppTheme.dark,
      home: const MainNavigation(),
    );
  }
}

/// التنقل الرئيسي بين الشاشات الخمس
class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selected = 0;

  void _navigateTo(int index) => setState(() => _selected = index);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onNavigateTo: _navigateTo),
      const ProductsScreen(),
      const UpdateScreen(),
      const HistoryScreen(),
      const StaffScreen(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(child: pages[_selected]),
        bottomNavigationBar: NavigationBar(
          backgroundColor: AppColors.card,
          indicatorColor: AppColors.card2,
          selectedIndex: _selected,
          onDestinationSelected: _navigateTo,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'الرئيسية',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'المنتجات',
            ),
            NavigationDestination(
              icon: Icon(Icons.edit_note_outlined),
              selectedIcon: Icon(Icons.edit_note),
              label: 'الأسعار',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history),
              label: 'السجل',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'المناوبون',
            ),
          ],
        ),
      ),
    );
  }
}
