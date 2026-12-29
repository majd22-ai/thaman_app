import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/services/product_service.dart';

void main() {
  test(
    'rejects negative and non-finite prices without changing a product',
    () async {
      final service = ProductService();
      final before = await service.getById('p1');
      await expectLater(
        service.updatePrice(id: 'p1', buy: -1, sell: 10),
        throwsArgumentError,
      );
      await expectLater(
        service.updatePrice(id: 'p1', buy: double.nan, sell: 10),
        throwsArgumentError,
      );
      expect((await service.getById('p1'))!.buy, before!.buy);
    },
  );
  test('search normalizes Arabic letters and surrounding whitespace', () async {
    final results = await ProductService().search('  ارز  ');
    expect(results.map((p) => p.id), ['p1']);
  });
}
