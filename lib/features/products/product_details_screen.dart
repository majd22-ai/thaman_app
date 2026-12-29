import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/ui_helpers.dart';
import '../pricing/update_screen.dart';
import '../history/history_screen.dart';
import 'product_editor_screen.dart';

class ProductDetailsScreen extends StatelessWidget {
  final String productId;
  const ProductDetailsScreen({super.key, required this.productId});
  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context), p = s.product(productId);
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل المنتج')),
      body: p == null
          ? const PageBody(
              children: [
                EmptyState(
                  title: 'المنتج غير موجود',
                  message: 'ربما حُذف خلال هذه الجلسة.',
                ),
              ],
            )
          : PageBody(
              children: [
                Icon(p.icon, color: AppColors.gold, size: 60),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    p.name,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        if (p.category.isNotEmpty) Metric('الصنف', p.category),
                        if (p.type.isNotEmpty) Metric('النوع', p.type),
                        Metric('الوحدة الأساسية', p.unit),
                        if (p.unitsPerPack != 1)
                          Metric(
                            'عدد الوحدات داخل العبوة',
                            formatMoney(p.unitsPerPack),
                          ),
                        Metric(
                          'الشراء',
                          '${formatMoney(p.buy)} ${s.settings.currency}',
                        ),
                        Metric(
                          'تكلفة الوحدة الواحدة',
                          '${formatMoney(p.unitCost)} ${s.settings.currency}',
                        ),
                        Metric(
                          'بيع التجزئة',
                          '${formatMoney(p.sell)} ${s.settings.currency}',
                        ),
                        if (s.settings.wholesaleEnabled)
                          Metric(
                            'بيع الجملة',
                            '${formatMoney(p.wholesale)} ${s.settings.currency}',
                          ),
                        const Divider(),
                        Metric('ربح وحدة التجزئة', formatMoney(p.profit)),
                        Metric(
                          'هامش الربح من سعر البيع',
                          p.sell == 0
                              ? 'غير معرّف لسعر بيع صفر'
                              : '${p.profitMargin.toStringAsFixed(3)}%',
                        ),
                        Metric(
                          'نسبة الربح من التكلفة',
                          p.unitCost == 0
                              ? 'غير معرّفة لتكلفة صفر'
                              : '${p.markup.toStringAsFixed(3)}%',
                        ),
                        if (s.settings.wholesaleEnabled)
                          Metric(
                            'ربح وحدة الجملة',
                            formatMoney(p.wholesale - p.unitCost),
                          ),
                        Metric(
                          'آخر تحديث للأسعار',
                          p.updatedAt == null
                              ? 'لم يُحدّث بعد'
                              : dateTimeLabel(p.updatedAt!),
                        ),
                      ],
                    ),
                  ),
                ),
                if (p.profit < 0)
                  const Text(
                    'تنبيه: سعر التجزئة أقل من التكلفة.',
                    style: TextStyle(color: AppColors.gold),
                  ),
                if (s.canManage) ...[
                  FilledButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            UpdateScreen(productId: p.id, standalone: true),
                      ),
                    ),
                    icon: const Icon(Icons.price_change),
                    label: const Text('تحديث أسعار المنتج'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ProductEditorScreen(product: p),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('تعديل بيانات المنتج'),
                  ),
                ] else
                  const ViewerNotice(),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          HistoryScreen(productId: p.id, standalone: true),
                    ),
                  ),
                  icon: const Icon(Icons.history),
                  label: const Text('سجل هذا المنتج'),
                ),
                if (s.canManage)
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('حذف المنتج'),
                    onPressed: () async {
                      if (!await confirmAction(
                        context,
                        'حذف ${p.name}؟',
                        'سيُحذف المنتج من القائمة، وسيبقى سجل أسعاره محفوظاً خلال الجلسة.',
                      )) {
                        return;
                      }
                      try {
                        await s.delete(p.id);
                        if (context.mounted) {
                          showMessage(context, 'تم حذف المنتج');
                          Navigator.pop(context);
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showMessage(context, errorMessage(e));
                        }
                      }
                    },
                  ),
              ],
            ),
    );
  }
}
