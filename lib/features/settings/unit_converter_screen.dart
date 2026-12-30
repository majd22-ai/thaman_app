import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';

/// الواجهة 15: شاشة مستقلة لمحوّل الوحدات (فُصلت من الإعدادات).
class UnitConverterScreen extends StatefulWidget {
  const UnitConverterScreen({super.key});

  @override
  State<UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<UnitConverterScreen> {
  final _amount = TextEditingController(text: '1');
  String _from = 'كجم';
  String _to = 'جرام';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _swap() => setState(() {
    final tmp = _from;
    _from = _to;
    _to = tmp;
  });

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    String result;
    bool valid = true;
    try {
      final amount = parsePrice(_amount.text);
      if (amount == null) {
        result = 'أدخل كمية صحيحة';
        valid = false;
      } else {
        result = '${formatMoney(s.convertUnits(amount, _from, _to))} $_to';
      }
    } catch (_) {
      result = 'اختر وحدتين من نوع القياس نفسه';
      valid = false;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('محوّل الوحدات')),
      body: PageBody(
        children: [
          const SectionTitle(title: 'حاسبة تحويل الوحدات'),
          const SizedBox(height: 6),
          const Text(
            'حوّل الكميات بين وحدات القياس المتوافقة (الوزن، الحجم، العبوات، الطول).',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('converter-amount'),
                    controller: _amount,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'الكمية للتحويل',
                      prefixIcon: Icon(Icons.numbers),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey('converter-from-$_from'),
                    initialValue: _from,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'من وحدة'),
                    items: s.units
                        .map(
                          (u) => DropdownMenuItem(
                            value: u.name,
                            child: Text('${u.name} (${u.dimension})'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _from = v!),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: IconButton.outlined(
                      tooltip: 'تبديل الوحدتين',
                      onPressed: _swap,
                      icon: const Icon(
                        Icons.swap_vert,
                        color: AppColors.gold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey('converter-to-$_to'),
                    initialValue: _to,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'إلى وحدة'),
                    items: s.units
                        .map(
                          (u) => DropdownMenuItem(
                            value: u.name,
                            child: Text('${u.name} (${u.dimension})'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _to = v!),
                  ),
                ],
              ),
            ),
          ),
          Card(
            color: valid ? AppColors.cardElevated : AppColors.dangerSoft,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: valid ? AppColors.gold : AppColors.danger,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Text(
                    'الناتج',
                    style: TextStyle(
                      color: valid ? AppColors.muted : AppColors.danger,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    result,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: valid ? AppColors.gold : AppColors.white,
                      fontSize: valid ? 24 : 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
