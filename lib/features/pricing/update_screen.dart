
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../models/product.dart';
import '../../services/product_service.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/field_label.dart';

class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key});

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  final _buyController = TextEditingController();
  final _sellController = TextEditingController();
  final _service = ProductService();

  String? _selectedProductId;
  late Future<List<Product>> _productsFuture;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _productsFuture = _service.getAll();
  }

  @override
  void dispose() {
    _buyController.dispose();
    _sellController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final buy = double.tryParse(_buyController.text.trim());
    final sell = double.tryParse(_sellController.text.trim());

    if (_selectedProductId == null || buy == null || sell == null) {
      _showMessage('يرجى ملء جميع الحقول بشكل صحيح');
      return;
    }

    if (buy < 0 || sell < 0) {
      _showMessage('لا يمكن إدخال أسعار سالبة');
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _service.updatePrice(
        id: _selectedProductId!,
        buy: buy,
        sell: sell,
      );

      if (!mounted) return;

      setState(() {
        _productsFuture = _service.getAll();
        _selectedProductId = null;
        _isSaving = false;
      });

      _buyController.clear();
      _sellController.clear();

      _showMessage(
        'تم تحديث السعر بنجاح',
        backgroundColor: AppColors.card2,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isSaving = false);
      _showMessage('حدث خطأ أثناء تحديث السعر');
    }
  }

  void _showMessage(String message, {Color? backgroundColor}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Product>>(
      future: _productsFuture,
      builder: (context, snapshot) {
        final products = snapshot.data ?? [];

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const AppHeader(),
            const SizedBox(height: 28),
            const SectionTitle(title: 'تحديث الأسعار'),
            const SizedBox(height: 9),
            const Text(
              'تسجيل سعر الشراء والبيع الجديد للمنتج',
              style: TextStyle(color: AppColors.gray),
            ),
            const SizedBox(height: 25),

            const FieldLabel(title: 'اختر المنتج'),

            if (snapshot.connectionState == ConnectionState.waiting)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(
                    color: AppColors.gold,
                  ),
                ),
              )
            else if (snapshot.hasError)
              const Text(
                'تعذر تحميل المنتجات',
                style: TextStyle(color: Colors.redAccent),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _selectedProductId,
                dropdownColor: AppColors.card,
                style: const TextStyle(color: AppColors.white),
                decoration: _fieldDecoration('المنتج'),
                items: products.map((p) {
                  return DropdownMenuItem<String>(
                    value: p.id,
                    child: Text(p.name),
                  );
                }).toList(),
                onChanged: _isSaving
                    ? null
                    : (id) {
                        setState(() => _selectedProductId = id);
                      },
              ),

            const SizedBox(height: 20),
            const FieldLabel(title: 'سعر الشراء من المورد'),
            TextField(
              controller: _buyController,
              enabled: !_isSaving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(color: AppColors.white),
              decoration: _fieldDecoration('أدخل سعر الشراء'),
            ),

            const SizedBox(height: 20),
            const FieldLabel(title: 'سعر البيع للزبون'),
            TextField(
              controller: _sellController,
              enabled: !_isSaving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(color: AppColors.white),
              decoration: _fieldDecoration('أدخل سعر البيع'),
            ),

            const SizedBox(height: 30),
            ElevatedButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.bg,
                      ),
                    )
                  : const Icon(Icons.save),
              label: Text(
                _isSaving ? 'جارٍ الحفظ...' : 'حفظ الأسعار',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.bg,
                padding: const EdgeInsets.all(17),
              ),
            ),
          ],
        );
      },
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.gray),
      filled: true,
      fillColor: AppColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
    );
  }
}
