import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';

void showMessage(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
String errorMessage(Object error) => error is ArgumentError
    ? '${error.message}'
    : error is StateError
    ? error.message
    : 'تعذرت العملية، حاول مجدداً';
Future<bool> confirmAction(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    ) ??
    false;
Future<bool> allowDiscard(
  BuildContext context,
  bool dirty,
  bool enabled,
) async =>
    !dirty ||
    !enabled ||
    await confirmAction(
      context,
      'مغادرة النموذج؟',
      'لديك تعديلات غير محفوظة. هل تريد تجاهلها؟',
    );

class PageBody extends StatelessWidget {
  final List<Widget> children;
  const PageBody({super.key, required this.children});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1000),
      child: ListView(padding: const EdgeInsets.all(20), children: children),
    ),
  );
}

class EmptyState extends StatelessWidget {
  final String title, message;
  final IconData icon;
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.search_off,
  });
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Icon(icon, size: 42, color: AppColors.gold),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.mint),
          ),
        ],
      ),
    ),
  );
}

class ViewerNotice extends StatelessWidget {
  const ViewerNotice({super.key});
  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.cardElevated,
    child: const ListTile(
      leading: Icon(Icons.visibility_outlined, color: AppColors.gold),
      title: Text(
        'وضع المشاهد (عرض فقط)',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        'يمكنك التصفح والبحث فقط. للإضافة والتعديل سجّل الخروج وادخل بحساب المدير.',
        style: TextStyle(fontSize: 12, color: AppColors.mint),
      ),
    ),
  );
}

class Metric extends StatelessWidget {
  final String label, value;
  const Metric(this.label, this.value, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: AppColors.mint)),
        ),
        Flexible(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    ),
  );
}

class PriceInput extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  const PriceInput({
    super.key,
    required this.controller,
    required this.label,
    this.enabled = true,
    this.onChanged,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      textDirection: TextDirection.ltr,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        helperText: 'حتى 3 منازل عشرية',
      ),
      validator: (v) => parsePrice(v ?? '') == null
          ? 'أدخل رقماً غير سالب، حتى 3 منازل عشرية'
          : null,
    ),
  );
}

class DateFilter extends StatelessWidget {
  final DateTimeRange? value;
  final ValueChanged<DateTimeRange?> onChanged;
  const DateFilter({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      OutlinedButton.icon(
        icon: const Icon(Icons.date_range),
        label: Text(
          value == null
              ? 'تصفية حسب التاريخ'
              : '${dateTimeLabel(value!.start).split('  ').first} — ${dateTimeLabel(value!.end).split('  ').first}',
        ),
        onPressed: () async {
          final picked = await showDateRangePicker(
            context: context,
            firstDate: DateTime(2020),
            lastDate: DateTime(2100),
            initialDateRange: value,
          );
          if (picked != null) onChanged(picked);
        },
      ),
      if (value != null)
        TextButton(
          onPressed: () => onChanged(null),
          child: const Text('كل التواريخ'),
        ),
    ],
  );
}
