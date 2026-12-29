import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/stat_card.dart';
import '../../shared/widgets/quick_action_tile.dart';
import '../../shared/widgets/product_tile.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';
import '../products/product_editor_screen.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int>? onNavigateTo;
  const HomeScreen({super.key, this.onNavigateTo});
  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final recent = s.products.where((p) => p.updatedAt != null).toList()
      ..sort((a, b) => b.updatedAt!.compareTo(a.updatedAt!));
    return PageBody(
      children: [
        const AppHeader(),
        const Text(
          'أسعار واضحة. قرارات أفضل.',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const Text(
          'كل أسعار متجرك في مكان واحد',
          style: TextStyle(color: AppColors.mint),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: StatCard(
                title: 'المنتجات',
                value: '${s.products.length}',
                icon: Icons.inventory_2_outlined,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatCard(
                title: 'تحديثات الأسعار',
                value: '${s.history.length}',
                icon: Icons.trending_up,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const SectionTitle(title: 'الوصول السريع'),
        const SizedBox(height: 12),
        if (s.canManage)
          QuickActionTile(
            icon: Icons.add_circle_outline,
            title: 'إضافة منتج',
            subtitle: 'أضف اسماً ووحدة وأسعاراً جديدة',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const ProductEditorScreen(),
              ),
            ),
          ),
        QuickActionTile(
          icon: Icons.search,
          title: 'البحث عن منتج',
          subtitle: 'تصفح أسعار الشراء والبيع',
          onTap: () => onNavigateTo?.call(1),
        ),
        QuickActionTile(
          icon: Icons.price_change_outlined,
          title: s.canManage ? 'تحديث الأسعار' : 'عرض الأسعار',
          subtitle: 'التجزئة والجملة وحساب الربح',
          onTap: () => onNavigateTo?.call(2),
        ),
        QuickActionTile(
          icon: Icons.history,
          title: 'سجل الأسعار',
          subtitle: 'كل تغيير مع توقيته ومن أجراه',
          onTap: () => onNavigateTo?.call(3),
        ),
        const SizedBox(height: 12),
        const SectionTitle(title: 'آخر تحديثات المنتجات'),
        const SizedBox(height: 12),
        if (recent.isEmpty)
          const EmptyState(
            title: 'لم تُحدّث الأسعار بعد',
            message: 'ابدأ من تبويب الأسعار؛ ستظهر المنتجات المحدثة هنا.',
            icon: Icons.update,
          ),
        ...recent.take(5).map((p) => ProductTile(product: p)),
        const SizedBox(height: 12),
        const Text(
          'البيانات تجريبية؛ تبقى أثناء الجلسة وتُعاد عند إغلاق التطبيق.',
          style: TextStyle(fontSize: 11, color: AppColors.mint),
        ),
      ],
    );
  }
}
