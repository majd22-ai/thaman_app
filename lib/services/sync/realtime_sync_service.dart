import '../../models/product.dart';
import '../../models/session_models.dart';

/// عقد مجرد للمزامنة الفورية (Supabase Realtime) مع منع تكرار التحديثات والإشعارات.
abstract class RealtimeSyncService {
  Stream<Product> get onProductUpdated;
  Stream<PriceChange> get onPriceChanged;
  bool get isConnected;

  Future<void> connect({required String shopId});
  Future<void> disconnect();
}
