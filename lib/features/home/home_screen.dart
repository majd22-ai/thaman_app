import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../services/product_service.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/stat_card.dart';
import '../../shared/widgets/quick_action_tile.dart';
import '../../shared/widgets/product_tile.dart';
import '../../shared/widgets/section_title.dart';

class HomeScreen extends StatelessWidget {
  /// callback للتنقل إلى تبويب محدد في NavigationBar
  final void Function(int index)? onNavigateTo;

  const HomeScreen({super.key, this.onNavigateTo});

  @override
  Widget build(BuildContext context) {
    final service = ProductService();

    return FutureBuilder<List>(
      future: service.getAll(),
      builder: (context, snapshot) {
        final products = snapshot.data ?? [];

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const AppHeader(),
            const SizedBox(height: 30),
            const Text(
              'مرحباً بك في ثمن',
              style: TextStyle(
                color: AppColors.white,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'إدارة أسعار متجرك بكل سهولة',
              style: TextStyle(color: AppColors.gray),
            ),
            const SizedBox(height: 25),
            Row(
              children: [
                Expanded(
                  child: StatCard(
                    title: 'المنتجات',
                    value: '${products.length}',
                    icon: Icons.inventory_2,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: StatCard(
                    title: 'تحديثات الأسعار',
                    value: '0',
                    icon: Icons.trending_up,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            const SectionTitle(title: 'الوصول السريع'),
            const SizedBox(height: 14),
            QuickActionTile(
              icon: Icons.search,
              title: 'البحث عن منتج',
              subtitle: 'اعرف سعر أي منتج بسرعة',
              onTap: () => onNavigateTo?.call(1),
            ),
            QuickActionTile(
              icon: Icons.price_change,
              title: 'تحديث الأسعار',
              subtitle: 'تسجيل أسعار الشراء والبيع',
              onTap: () => onNavigateTo?.call(2),
            ),
            QuickActionTile(
              icon: Icons.history,
              title: 'سجل الأسعار',
              subtitle: 'متابعة جميع تغييرات الأسعار',
              onTap: () => onNavigateTo?.call(3),
            ),
            const SizedBox(height: 20),
            const SectionTitle(title: 'آخر المنتجات'),
            const SizedBox(height: 12),
            ...products.take(3).map((p) => ProductTile(product: p)),
          ],
        );
      },
    );
  }
}
