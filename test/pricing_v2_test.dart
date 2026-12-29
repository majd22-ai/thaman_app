import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/services/pricing_calculator.dart';
import 'package:thaman_app/services/product_service.dart';

void main() {
  group('PricingCalculator v2 (pack & piece)', () {
    test('calculates unit cost for pack purchase', () {
      expect(
        PricingCalculator.unitCostForPack(totalPrice: 24000, unitsPerPack: 12),
        2000,
      );
    });

    test('calculates unit cost for piece purchase', () {
      expect(
        PricingCalculator.unitCostForPieces(totalPrice: 2000, pieceCount: 4),
        500,
      );
    });

    test('rejects zero, negative and non-finite quantities or totals', () {
      expect(
        () => PricingCalculator.unitCostForPack(
          totalPrice: 1000,
          unitsPerPack: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => PricingCalculator.unitCostForPieces(
          totalPrice: 1000,
          pieceCount: -2,
        ),
        throwsArgumentError,
      );
      expect(
        () => PricingCalculator.unitCostForPieces(
          totalPrice: -50,
          pieceCount: 4,
        ),
        throwsArgumentError,
      );
      expect(
        () => PricingCalculator.unitCostForPack(
          totalPrice: double.nan,
          unitsPerPack: 12,
        ),
        throwsArgumentError,
      );
    });

    test('calculateUpdate computes unitCost first then suggested selling price', () {
      final result = PricingCalculator.calculateUpdate(
        purchaseMethod: PurchaseMethod.piece,
        totalPurchaseAmount: 2000,
        quantity: 4,
        profitMethod: ProfitMethod.costPercent,
        profitValue: 20,
      );
      expect(result.unitCost, 500);
      expect(result.suggestedSell, 600);
      expect(result.profitPerUnit, 100);
      expect(result.markupPercent, closeTo(20, 0.001));
      expect(result.marginPercent, closeTo(16.6667, 0.001));
    });
  });

  group('ProductService purchase modes & sync safety', () {
    test('piece purchase does not change base unit and records full snapshot', () async {
      final service = ProductService();
      final originalUnit = service.product('p3')!.unit;

      final change = service.updateProductPricing(
        id: 'p3',
        purchaseMethod: PurchaseMethod.piece,
        quantity: 4,
        totalPurchaseAmount: 2000,
        profitMethod: ProfitMethod.costPercent,
        profitValue: 20,
        sell: 600,
      );

      final updated = service.product('p3')!;
      expect(updated.unit, originalUnit);
      expect(updated.unitCost, 500);
      expect(updated.sell, 600);
      expect(change.purchaseMethod, PurchaseMethod.piece);
      expect(change.purchasedQty, 4);
      expect(change.unitsPerPack, isNull);
      expect(change.totalPurchaseAmount, 2000);
      expect(change.profitPercent, 20);

      // History survives product deletion.
      await service.delete('p3');
      expect(service.product('p3'), isNull);
      expect(service.history.any((h) => h.id == change.id), isTrue);
    });

    test('viewer cannot update product pricing', () {
      final service = ProductService()..selectUser('u2');
      expect(
        () => service.updateProductPricing(
          id: 'p1',
          purchaseMethod: PurchaseMethod.pack,
          quantity: 12,
          totalPurchaseAmount: 12000,
          profitMethod: ProfitMethod.costPercent,
          profitValue: 10,
          sell: 1100,
        ),
        throwsStateError,
      );
    });

    test('applyRemotePriceChange isolates shop_id and deduplicates events', () {
      final service = ProductService();
      final base = service.product('p1')!;
      final remoteOtherShop = PriceChange(
        id: 'remote-other',
        shopId: 'other-shop',
        userId: 'u9',
        userName: 'خارجي',
        currency: 'ر.ي',
        before: base,
        after: base.copyWith(sell: 99999),
        at: DateTime.now(),
      );
      expect(service.applyRemotePriceChange(remoteOtherShop), isFalse);
      expect(service.product('p1')!.sell, base.sell);

      final remoteSameShop = PriceChange(
        id: 'remote-same-1',
        shopId: service.settings.shopId,
        userId: 'u1',
        userName: 'مدير',
        currency: 'ر.ي',
        before: base,
        after: base.copyWith(sell: 14000, unitCost: 12000),
        at: DateTime.now(),
      );
      expect(service.applyRemotePriceChange(remoteSameShop), isTrue);
      expect(service.applyRemotePriceChange(remoteSameShop), isFalse);
      expect(service.product('p1')!.sell, 14000);
      expect(
        service.history.where((h) => h.id == 'remote-same-1').length,
        1,
      );
    });
  });
}
