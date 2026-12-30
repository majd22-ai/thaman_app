import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/session_models.dart';
import '../../services/pricing_calculator.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';

/// نتيجة اختيار سعر مقترح من حاسبة سعر البيع لتطبيقه على التجزئة أو الجملة.
class CalculatedPriceResult {
  final double price;
  final bool forWholesale;
  final ProfitMethod method;
  final double value;
  const CalculatedPriceResult({
    required this.price,
    required this.forWholesale,
    required this.method,
    required this.value,
  });
}

/// الواجهة 8: شاشة مستقلة لحاسبة سعر البيع والربح (فُصلت من شاشة تحديث الأسعار).
class PriceCalculatorScreen extends StatefulWidget {
  final double? initialUnitCost;
  final ProfitMethod? initialMethod;
  final double? initialValue;
  final String? productName;
  final bool allowApply;

  const PriceCalculatorScreen({
    super.key,
    this.initialUnitCost,
    this.initialMethod,
    this.initialValue,
    this.productName,
    this.allowApply = false,
  });

  @override
  State<PriceCalculatorScreen> createState() => _PriceCalculatorScreenState();
}

class _PriceCalculatorScreenState extends State<PriceCalculatorScreen> {
  final _cost = TextEditingController();
  final _value = TextEditingController();
  ProfitMethod _method = ProfitMethod.costPercent;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final s = SessionScope.of(context);
    _method = widget.initialMethod ?? s.settings.profitMethod;
    _value.text = formatMoney(widget.initialValue ?? s.settings.profitValue);
    if (widget.initialUnitCost != null) {
      _cost.text = formatMoney(widget.initialUnitCost!);
    }
  }

  @override
  void dispose() {
    _cost.dispose();
    _value.dispose();
    super.dispose();
  }

  double? get _suggested {
    final cost = parsePrice(_cost.text);
    final value = parsePrice(_value.text);
    if (cost == null || value == null) return null;
    try {
      return PricingCalculator.sellingPrice(cost, _method, value);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final cost = parsePrice(_cost.text);
    final suggested = _suggested;
    final profit = cost != null && suggested != null ? suggested - cost : null;
    final margin = suggested != null && suggested > 0 && profit != null
        ? profit / suggested * 100
        : null;
    final markup = cost != null && cost > 0 && profit != null
        ? profit / cost * 100
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة سعر البيع')),
      body: PageBody(
        children: [
          SectionTitle(
            title: widget.productName == null
                ? 'حساب سعر البيع والربح'
                : 'حاسبة سعر البيع · ${widget.productName}',
          ),
          const SizedBox(height: 6),
          const Text(
            'أدخل تكلفة الوحدة وطريقة الاحتساب لمعرفة السعر المقترح وهامش الربح بدقة.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PriceInput(
                    key: const Key('calc-cost'),
                    controller: _cost,
                    label: 'تكلفة الوحدة الواحدة (${s.settings.currency})',
                    onChanged: (_) => setState(() {}),
                  ),
                  DropdownButtonFormField<ProfitMethod>(
                    key: ValueKey('calc-method-$_method'),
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
                    onChanged: (v) => setState(() => _method = v!),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('calc-value'),
                    controller: _value,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: _method == ProfitMethod.fixed
                          ? 'مبلغ الربح (${s.settings.currency})'
                          : 'نسبة الربح %',
                      helperText: _method == ProfitMethod.salePercent
                          ? 'يجب أن تكون أقل من 100%'
                          : 'أدخل رقماً غير سالب',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
          Card(
            color: AppColors.cardElevated,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'النتيجة المقترحة',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.gold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    suggested == null
                        ? 'أدخل تكلفة وقيمة صحيحتين؛ هامش البيع يجب أن يكون أقل من 100%.'
                        : 'سعر البيع المقترح: ${formatMoney(suggested)} ${s.settings.currency}',
                    style: TextStyle(
                      fontSize: suggested == null ? 13 : 20,
                      fontWeight: FontWeight.w800,
                      color: suggested == null
                          ? AppColors.muted
                          : AppColors.white,
                    ),
                  ),
                  if (suggested != null && profit != null) ...[
                    const Divider(),
                    Metric(
                      'ربح الوحدة',
                      '${formatMoney(profit)} ${s.settings.currency}',
                    ),
                    Metric(
                      'هامش الربح من سعر البيع',
                      margin == null
                          ? 'غير معرّف'
                          : '${margin.toStringAsFixed(3)}%',
                    ),
                    Metric(
                      'النسبة من التكلفة',
                      markup == null
                          ? 'غير معرّفة'
                          : '${markup.toStringAsFixed(3)}%',
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (widget.allowApply && s.canManage) ...[
            const SizedBox(height: 6),
            FilledButton.icon(
              key: const Key('calc-apply-retail'),
              onPressed: suggested == null
                  ? null
                  : () => Navigator.pop(
                      context,
                      CalculatedPriceResult(
                        price: suggested,
                        forWholesale: false,
                        method: _method,
                        value: parsePrice(_value.text) ?? s.settings.profitValue,
                      ),
                    ),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('تطبيق على التجزئة'),
            ),
            if (s.settings.wholesaleEnabled) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('calc-apply-wholesale'),
                onPressed: suggested == null
                    ? null
                    : () => Navigator.pop(
                        context,
                        CalculatedPriceResult(
                          price: suggested,
                          forWholesale: true,
                          method: _method,
                          value:
                              parsePrice(_value.text) ?? s.settings.profitValue,
                        ),
                      ),
                icon: const Icon(Icons.layers_outlined),
                label: const Text('تطبيق على الجملة'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
