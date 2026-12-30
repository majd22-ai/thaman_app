import 'package:flutter/material.dart';
import '../../services/export/local_file_exporter.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../services/report_service.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/product_tile.dart';
import '../../shared/widgets/ui_helpers.dart';
import '../history/history_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _searchController = TextEditingController();
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _query = '';
  DateTimeRange? _range;
  bool _busy = false, _history = false;
  Future<void> _export(bool pdf) async {
    final s = SessionScope.of(context);
    if (_busy) return;
    setState(() => _busy = true);
    try {
      s.requireManager();
      final report = ReportService.capture(
        s,
        query: _query,
        from: _range?.start,
        to: _range?.end,
      );
      final bytes = pdf
          ? await ReportService.pdf(report)
          : ReportService.excel(report);
      s.requireManager();
      if (!mounted) return;
      final path = await saveLocalFile(
        bytes,
        'THAMAN-${DateTime.now().millisecondsSinceEpoch}.${pdf ? 'pdf' : 'xlsx'}',
        pdf
            ? 'application/pdf'
            : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (!mounted) return;
      showMessage(
        context,
        path == null ? 'تم إلغاء التصدير' : 'تم تجهيز الملف وحفظه: $path',
      );
    } catch (e) {
      if (mounted) showMessage(context, 'تعذر التصدير: ${errorMessage(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context),
        r = ReportService.capture(
          SessionScope.of(context),
          query: _query,
          from: _range?.start,
          to: _range?.end,
        );
    final margins = r.products
        .where((p) => p.sell > 0)
        .map((p) => p.profitMargin)
        .toList();
    final avg = margins.isEmpty
        ? null
        : margins.reduce((a, b) => a + b) / margins.length;
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير والتصدير')),
      body: PageBody(
        children: [
          const Text(
            'نظرة أوضح إلى أسعارك',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'الأرباح المعروضة لكل وحدة؛ لا تمثل مبيعات أو أرباحاً محققة.',
            style: TextStyle(color: AppColors.mint),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _searchController,
            decoration: const InputDecoration(
              labelText: 'بحث في التقرير',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          DateFilter(
            value: _range,
            onChanged: (v) => setState(() => _range = v),
          ),
          const Text(
            'الفترة للمنتجات: تاريخ آخر تحديث. وللسجل: تاريخ كل تغيير.',
            style: TextStyle(fontSize: 11),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Metric('المنتجات المطابقة', '${r.products.length}'),
                  Metric('تغييرات الأسعار', '${r.changes.length}'),
                  Metric(
                    'متوسط هامش التجزئة من سعر البيع',
                    avg == null ? 'غير متاح' : '${avg.toStringAsFixed(3)}%',
                  ),
                  Metric(
                    'منتجات بيعها أقل من التكلفة',
                    '${r.products.where((p) => p.sell < p.unitCost).length}',
                  ),
                ],
              ),
            ),
          ),
          if (s.canManage)
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _export(true),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('تصدير PDF'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _export(false),
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('تصدير Excel'),
                ),
              ],
            )
          else
            const ViewerNotice(),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(12),
              child: LinearProgressIndicator(),
            ),
          const SizedBox(height: 8),
          const Text(
            'ملفات فعلية محلية تشمل ورقة الأسعار وسجل التغييرات وفق الفلاتر الحالية.',
            style: TextStyle(fontSize: 11),
          ),
          const Divider(),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('الأسعار')),
              ButtonSegment(value: true, label: Text('التغييرات')),
            ],
            selected: {_history},
            onSelectionChanged: (v) => setState(() => _history = v.first),
          ),
          const SizedBox(height: 18),
          if (_history) ...[
            if (r.changes.isEmpty)
              const EmptyState(
                title: 'لا توجد تغييرات',
                message: 'غيّر الفترة أو حدّث أسعار منتج.',
              ),
            ...r.changes.map((h) => ChangeCard(change: h)),
          ] else ...[
            if (r.products.isEmpty)
              const EmptyState(
                title: 'لا توجد منتجات مطابقة',
                message: 'غيّر البحث أو الفترة الزمنية.',
              ),
            ...r.products.map(
              (p) => Column(
                children: [
                  ProductTile(product: p),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Metric(
                      'ربح التجزئة لكل ${p.unit}',
                      '${formatMoney(p.profit)} ${r.currency}',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
