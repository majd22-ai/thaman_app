import '../models/session_models.dart';
import 'auth_repository.dart';

enum AuthFailureCode {
  invalidCredentials,
  sessionExpired,
  network,
  incompleteAccount,
  forbidden,
  alreadyRegistered,
  validation,
  unknown,
}

class AuthFailure implements Exception {
  final AuthFailureCode code;
  final String message;
  const AuthFailure(this.code, this.message);

  @override
  String toString() => message;
}

/// تمثيل ملف المستخدم القادم من جدول `public.profiles` في Supabase.
class AuthGatewayProfile {
  final String id;
  final String shopId;
  final String fullName;
  final String role; // 'admin' | 'employee'
  final bool isActive;
  final String? shopName;
  final String currency;

  const AuthGatewayProfile({
    required this.id,
    required this.shopId,
    required this.fullName,
    required this.role,
    this.isActive = true,
    this.shopName,
    this.currency = 'ر.ي',
  });

  UserRole get mappedRole =>
      role == 'admin' ? UserRole.manager : UserRole.viewer;

  AppUser toAppUser() => AppUser(
    id: id,
    shopId: shopId,
    name: fullName,
    role: mappedRole,
  );
}

/// بوابة مجردة للتعامل مع Supabase Auth وRPC وEdge Functions.
/// تفصل الاعتماد على `supabase_flutter` عن منطق التطبيق وتسهّل الاختبار.
abstract class SupabaseAuthGateway {
  Future<String?> getCurrentSessionUserId();
  Future<String> signInWithPassword({
    required String email,
    required String password,
  });
  Future<String> signUpWithPassword({
    required String email,
    required String password,
  });
  Future<void> signInWithGoogle();
  Future<AuthGatewayProfile?> fetchProfile(String userId);
  Future<AuthGatewayProfile> registerShopOwnerRpc({
    required String shopName,
    required String fullName,
  });
  Future<AuthGatewayProfile> invokeInviteEmployeeFunction({
    required String fullName,
    required String email,
    required String role,
  });
  Future<void> signOut();
}

/// تنفيذ حقيقي لـ [AuthRepository] فوق Supabase Auth وقاعدة البيانات وEdge Functions.
/// لا يحتوي على أي `service_role` أو مفاتيح سرية.
class SupabaseAuthRepository implements AuthRepository {
  final SupabaseAuthGateway _gateway;
  AppUser? _currentUser;
  String? _currentShopId;
  String? _currentShopName;

  SupabaseAuthRepository(this._gateway);

  @override
  AppUser? get currentUser => _currentUser;

  @override
  String? get currentShopId => _currentShopId;

  String? get currentShopName => _currentShopName;

  @override
  bool get isAuthenticated => _currentUser != null && _currentShopId != null;

  void _setSession(AuthGatewayProfile profile) {
    if (!profile.isActive) {
      throw const AuthFailure(
        AuthFailureCode.forbidden,
        'تم تعطيل هذا الحساب. تواصل مع صاحب المحل.',
      );
    }
    if (profile.shopId.trim().isEmpty) {
      throw const AuthFailure(
        AuthFailureCode.incompleteAccount,
        'الحساب غير مكتمل ولا يرتبط بأي محل.',
      );
    }
    _currentUser = profile.toAppUser();
    _currentShopId = profile.shopId;
    _currentShopName = profile.shopName;
  }

  void _clearSession() {
    _currentUser = null;
    _currentShopId = null;
    _currentShopName = null;
  }

