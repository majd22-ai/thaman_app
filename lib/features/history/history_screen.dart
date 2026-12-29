import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/session_models.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';

class HistoryScreen extends StatefulWidget {
  final String? productId;
  final bool standalone;
  const HistoryScreen({super.key, this.productId, this.standalone = false});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _productId;
  DateTimeRange? _range;
  @override
  void initState() {
    super.initState();
    _productId = widget.productId;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final names = {
      for (final h in s.history) h.after.id: h.after.name,
      for (final p in s.products) p.id: p.name,
    };
    final changes = s.filterHistory(
      query: _query,
      productId: _productId,
      from: _range?.start,
      to: _range?.end,
    );
    final body = PageBody(
      children: [
        const SectionTitle(title: 'سجل تغييرات الأسعار'),
        const SizedBox(height: 8),
        const Text('كل تحديث محفوظ باسم المستخدم وتوقيته خلال الجلسة.'),
        const SizedBox(height: 20),
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: 'بحث في سجل المنتجات',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'مسح البحث',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() {
                      _searchController.clear();
                      _query = '';
                    }),
                  ),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _productId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'تصفية حسب المنتج'),
          items: [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('جميع المنتجات'),
            ),
            ...names.entries.map(
              (e) => DropdownMenuItem(value: e.key, child: Text(e.value)),
            ),
          ],
          onChanged: (v) => setState(() => _productId = v),
        ),
        const SizedBox(height: 12),
        DateFilter(value: _range, onChanged: (v) => setState(() => _range = v)),
        const SizedBox(height: 12),
        Text('${changes.length} تحديث'),
        const SizedBox(height: 12),
        if (changes.isEmpty)
          const EmptyState(
            title: 'لا توجد تغييرات مطابقة',
            message: 'حدّث سعراً أو غيّر الفلاتر لعرض السجل.',
            icon: Icons.history,
          ),
        ...changes.map((h) => ChangeCard(change: h)),
      ],
    );
    return widget.standalone
        ? Scaffold(
            appBar: AppBar(title: const Text('سجل المنتج')),
            body: body,
          )
        : body;
  }
}

class ChangeCard extends StatelessWidget {
  final PriceChange change;
  const ChangeCard({super.key, required this.change});
  @override
  Widget build(BuildContext context) {
    final h = change;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              h.after.name,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              '${dateTimeLabel(h.at)} · ${h.userName}',
              style: const TextStyle(fontSize: 11, color: AppColors.mint),
            ),
            Text(
              '${h.currency} · ${h.before.unit}${h.before.unit == h.after.unit ? '' : ' ← ${h.after.unit}'}',
              style: const TextStyle(fontSize: 11),
            ),
            const Divider(),
            if (h.purchaseMethod != null)
              Metric('طريقة الشراء', h.purchaseMethod!.label),
            if (h.purchasedQty != null)
              Metric('الكمية المشتراة', formatMoney(h.purchasedQty!)),
            if (h.totalPurchaseAmount != null)
              Metric(
                'إجمالي مبلغ الشراء',
                '${formatMoney(h.totalPurchaseAmount!)} ${h.currency}',
              ),
            if (h.profitPercent != null)
              Metric(
                h.profitMethod == ProfitMethod.fixed
                    ? 'مبلغ الربح'
                    : 'نسبة الربح',
                h.profitMethod == ProfitMethod.fixed
                    ? '${formatMoney(h.profitPercent!)} ${h.currency}'
                    : '${h.profitPercent!.toStringAsFixed(3)}%',
              ),
            Metric(
              'تكلفة الوحدة · القديم ← الجديد',
              '${formatMoney(h.before.unitCost)} ← ${formatMoney(h.after.unitCost)}',
            ),
            Metric(
              'الشراء · القديم ← الجديد',
              '${formatMoney(h.before.buy)} ← ${formatMoney(h.after.buy)}',
            ),
            Metric(
              'التجزئة · القديم ← الجديد',
              '${formatMoney(h.before.sell)} ← ${formatMoney(h.after.sell)}',
            ),
            Metric(
              'الجملة · القديم ← الجديد',
              '${formatMoney(h.before.wholesale)} ← ${formatMoney(h.after.wholesale)}',
            ),
          ],
        ),
      ),
    );
  }
}
