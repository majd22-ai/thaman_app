import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/session_models.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';
import 'unit_converter_screen.dart';

/// الواجهة 14: شاشة مستقلة لإدارة وحدات القياس (فُصلت من الإعدادات).
class UnitsScreen extends StatelessWidget {
  const UnitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('وحدات القياس')),
      body: PageBody(
        children: [
          Row(
            children: [
              const Expanded(child: SectionTitle(title: 'الوحدات المعتمدة')),
              if (s.canManage)
                FilledButton.icon(
                  key: const Key('add-unit'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const UnitEditorDialog(),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة وحدة'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'المرجع: جرام للوزن، لتر للحجم، حبة/علبة للعبوات، ومتر للطول. المعامل = عدد الوحدات المرجعية داخل الوحدة.',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          if (!s.canManage) const ViewerNotice(),
          ...s.units.map(
            (u) => Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.deep,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.straighten_outlined,
                    color: AppColors.gold,
                    size: 20,
                  ),
                ),
                title: Text(
                  u.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${u.dimension} · المعامل ${formatMoney(u.factor)}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                trailing: s.canManage
                    ? IconButton(
                        tooltip: 'تعديل معامل ${u.name}',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => UnitEditorDialog(unit: u),
                        ),
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const UnitConverterScreen(),
              ),
            ),
            icon: const Icon(Icons.swap_horiz, color: AppColors.gold),
            label: const Text('فتح محوّل الوحدات'),
          ),
        ],
      ),
    );
  }
}

class UnitEditorDialog extends StatefulWidget {
  final MeasurementUnit? unit;
  const UnitEditorDialog({super.key, this.unit});

  @override
  State<UnitEditorDialog> createState() => _UnitEditorDialogState();
}

class _UnitEditorDialogState extends State<UnitEditorDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.unit?.name ?? '');
  late final _factor = TextEditingController(
    text: widget.unit == null ? '' : formatMoney(widget.unit!.factor),
  );
  late String _dimension = widget.unit?.dimension ?? 'وزن';

  @override
  void dispose() {
    _name.dispose();
    _factor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return AlertDialog(
      title: Text(widget.unit == null ? 'إضافة وحدة' : 'تعديل معامل التحويل'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                enabled: s.canManage && widget.unit == null,
                maxLength: 30,
                decoration: const InputDecoration(labelText: 'اسم الوحدة'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'أدخل اسم الوحدة' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _dimension,
                decoration: const InputDecoration(labelText: 'نوع القياس'),
                items: const ['وزن', 'حجم', 'عبوات', 'طول']
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: !s.canManage || widget.unit != null
                    ? null
                    : (v) => setState(() => _dimension = v!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _factor,
                enabled: s.canManage,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'معامل التحويل إلى المرجع',
                  helperText: 'مثال: كجم = 1000 جرام',
                ),
                validator: (v) =>
                    parsePrice(v ?? '') == null || parsePrice(v ?? '')! <= 0
                    ? 'أدخل معاملاً موجباً حتى 3 منازل'
                    : null,
              ),
              const SizedBox(height: 12),
              const Text(
                'لا يؤدي تغيير المعامل إلى تغيير أسعار المنتجات.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: !s.canManage
              ? null
              : () {
                  if (!_form.currentState!.validate()) return;
                  try {
                    final unit = MeasurementUnit(
                      _name.text,
                      _dimension,
                      parsePrice(_factor.text)!,
                    );
                    if (widget.unit == null) {
                      s.addUnit(unit);
                    } else {
                      s.updateUnit(unit);
                    }
                    Navigator.pop(context);
                  } catch (e) {
                    showMessage(context, errorMessage(e));
                  }
                },
          child: const Text('حفظ الوحدة'),
        ),
      ],
    );
  }
}
