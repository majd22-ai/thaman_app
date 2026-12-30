import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/product.dart';
import '../../services/session_scope.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/draft_guard.dart';
import '../../shared/widgets/ui_helpers.dart';

class ProductEditorScreen extends StatefulWidget {
  final Product? product;
  const ProductEditorScreen({super.key, this.product});
  @override
  State<ProductEditorScreen> createState() => _ProductEditorScreenState();
}

class _ProductEditorScreenState extends State<ProductEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product?.name ?? '');
  late final _category = TextEditingController(
    text: widget.product?.category ?? '',
  );
  late final _type = TextEditingController(text: widget.product?.type ?? '');
  late final _unitsPerPack = TextEditingController(
    text: widget.product == null
        ? '1'
        : formatMoney(widget.product!.unitsPerPack),
  );
  late final _buy = TextEditingController(
    text: widget.product == null ? '' : formatMoney(widget.product!.buy),
  );
  late final _sell = TextEditingController(
    text: widget.product == null ? '' : formatMoney(widget.product!.sell),
  );
  late final _wholesale = TextEditingController(
    text: widget.product == null ? '' : formatMoney(widget.product!.wholesale),
  );
  String? _unit;
  bool _dirty = false;
  @override
  void initState() {
    super.initState();
    _unit = widget.product?.unit;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _category,
      _type,
      _unitsPerPack,
      _buy,
      _sell,
      _wholesale,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final s = SessionScope.of(context);
    try {
      final buy = parsePrice(_buy.text)!;
      final packQty = parsePrice(_unitsPerPack.text) ?? 1;
      if (packQty <= 0) {
        showMessage(context, 'عدد الوحدات داخل العبوة يجب أن يكون أكبر من صفر');
        return;
      }
      final unitCost = roundPrice(buy / packQty);
      final sell = parsePrice(_sell.text)!;
      final p = Product(
        id: widget.product?.id ?? s.newId(),
        shopId: s.settings.shopId,
        name: _name.text,
        category: _category.text.trim(),
        type: _type.text.trim(),
        unit: _unit!,
        unitsPerPack: packQty,
        buy: buy,
        unitCost: unitCost,
        sell: sell,
        wholesale: s.settings.wholesaleEnabled
            ? parsePrice(_wholesale.text)!
            : widget.product?.wholesale ?? sell,
        profitPercent: widget.product?.profitPercent,
        icon: widget.product?.icon ?? Icons.inventory_2_outlined,
        updatedAt: widget.product?.updatedAt,
      );
      s.saveProduct(p, isNew: widget.product == null);
      setState(() => _dirty = false);
      showMessage(context, 'تم حفظ المنتج');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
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
        appBar: AppBar(
          title: Text(widget.product == null ? 'إضافة منتج' : 'تعديل المنتج'),
        ),
        body: Form(
          key: _form,
          onChanged: () {
            if (!_dirty) setState(() => _dirty = true);
          },
          child: PageBody(
            children: [
              if (!s.canManage) const ViewerNotice(),
              TextFormField(
                controller: _name,
                enabled: s.canManage,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'اسم المنتج'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'أدخل اسم المنتج' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _category,
                enabled: s.canManage,
                maxLength: 50,
                decoration: const InputDecoration(
                  labelText: 'الصنف (اختياري)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _type,
                enabled: s.canManage,
                maxLength: 50,
                decoration: const InputDecoration(
                  labelText: 'النوع (اختياري)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _unit,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'وحدة القياس الأساسية'),
                items: s.units
                    .map(
                      (u) =>
                          DropdownMenuItem(value: u.name, child: Text(u.name)),
                    )
                    .toList(),
                onChanged: !s.canManage
                    ? null
                    : (v) => setState(() {
                        _unit = v;
                        _dirty = true;
                      }),
                validator: (v) => v == null ? 'اختر الوحدة' : null,
              ),
              const SizedBox(height: 16),
              PriceInput(
                controller: _unitsPerPack,
                label: 'عدد الوحدات داخل العبوة',
                enabled: s.canManage,
                onChanged: (_) => setState(() => _dirty = true),
              ),
              PriceInput(
                controller: _buy,
                label: 'إجمالي سعر الشراء (للمنتج أو العبوة)',
                enabled: s.canManage,
                onChanged: (_) => setState(() => _dirty = true),
              ),
              if (parsePrice(_buy.text) != null &&
                  (parsePrice(_unitsPerPack.text) ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Card(
                    color: AppColors.cardElevated,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Metric(
                        'تكلفة الوحدة الواحدة (محسوبة)',
                        '${formatMoney(roundPrice(parsePrice(_buy.text)! / parsePrice(_unitsPerPack.text)!))} ${s.settings.currency}',
                      ),
                    ),
                  ),
                ),
              PriceInput(
                controller: _sell,
                label: 'سعر بيع التجزئة للوحدة',
                enabled: s.canManage,
              ),
              if (s.settings.wholesaleEnabled)
                PriceInput(
                  controller: _wholesale,
                  label: 'سعر بيع الجملة للوحدة',
                  enabled: s.canManage,
                ),
              FilledButton.icon(
                onPressed: s.canManage ? _save : null,
                icon: const Icon(Icons.check),
                label: const Text('حفظ المنتج'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
