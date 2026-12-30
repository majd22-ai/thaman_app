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
import '../pricing/price_calculator_screen.dart';
import '../reports/reports_screen.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int>? onNavigateTo;
  const HomeScreen({super.key, this.onNavigateTo});
  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final recent = s.products.where((p) => p.updatedAt != null).toList()
      ..sort((a, b) => b.updatedAt!.compareTo(a.updatedAt!));
    final belowCostCount = s.products.where((p) => p.sell < p.unitCost).length;
    return PageBody(
      children: [
        const AppHeader(),
        const Text(
          'أسعار واضحة. قرارات أفضل.',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'كل أسعار متجرك في مكان واحد بالريال اليمني (${s.settings.currency})',
          style: const TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 22),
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
        if (belowCostCount > 0) ...[
          const SizedBox(height: 12),
          Card(
            color: AppColors.dangerSoft,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppColors.danger),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.danger,
              ),
              title: Text(
                'يوجد $belowCostCount منتج بسعر بيع أقل من تكلفة الوحدة',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              trailing: const Icon(Icons.chevron_left, color: AppColors.danger),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const ReportsScreen()),
              ),
            ),
          ),
        ],
        const SizedBox(height: 22),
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
          subtitle: 'تصفح تكلفة الوحدة وأسعار البيع',
          onTap: () => onNavigateTo?.call(1),
        ),
        QuickActionTile(
          icon: Icons.price_change_outlined,
          title: s.canManage ? 'تحديث الأسعار' : 'عرض الأسعار',
          subtitle: 'التجزئة والجملة وحساب الربح',
          onTap: () => onNavigateTo?.call(2),
        ),
        QuickActionTile(
          icon: Icons.calculate_outlined,
          title: 'حاسبة سعر البيع',
          subtitle: 'احسب السعر المقترح وهامش الربح بسرعة',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const PriceCalculatorScreen(),
            ),
          ),
        ),
        QuickActionTile(
          icon: Icons.assessment_outlined,
          title: 'التقارير والتصدير',
          subtitle: 'ملخص الأسعار والتغييرات وتصدير PDF وExcel',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const ReportsScreen()),
          ),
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
          'البيانات تجريبية في الذاكرة؛ تبقى أثناء الجلسة فقط دون قاعدة بيانات.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: AppColors.muted),
        ),
      ],
    );
  }
}
