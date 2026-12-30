import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/product.dart';
import '../../models/session_models.dart';
import '../../services/pricing_calculator.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/draft_guard.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';

class UpdateScreen extends StatefulWidget {
  final String? productId;
  final bool standalone;
  const UpdateScreen({super.key, this.productId, this.standalone = false});
  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  final _form = GlobalKey<FormState>();
  final _search = TextEditingController(),
      _buy = TextEditingController(),
      _sell = TextEditingController(),
      _wholesale = TextEditingController(),
      _quantity = TextEditingController(text: '1'),
      _value = TextEditingController();
  String? _selected;
  Product? _loaded;
  bool _initialized = false, _dirty = false, _saving = false;
  bool _calculatorDirty = false;
  int _selectionVersion = 0;
  ProfitMethod _method = ProfitMethod.costPercent;
  PurchaseMethod _purchaseMethod = PurchaseMethod.pack;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = SessionScope.of(context);
    if (!_calculatorDirty) {
      _method = s.settings.profitMethod;
      final value = formatMoney(s.settings.profitValue);
      if (_value.text != value) _value.text = value;
    }
    if (!_initialized) {
      _initialized = true;
      _method = s.settings.profitMethod;
      _value.text = formatMoney(s.settings.profitValue);
      _selected = widget.productId;
      if (_selected != null) _load(s.product(_selected!));
    } else if (_selected != null && !_dirty && !_saving) {
      final p = s.product(_selected!);
      if (p != null &&
          (p.buy != _loaded?.buy ||
              p.sell != _loaded?.sell ||
              p.wholesale != _loaded?.wholesale)) {
        _load(p);
      }
    }
  }

  void _load(Product? p) {
    _loaded = p;
    _buy.text = p == null ? '' : formatMoney(p.buy);
    _sell.text = p == null ? '' : formatMoney(p.sell);
    _wholesale.text = p == null ? '' : formatMoney(p.wholesale);
    _quantity.text = p == null
        ? '1'
        : formatMoney(_purchaseMethod == PurchaseMethod.pack ? p.unitsPerPack : 1);
    _dirty = false;
  }

  @override
  void dispose() {
    for (final c in [_search, _buy, _sell, _wholesale, _quantity, _value]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _select(String? id) async {
    final s = SessionScope.of(context);
    if (id == _selected) return;
    final leave = await allowDiscard(context, _dirty, s.settings.confirmExit);
    if (!mounted) return;
    if (!leave) {
      setState(() => _selectionVersion++);
      return;
    }
    setState(() {
      _selected = id;
      _load(id == null ? null : s.product(id));
    });
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_selected == null) {
      showMessage(context, 'اختر منتجاً أولاً');
      return;
    }
    final s = SessionScope.of(context);
    setState(() => _saving = true);
    try {
      final totalBuy = parsePrice(_buy.text)!, sell = parsePrice(_sell.text)!;
      final qty = parsePrice(_quantity.text);
      if (qty == null || qty <= 0) {
        showMessage(
          context,
          _purchaseMethod == PurchaseMethod.pack
              ? 'أدخل عدد وحدات داخل العبوة أكبر من صفر'
              : 'أدخل عدد حبات مشترى أكبر من صفر',
        );
        return;
      }
      final profitValue =
          parsePrice(_value.text) ?? s.settings.profitValue;
      final old = s.product(_selected!);
      if (old == null) throw StateError('المنتج لم يعد موجوداً');
      final wholesale = s.settings.wholesaleEnabled
          ? parsePrice(_wholesale.text)!
          : old.wholesale;
      final unitCost = _purchaseMethod == PurchaseMethod.pack
          ? PricingCalculator.unitCostForPack(
              totalPrice: totalBuy,
              unitsPerPack: qty,
            )
          : PricingCalculator.unitCostForPieces(
              totalPrice: totalBuy,
              pieceCount: qty,
            );
      if (old.buy == totalBuy &&
          old.unitCost == unitCost &&
          old.sell == sell &&
          old.wholesale == wholesale) {
        showMessage(context, 'لم تتغير الأسعار');
        return;
      }
      s.updateProductPricing(
        id: _selected!,
        purchaseMethod: _purchaseMethod,
        quantity: qty,
        totalPurchaseAmount: totalBuy,
        profitMethod: _method,
        profitValue: profitValue,
        sell: sell,
        wholesale: wholesale,
      );
      if (!mounted) return;
      setState(() => _load(s.product(_selected!)));
      showMessage(context, 'تم تحديث الأسعار وإضافتها إلى السجل');
    } catch (e) {
      if (mounted) showMessage(context, errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  double? get _unitCost {
    final totalBuy = parsePrice(_buy.text), qty = parsePrice(_quantity.text);
    if (totalBuy == null || qty == null || qty <= 0) return null;
    try {
      return _purchaseMethod == PurchaseMethod.pack
          ? PricingCalculator.unitCostForPack(
              totalPrice: totalBuy,
              unitsPerPack: qty,
            )
          : PricingCalculator.unitCostForPieces(
              totalPrice: totalBuy,
              pieceCount: qty,
            );
    } catch (_) {
      return null;
    }
  }

  double? get _suggested {
    final cost = _unitCost, value = parsePrice(_value.text);
    if (cost == null || value == null) return null;
    try {
      return PricingCalculator.sellingPrice(cost, _method, value);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context),
        p = _selected == null ? null : s.product(_selected!);
    final matches = s.findProducts(_search.text);
    final dropdownItems = <Product>[
      ...matches,
      if (p != null && !matches.any((m) => m.id == p.id)) p,
    ];
    final editable = s.canManage && !_saving && p != null;
    final unitCost = _unitCost,
        sell = parsePrice(_sell.text),
        wholesale = parsePrice(_wholesale.text);
    final body = Form(
      key: _form,
      child: PageBody(
        children: [
          const SectionTitle(title: 'تحديث الأسعار'),
          const SizedBox(height: 8),
          const Text('أسعار دقيقة حتى ثلاث منازل عشرية، لكل وحدة من المنتج.'),
          const SizedBox(height: 20),
          if (!s.canManage) const ViewerNotice(),
          TextField(
            key: const Key('pricing-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'ابحث عن المنتج بالاسم',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح البحث',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey(
              'pricing-product-$_selected-${dropdownItems.length}-$_selectionVersion',
            ),
            initialValue: p?.id,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'اختر المنتج'),
            items: dropdownItems
                .map((item) => DropdownMenuItem(value: item.id, child: Text(item.name)))
                .toList(),
            onChanged: _saving ? null : _select,
          ),
          const SizedBox(height: 18),
          if (p == null)
            const EmptyState(
              title: 'اختر منتجاً',
              message: 'ابحث بالاسم أو اختر منتجاً لعرض أسعاره الحالية.',
              icon: Icons.price_change_outlined,
            )
          else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Metric('الأسعار الحالية · ${p.unit}', s.settings.currency),
                    Metric('شراء', formatMoney(p.buy)),
                    Metric('تكلفة الوحدة', formatMoney(p.unitCost)),
                    Metric('تجزئة', formatMoney(p.sell)),
                    if (s.settings.wholesaleEnabled)
                      Metric('جملة', formatMoney(p.wholesale)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<PurchaseMethod>(
              key: const Key('purchase-method-toggle'),
              segments: const [
                ButtonSegment(
                  value: PurchaseMethod.pack,
                  icon: Icon(Icons.inventory_2_outlined),
                  label: Text('بوحدة التعبئة'),
                ),
                ButtonSegment(
                  value: PurchaseMethod.piece,
                  icon: Icon(Icons.looks_one_outlined),
                  label: Text('بالعدد (الحبة)'),
                ),
              ],
              selected: {_purchaseMethod},
              onSelectionChanged: !editable
                  ? null
                  : (selection) => setState(() {
                      _purchaseMethod = selection.first;
                      _quantity.text = _purchaseMethod == PurchaseMethod.pack
                          ? formatMoney(p.unitsPerPack)
                          : '1';
                      _dirty = true;
                    }),
            ),
            const SizedBox(height: 16),
            PriceInput(
              key: ValueKey(
                _purchaseMethod == PurchaseMethod.pack
                    ? 'pricing-pack-units'
                    : 'pricing-piece-count',
              ),
              controller: _quantity,
              label: _purchaseMethod == PurchaseMethod.pack
                  ? 'عدد الوحدات داخل العبوة (${p.unit})'
                  : 'عدد الحبات المشتراة',
              enabled: editable,
              onChanged: (_) => setState(() => _dirty = true),
            ),
            PriceInput(
              key: const Key('pricing-buy'),
              controller: _buy,
              label: _purchaseMethod == PurchaseMethod.pack
                  ? 'إجمالي سعر شراء العبوة'
                  : 'إجمالي مبلغ الشراء',
              enabled: editable,
              onChanged: (_) => setState(() => _dirty = true),
            ),
            if (unitCost != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Metric(
                      'تكلفة الوحدة المحسوبة',
                      '${formatMoney(unitCost)} ${s.settings.currency}',
                    ),
                  ),
                ),
              ),
            PriceInput(
              key: const Key('pricing-sell'),
              controller: _sell,
              label: 'سعر التجزئة الجديد',
              enabled: editable,
              onChanged: (_) => setState(() => _dirty = true),
            ),
            if (s.settings.wholesaleEnabled)
              PriceInput(
                key: const Key('pricing-wholesale'),
                controller: _wholesale,
                label: 'سعر الجملة الجديد',
                enabled: editable,
                onChanged: (_) => setState(() => _dirty = true),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Text(
                      'معاينة الربح لكل وحدة',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Metric(
                      'تكلفة الوحدة',
                      unitCost == null
                          ? '—'
                          : '${formatMoney(unitCost)} ${s.settings.currency}',
                    ),
                    Metric(
                      'ربح التجزئة',
                      unitCost == null || sell == null
                          ? '—'
                          : '${formatMoney(sell - unitCost)} ${s.settings.currency}',
                    ),
                    Metric(
                      'الهامش من سعر البيع',
                      unitCost == null || sell == null || sell == 0
                          ? 'غير معرّف'
                          : '${((sell - unitCost) / sell * 100).toStringAsFixed(3)}%',
                    ),
                    Metric(
                      'النسبة من التكلفة',
                      unitCost == null || sell == null || unitCost == 0
                          ? 'غير معرّفة'
                          : '${((sell - unitCost) / unitCost * 100).toStringAsFixed(3)}%',
                    ),
                    if (s.settings.wholesaleEnabled)
                      Metric(
                        'ربح الجملة',
                        unitCost == null || wholesale == null
                            ? '—'
                            : '${formatMoney(wholesale - unitCost)} ${s.settings.currency}',
                      ),
                    if (unitCost != null &&
                        ((sell != null && sell < unitCost) ||
                            (s.settings.wholesaleEnabled &&
                                wholesale != null &&
                                wholesale < unitCost)))
                      Container(
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.dangerSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.danger),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: AppColors.danger,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'تنبيه: يوجد سعر بيع أقل من تكلفة الوحدة.',
                                style: TextStyle(
                                  color: AppColors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (s.canManage) ...[
              const SizedBox(height: 10),
              ExpansionTile(
                initiallyExpanded: true,
                title: const Text('حاسبة سعر البيع'),
                subtitle: const Text('اختر الطريقة ثم طبّق السعر المقترح'),
                children: [
                  DropdownButtonFormField<ProfitMethod>(
                    key: ValueKey(_method),
                    initialValue: _method,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'طريقة احتساب الربح',
                    ),
                    items: ProfitMethod.values
                        .map(
                          (m) =>
                              DropdownMenuItem(value: m, child: Text(m.label)),
                        )
                        .toList(),
                    onChanged: editable
                        ? (v) => setState(() {
                            _method = v!;
                            _calculatorDirty = true;
                          })
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _value,
                    enabled: editable,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: _method == ProfitMethod.fixed
                          ? 'مبلغ الربح'
                          : 'نسبة الربح %',
                    ),
                    onChanged: (_) => setState(() => _calculatorDirty = true),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _suggested == null
                        ? 'أدخل تكلفة وقيمة صحيحتين؛ هامش البيع أقل من 100%.'
                        : 'سعر البيع المقترح: ${formatMoney(_suggested!)} ${s.settings.currency}',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: !editable || _suggested == null
                            ? null
                            : () => setState(() {
                                _sell.text = formatMoney(_suggested!);
                                _dirty = true;
                              }),
                        child: const Text('تطبيق على التجزئة'),
                      ),
                      if (s.settings.wholesaleEnabled)
                        OutlinedButton(
                          onPressed: !editable || _suggested == null
                              ? null
                              : () => setState(() {
                                  _wholesale.text = formatMoney(_suggested!);
                                  _dirty = true;
                                }),
                          child: const Text('تطبيق على الجملة'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('save-prices'),
                onPressed: editable ? _save : null,
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الأسعار'),
              ),
              const SizedBox(height: 12),
              if (_dirty)
                TextButton(
                  onPressed: !editable
                      ? null
                      : () async {
                          if (await allowDiscard(
                                context,
                                true,
                                s.settings.confirmExit,
                              ) &&
                              mounted) {
                            setState(() => _load(s.product(_selected!)));
                          }
                        },
                  child: const Text('استعادة الأسعار الحالية'),
                ),
            ],
          ],
        ],
      ),
    );
    return widget.standalone
        ? DraftGuard(
            dirty: _dirty,
            enabled: s.settings.confirmExit,
            child: Scaffold(
              appBar: AppBar(title: const Text('أسعار المنتج')),
              body: body,
            ),
          )
        : body;
  }
}
