import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/session_models.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/draft_guard.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _form = GlobalKey<FormState>();
  final _store = TextEditingController(), _value = TextEditingController();
  bool _initialized = false, _wholesale = true, _confirm = true, _dirty = false;
  ProfitMethod _method = ProfitMethod.costPercent;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final settings = SessionScope.of(context).settings;
    _store.text = settings.storeName;
    _value.text = formatMoney(settings.profitValue);
    _wholesale = settings.wholesaleEnabled;
    _confirm = settings.confirmExit;
    _method = settings.profitMethod;
    _initialized = true;
  }

  @override
  void dispose() {
    _store.dispose();
    _value.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    try {
      SessionScope.of(context).saveSettings(
        AppSettings(
          storeName: _store.text.trim(),
          currency: 'ر.ي',
          wholesaleEnabled: _wholesale,
          confirmExit: _confirm,
          profitMethod: _method,
          profitValue: parsePrice(_value.text)!,
        ),
      );
      setState(() => _dirty = false);
      showMessage(context, 'تم حفظ الإعدادات لهذه الجلسة');
    } catch (e) {
      showMessage(context, errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return DraftGuard(
      dirty: _dirty,
      enabled: s.settings.confirmExit,
      child: Scaffold(
        appBar: AppBar(title: const Text('الإعدادات')),
        body: Form(
          key: _form,
          child: PageBody(
            children: [
              if (!s.canManage) const ViewerNotice(),
              const SectionTitle(title: 'إعدادات المتجر'),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _store,
                        enabled: s.canManage,
                        maxLength: 50,
                        decoration: const InputDecoration(
                          labelText: 'اسم المتجر',
                        ),
                        onChanged: (_) => setState(() => _dirty = true),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'أدخل اسم المتجر'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.payments_outlined,
                          color: AppColors.gold,
                        ),
                        title: Text('العملة: الريال اليمني (ر.ي)'),
                        subtitle: Text(
                          'تُعرض جميع الحسابات والتقارير بالريال اليمني فقط.',
                        ),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('أسعار الجملة والتجزئة'),
                        subtitle: const Text(
                          'إظهار سعر الجملة دون حذف قيمه السابقة',
                        ),
                        value: _wholesale,
                        onChanged: !s.canManage
                            ? null
                            : (v) => setState(() {
                                _wholesale = v;
                                _dirty = true;
                              }),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(),
              const SectionTitle(title: 'طريقة الربح الافتراضية'),
              const SizedBox(height: 16),
              DropdownButtonFormField<ProfitMethod>(
                initialValue: _method,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'طريقة الحساب'),
                items: ProfitMethod.values
                    .map(
                      (m) => DropdownMenuItem(value: m, child: Text(m.label)),
                    )
                    .toList(),
                onChanged: !s.canManage
                    ? null
                    : (v) => setState(() {
                        _method = v!;
                        _dirty = true;
                      }),
              ),
              const SizedBox(height: 16),
              PriceInput(
                controller: _value,
                label: _method == ProfitMethod.fixed
                    ? 'مبلغ الربح الافتراضي'
                    : 'نسبة الربح الافتراضية %',
                enabled: s.canManage,
                onChanged: (_) => setState(() => _dirty = true),
              ),
              const Text(
                'تُستخدم القيم الافتراضية عند فتح حاسبة الأسعار؛ لا تتغير أسعار المنتجات تلقائياً.',
                style: TextStyle(fontSize: 12, color: AppColors.mint),
              ),
              const Divider(),
              const SectionTitle(title: 'إعدادات عامة'),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('تأكيد مغادرة النماذج'),
                value: _confirm,
                onChanged: !s.canManage
                    ? null
                    : (v) => setState(() {
                        _confirm = v;
                        _dirty = true;
                      }),
              ),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.language),
                title: Text('العربية · RTL · خط ثمانية'),
                subtitle: Text('دقة الأسعار: 3 منازل عشرية'),
              ),
              if (s.canManage)
                FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('حفظ الإعدادات'),
                ),
              const Divider(),
              Row(
                children: [
                  const Expanded(child: SectionTitle(title: 'وحدات القياس')),
                  if (s.canManage)
                    IconButton(
                      tooltip: 'إضافة وحدة',
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const UnitEditorDialog(),
                      ),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                ],
              ),
              const Text(
                'المرجع: جرام للوزن، لتر للحجم، وعلبة للعبوات. المعامل = عدد الوحدات المرجعية. معاملات العبوات تجريبية ويمكن تعديلها.',
                style: TextStyle(fontSize: 12, color: AppColors.mint),
              ),
              const SizedBox(height: 12),
              ...s.units.map(
                (u) => Card(
                  child: ListTile(
                    title: Text(u.name),
                    subtitle: Text(
                      '${u.dimension} · المعامل ${formatMoney(u.factor)}',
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
              const SizedBox(height: 16),
              const UnitConverter(),
              const SizedBox(height: 20),
              const Text(
                'الإعدادات والبيانات تجريبية في الذاكرة لهذه الجلسة فقط، دون قاعدة بيانات أو خدمات خارجية.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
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
                items: ['وزن', 'حجم', 'عبوات']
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
                style: TextStyle(fontSize: 11),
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

class UnitConverter extends StatefulWidget {
  const UnitConverter({super.key});
  @override
  State<UnitConverter> createState() => _UnitConverterState();
}

class _UnitConverterState extends State<UnitConverter> {
  final _amount = TextEditingController(text: '1');
  String _from = 'كجم', _to = 'جرام';
  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    String result;
    try {
      final amount = parsePrice(_amount.text);
      result = amount == null
          ? 'أدخل كمية صحيحة'
          : '${formatMoney(s.convertUnits(amount, _from, _to))} $_to';
    } catch (_) {
      result = 'اختر وحدتين من نوع القياس نفسه';
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'حاسبة تحويل الوحدات',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'الكمية للتحويل'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _from,
              decoration: const InputDecoration(labelText: 'من وحدة'),
              items: s.units
                  .map(
                    (u) => DropdownMenuItem(value: u.name, child: Text(u.name)),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _from = v!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _to,
              decoration: const InputDecoration(labelText: 'إلى وحدة'),
              items: s.units
                  .map(
                    (u) => DropdownMenuItem(value: u.name, child: Text(u.name)),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _to = v!),
            ),
            const SizedBox(height: 16),
            Text(
              result,
              style: const TextStyle(
                color: AppColors.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
