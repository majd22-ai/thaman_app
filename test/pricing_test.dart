import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/core/utils/formatters.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/services/pricing_calculator.dart';
import 'package:thaman_app/services/product_service.dart';

void main() {
  test(
    'currency is locked to Yemeni Rial and renaming does not rewrite history',
    () async {
      final s = ProductService();
      await s.updatePrice(id: 'p1', buy: 0, sell: 0, wholesale: 0);
      expect(
        () => s.saveSettings(const AppSettings(currency: 'ج.س')),
        throwsArgumentError,
      );
      s.saveProduct(s.product('p1')!.copyWith(name: 'أرز محلي'));
      expect(s.settings.currency, 'ر.ي');
      expect(s.history.single.currency, 'ر.ي');
      expect(s.history.single.after.name, 'أرز');
      expect(s.product('p1')!.profit.isFinite, isTrue);
      await s.updatePrice(id: 'p1', buy: 0, sell: 0, wholesale: 0);
      expect(s.history.length, 1);
    },
  );
  test(
    'duplicate names missing ids and invalid precision leave data unchanged',
    () async {
      final s = ProductService();
      expect(
        () => s.saveProduct(s.product('p1')!.copyWith(name: 'سكر')),
        throwsArgumentError,
      );
      await expectLater(
        s.updatePrice(id: 'missing', buy: 10, sell: 20),
        throwsArgumentError,
      );
      await expectLater(
        s.updatePrice(id: 'p1', buy: 1.2345, sell: 20),
        throwsArgumentError,
      );
      expect(s.history, isEmpty);
      expect(s.product('p1')!.buy, 12000);
    },
  );
  test('three profit methods distinguish markup from sale margin', () {
    expect(PricingCalculator.sellingPrice(100, ProfitMethod.fixed, 20), 120);
    expect(
      PricingCalculator.sellingPrice(100, ProfitMethod.costPercent, 20),
      120,
    );
    expect(
      PricingCalculator.sellingPrice(100, ProfitMethod.salePercent, 20),
      125,
    );
    expect(
      () => PricingCalculator.sellingPrice(100, ProfitMethod.salePercent, 100),
      throwsArgumentError,
    );
  });
  test('accepts Arabic decimals and rejects hidden invalid precision', () {
    expect(parsePrice('١٢٫٣٤٥'), 12.345);
    for (final invalid in [
      'NaN',
      'Infinity',
      '-1',
      '1.2345',
      '1e3',
      '',
      '1,2.3',
    ]) {
      expect(parsePrice(invalid), isNull, reason: invalid);
    }
    expect(parsePrice('0'), 0);
  });
  test('price history retains snapshots after edits and deletion', () async {
    final s = ProductService();
    await s.updatePrice(id: 'p1', buy: 100, sell: 125, wholesale: 120);
    s.saveProduct(s.product('p1')!.copyWith(name: 'أرز جديد'));
    await s.delete('p1');
    expect(s.history.single.before.buy, 12000);
    expect(s.history.single.after.sell, 125);
    expect(s.history.single.after.wholesale, 120);
    expect(s.history.single.after.name, 'أرز');
    expect(s.history.single.userId, 'u1');
    expect(s.filterHistory(query: 'ارز').length, 1);
  });
  test('viewer cannot mutate through the repository or settings', () async {
    final s = ProductService();
    s.selectUser('u2');
    await expectLater(
      s.updatePrice(id: 'p1', buy: 1, sell: 2),
      throwsStateError,
    );
    await expectLater(s.delete('p1'), throwsStateError);
    expect(() => s.saveSettings(const AppSettings()), throwsStateError);
    expect(
      () => s.saveUser(
        const AppUser(id: 'u3', name: 'جديد', role: UserRole.manager),
        isNew: true,
      ),
      throwsStateError,
    );
    expect(s.products.length, 6);
    expect(s.history, isEmpty);
  });
  test('date filters include the entire last day and exclude the next', () {
    expect(
      inDateRange(
        DateTime(2026, 11, 13, 23, 59),
        DateTime(2026, 11, 13),
        DateTime(2026, 11, 13),
      ),
      isTrue,
    );
    expect(
      inDateRange(DateTime(2026, 11, 14), null, DateTime(2026, 11, 13)),
      isFalse,
    );
  });
  test('units convert within dimensions and reject incompatible types', () {
    final s = ProductService();
    expect(s.convertUnits(2.5, 'كجم', 'جرام'), 2500);
    expect(() => s.convertUnits(1, 'كجم', 'لتر'), throwsArgumentError);
    expect(
      () => s.addUnit(const MeasurementUnit('وحدة', 'وزن', 0)),
      throwsArgumentError,
    );
    expect(() => s.deleteUser('u1'), throwsStateError);
  });
}
