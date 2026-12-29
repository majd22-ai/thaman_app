import '../models/session_models.dart';

/// عقد مجرد للمصادقة وإدارة جلسات المحل (Multi-Tenant Auth).
/// يُربط لاحقاً مع Supabase Auth دون تعديل شاشات الواجهة.
abstract class AuthRepository {
  AppUser? get currentUser;
  String? get currentShopId;
  bool get isAuthenticated;

  Future<AppUser> signIn({required String email, required String password});

  /// تسجيل حساب صاحب محل (Admin) وإنشاء المحل الخاص به.
  Future<AppUser> registerShopOwner({
    required String shopName,
    required String fullName,
    required String email,
    required String password,
    String currency = 'ر.ي',
  });

  /// إنشاء/إضافة عامل تابع لنفس المحل (Admin فقط).
  Future<AppUser> inviteEmployee({
    required String fullName,
    required String email,
    required UserRole role,
  });

  Future<void> signOut();
}