  /// استعادة الجلسة الحالية تلقائياً عند فتح التطبيق.
  Future<AppUser?> restoreSession() async {
    try {
      final uid = await _gateway.getCurrentSessionUserId();
      if (uid == null || uid.isEmpty) {
        _clearSession();
        return null;
      }
      final profile = await _gateway.fetchProfile(uid);
      if (profile == null) {
        _clearSession();
        throw const AuthFailure(
          AuthFailureCode.incompleteAccount,
          'لم يكتمل ربط حسابك بمحل. أكمل الإعداد أو تواصل مع المدير.',
        );
      }
      _setSession(profile);
      return _currentUser;
    } on AuthFailure {
      rethrow;
    } catch (e) {
      _clearSession();
      throw AuthFailure(
        AuthFailureCode.network,
        'تعذرت استعادة الجلسة: $e',
      );
    }
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'أدخل بريداً إلكترونياً صحيحاً.',
      );
    }
    if (password.isEmpty) {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'أدخل كلمة المرور.',
      );
    }
    try {
      final uid = await _gateway.signInWithPassword(
        email: cleanEmail,
        password: password,
      );
      final profile = await _gateway.fetchProfile(uid);
      if (profile == null) {
        _clearSession();
        throw const AuthFailure(
          AuthFailureCode.incompleteAccount,
          'الحساب مسجّل لكنه غير مرتبط بمحل بعد.',
        );
      }
      _setSession(profile);
      return _currentUser!;
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure(
        AuthFailureCode.unknown,
        'تعذر إكمال تسجيل الدخول (تفاصيل تقنية): $e',
      );
    }
  }

  @override
  Future<AppUser> registerShopOwner({
    required String shopName,
    required String fullName,
    required String email,
    required String password,
    String currency = 'ر.ي',
  }) async {
    final cleanShop = shopName.trim();
    final cleanName = fullName.trim();
    final cleanEmail = email.trim().toLowerCase();

    if (currency.trim() != 'ر.ي') {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'العملة المعتمدة في التطبيق هي الريال اليمني (ر.ي) فقط.',
      );
    }
    if (cleanShop.isEmpty || cleanName.isEmpty) {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'اسم المحل واسم صاحب المحل مطلوبان.',
      );
    }
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'أدخل بريداً إلكترونياً صحيحاً.',
      );
    }
    if (password.length < 6) {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'كلمة المرور يجب أن تكون 6 أحرف على الأقل.',
      );
    }

    try {
      await _gateway.signUpWithPassword(email: cleanEmail, password: password);
      final profile = await _gateway.registerShopOwnerRpc(
        shopName: cleanShop,
        fullName: cleanName,
      );
      _setSession(profile);
      return _currentUser!;
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure(
        AuthFailureCode.unknown,
        'تعذر إنشاء حساب المحل: $e',
      );
    }
  }

  /// إكمال إنشاء المحل لحساب مصادق عليه مسبقاً ولم يكتمل ربطه بـ `profiles`.
  Future<AppUser> completeShopSetup({
    required String shopName,
    required String fullName,
  }) async {
    final cleanShop = shopName.trim();
    final cleanName = fullName.trim();
    if (cleanShop.isEmpty || cleanName.isEmpty) {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'اسم المحل واسم صاحب المحل مطلوبان.',
      );
    }
    final profile = await _gateway.registerShopOwnerRpc(
      shopName: cleanShop,
      fullName: cleanName,
    );
    _setSession(profile);
    return _currentUser!;
  }

  @override
  Future<AppUser> inviteEmployee({
    required String fullName,
    required String email,
    required UserRole role,
  }) async {
    final user = _currentUser;
    if (user == null || _currentShopId == null) {
      throw const AuthFailure(
        AuthFailureCode.sessionExpired,
        'انتهت الجلسة. سجّل الدخول مجدداً.',
      );
    }
    if (!user.role.isAdmin) {
      throw const AuthFailure(
        AuthFailureCode.forbidden,
        'إضافة أو دعوة العمال متاحة لصاحب المحل (Admin) فقط.',
      );
    }
    final cleanName = fullName.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty || !cleanEmail.contains('@')) {
      throw const AuthFailure(
        AuthFailureCode.validation,
        'أدخل اسم العامل وبريده الإلكتروني الصحيح.',
      );
    }

    // لا نرسل shop_id من العميل؛ Edge Function تجلبه من ملف المدير في قاعدة البيانات.
    final created = await _gateway.invokeInviteEmployeeFunction(
      fullName: cleanName,
      email: cleanEmail,
      role: role.isAdmin ? 'admin' : 'employee',
    );
    if (created.shopId != _currentShopId) {
      throw const AuthFailure(
        AuthFailureCode.forbidden,
        'رفض العملية: المستخدم لا ينتمي إلى نفس المحل.',
      );
    }
    return created.toAppUser();
  }

  @override
  Future<void> signOut() async {
    try {
      await _gateway.signOut();
    } finally {
      _clearSession();
    }
  }

  /// بدء تسجيل الدخول عبر حساب جوجل (OAuth مع شاشة اختيار الحساب).
  Future<void> signInWithGoogle() async {
    try {
      await _gateway.signInWithGoogle();
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure(
        AuthFailureCode.unknown,
        'تعذر فتح تسجيل الدخول عبر جوجل: $e',
      );
    }
  }
}
