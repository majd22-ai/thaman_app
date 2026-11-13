
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../models/product.dart';
import '../../services/product_service.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/product_tile.dart';
import '../../shared/widgets/section_title.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _service = ProductService();

  List<Product> _products = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    try {
      final all = await _service.getAll();

      if (!mounted) return;

      setState(() {
        _products = all;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _onSearch(String value) async {
    try {
      final results = await _service.search(value);

      if (!mounted) return;

      setState(() {
        _products = results;
      });
    } catch (e) {
      if (!mounted) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const AppHeader(),
        const SizedBox(height: 28),

        const SectionTitle(title: 'المنتجات'),
        const SizedBox(height: 16),

        TextField(
          onChanged: _onSearch,
          style: const TextStyle(color: AppColors.white),
          decoration: InputDecoration(
            hintText: 'ابحث عن منتج...',
            hintStyle: const TextStyle(color: AppColors.gray),
            prefixIcon: const Icon(
              Icons.search,
              color: AppColors.gold,
            ),
            filled: true,
            fillColor: AppColors.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: BorderSide.none,
            ),
          ),
        ),

        const SizedBox(height: 18),

        if (_isLoading)
          const Center(
            child: CircularProgressIndicator(
              color: AppColors.gold,
            ),
          )
        else if (_products.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'لا توجد منتجات بهذا الاسم',
              style: TextStyle(color: AppColors.gray),
            ),
          )
        else
          ..._products.map(
            (p) => ProductTile(product: p),
          ),
      ],
    );
  }
}
