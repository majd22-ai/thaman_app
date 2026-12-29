import 'package:flutter/material.dart';
import '../../services/session_scope.dart';
import '../../shared/widgets/product_tile.dart';
import '../../shared/widgets/section_title.dart';
import '../../shared/widgets/ui_helpers.dart';
import 'product_editor_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context),
        products = SessionScope.of(context).findProducts(_search.text);
    return PageBody(
      children: [
        Row(
          children: [
            const Expanded(child: SectionTitle(title: 'المنتجات')),
            if (s.canManage)
              FilledButton.icon(
                key: const Key('add-product'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const ProductEditorScreen(),
                  ),
                ),
                icon: const Icon(Icons.add),
                label: const Text('إضافة منتج'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('product-search'),
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'ابحث عن منتج',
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
        Text('${products.length} منتج'),
        const SizedBox(height: 12),
        if (!s.canManage) const ViewerNotice(),
        if (products.isEmpty)
          const EmptyState(
            title: 'لا توجد نتائج',
            message: 'جرّب اسماً آخر أو امسح البحث.',
          ),
        ...products.map((p) => ProductTile(product: p)),
      ],
    );
  }
}
