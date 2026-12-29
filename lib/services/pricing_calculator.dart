import '../core/utils/formatters.dart';
import '../models/session_models.dart';

class PriceCalculationResult {
  final double unitCost;
  final double suggestedSell;
  final double profitPerUnit;
  final double? markupPercent;
  final double? marginPercent;
  const PriceCalculationResult({
    required this.unitCost,
    required this.suggestedSell,
    required this.profitPerUnit,
    required this.markupPercent,
    required this.marginPercent,
  });
}

class PricingCalculator {
  static double sellingPrice(double cost, ProfitMethod method, double value) {
    if (!cost.isFinite ||
        !value.isFinite ||
        cost < 0 ||
        value < 0 ||
        (method == ProfitMethod.salePercent && value >= 100)) {
      throw ArgumentError(
        'نسبة سعر البيع يجب أن تكون أقل من 100% والقيم غير سالبة',
      );
    }
    final result = switch (method) {
      ProfitMethod.fixed => cost + value,
      ProfitMethod.costPercent => cost * (1 + value / 100),
      ProfitMethod.salePercent => cost / (1 - value / 100),
    };
    if (!result.isFinite || result > 999999999) {
      throw ArgumentError('السعر خارج النطاق');
    }
    return roundPrice(result);
  }

  /// حساب تكلفة الوحدة الواحدة عند الشراء بوحدة التعبئة (كرتون / درزن / شدة...).
  static double unitCostForPack({
    required double totalPrice,
    required double unitsPerPack,
  }) {
    if (!totalPrice.isFinite || totalPrice < 0 || totalPrice > 999999999) {
      throw ArgumentError('أدخل إجمالي سعر شراء غير سالب');
    }
    if (!unitsPerPack.isFinite || unitsPerPack <= 0) {
      throw ArgumentError('عدد الوحدات داخل العبوة يجب أن يكون أكبر من صفر');
    }
    return roundPrice(totalPrice / unitsPerPack);
  }

  /// حساب تكلفة الحبة الواحدة عند الشراء بالعدد.
  static double unitCostForPieces({
    required double totalPrice,
    required double pieceCount,
  }) {
    if (!totalPrice.isFinite || totalPrice < 0 || totalPrice > 999999999) {
      throw ArgumentError('أدخل إجمالي مبلغ شراء غير سالب');
    }
    if (!pieceCount.isFinite || pieceCount <= 0) {
      throw ArgumentError('عدد الحبات المشتراة يجب أن يكون أكبر من صفر');
    }
    return roundPrice(totalPrice / pieceCount);
  }

  /// حساب تكلفة الوحدة ثم سعر البيع المقترح حسب طريقة الشراء وطريقة الربح.
  static PriceCalculationResult calculateUpdate({
    required PurchaseMethod purchaseMethod,
    required double totalPurchaseAmount,
    required double quantity,
    required ProfitMethod profitMethod,
    required double profitValue,
  }) {
    final unitCost = purchaseMethod == PurchaseMethod.pack
        ? unitCostForPack(
            totalPrice: totalPurchaseAmount,
            unitsPerPack: quantity,
          )
        : unitCostForPieces(
            totalPrice: totalPurchaseAmount,
            pieceCount: quantity,
          );
    final suggestedSell = sellingPrice(unitCost, profitMethod, profitValue);
    final profitPerUnit = roundPrice(suggestedSell - unitCost);
    return PriceCalculationResult(
      unitCost: unitCost,
      suggestedSell: suggestedSell,
      profitPerUnit: profitPerUnit,
      markupPercent: unitCost > 0 ? profitPerUnit / unitCost * 100 : null,
      marginPercent:
          suggestedSell > 0 ? profitPerUnit / suggestedSell * 100 : null,
    );
  }
}
