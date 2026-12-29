import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_auth_repository.dart';

/// التنفيذ الفعلي لبوابة [SupabaseAuthGateway] باستخدام `supabase_flutter`.
/// يستخدم مفتاح `anon` فقط ويعتمد على RLS وRPC وEdge Functions في الخادم.
class SupabaseAuthGatewayImpl implements SupabaseAuthGateway {
  final SupabaseClient _client;
  const SupabaseAuthGatewayImpl(this._client);

  @override
  Future<String?> getCurrentSessionUserId() async {
    final session = _client.auth.currentSession;
    if (session == null) return null;
    if (session.isExpired) {
      throw const AuthFailure(
        AuthFailureCode.sessionExpired,
        'انتهت صلاحية الجلسة. سجّل الدخول مجدداً.',
      );
    }
    return session.user.id;
  }

  String _translateAuthError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials') ||
        lower.contains('invalid_credentials')) {
      return 'البريد الإلكتروني أو كلمة المرور غير صحيحة. تأكد من البيانات أو أنشئ حساباً جديداً.';
    }
    if (lower.contains('email not confirmed')) {
      return 'لم يتم تأكيد البريد الإلكتروني بعد. افتح رسالة التأكيد في بريدك.';
    }
    if (lower.contains('email address') ||
        lower.contains('invalid format') ||
        lower.contains('unable to validate email')) {
      return 'صيغة البريد الإلكتروني غير مقبولة. تأكد من كتابة بريد صحيح.';
    }
    if (lower.contains('already registered') ||
        lower.contains('user already exists')) {
      return 'هذا البريد الإلكتروني مسجّل مسبقاً. اختر «دخول» بدلاً من التسجيل.';
    }
    if (lower.contains('signup is disabled')) {
      return 'إنشاء الحسابات معطّل حالياً في إعدادات Supabase.';
    }
    if (lower.contains('rate limit') || lower.contains('too many requests')) {
      return 'محاولات كثيرة. انتظر قليلاً ثم حاول مجدداً.';
    }
    if (lower.contains('provider is not enabled')) {
      return 'تسجيل الدخول عبر جوجل غير مفعّل بعد في لوحة Supabase.';
    }
    if (lower.contains('network') || lower.contains('socket')) {
      return 'تعذر الاتصال بالخادم. تحقق من الإنترنت وحاول مجدداً.';
    }
    return 'تعذرت عملية تسجيل الدخول. تحقق من بياناتك وحاول مجدداً.';
  }

  @override
  Future<String> signInWithPassword({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure(
          AuthFailureCode.invalidCredentials,
          'بيانات الدخول غير صحيحة.',
        );
      }
      return user.id;
    } on AuthException catch (e) {
      throw AuthFailure(
        AuthFailureCode.invalidCredentials,
        _translateAuthError(e.message),
      );
    }
  }

  @override
  Future<String> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure(
          AuthFailureCode.unknown,
          'تعذر إنشاء الحساب. تحقق من إعدادات البريد والتأكيد في Supabase.',
        );
      }
      if (response.session == null) {
        throw const AuthFailure(
          AuthFailureCode.incompleteAccount,
          'تم إنشاء الحساب! افتح بريدك الإلكتروني واضغط رابط التأكيد، ثم سجّل الدخول لإكمال إعداد محلك.',
        );
      }
      return user.id;
    } on AuthException catch (e) {
      throw AuthFailure(
        AuthFailureCode.alreadyRegistered,
        _translateAuthError(e.message),
      );
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    try {
      await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? Uri.base.origin : null,
        queryParams: const {'prompt': 'select_account'},
      );
    } on AuthException catch (e) {
      throw AuthFailure(
        AuthFailureCode.unknown,
        _translateAuthError(e.message),
      );
    }
  }

  @override
  Future<AuthGatewayProfile?> fetchProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select('id, shop_id, full_name, role, is_active, shops(name, currency)')
        .eq('id', userId)
        .maybeSingle();

    if (row == null) return null;
    final shop = row['shops'] as Map<String, dynamic>?;
    return AuthGatewayProfile(
      id: row['id'] as String,
      shopId: row['shop_id'] as String,
      fullName: row['full_name'] as String,
      role: row['role'] as String,
      isActive: (row['is_active'] as bool?) ?? true,
      shopName: shop?['name'] as String?,
      currency: (shop?['currency'] as String?) ?? 'ر.ي',
    );
  }

  @override
  Future<AuthGatewayProfile> registerShopOwnerRpc({
    required String shopName,
    required String fullName,
  }) async {
    final res = await _client.rpc(
      'register_shop_owner',
      params: {
        'p_shop_name': shopName,
        'p_full_name': fullName,
      },
    );
    final data = res as Map<String, dynamic>;
    return AuthGatewayProfile(
      id: data['user_id'] as String,
      shopId: data['shop_id'] as String,
      fullName: data['full_name'] as String,
      role: data['role'] as String,
      isActive: true,
      shopName: data['shop_name'] as String?,
      currency: (data['currency'] as String?) ?? 'ر.ي',
    );
  }

  @override
  Future<AuthGatewayProfile> invokeInviteEmployeeFunction({
    required String fullName,
    required String email,
    required String role,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'invite-employee',
        body: {
          'full_name': fullName,
          'email': email,
          'role': role,
        },
      );
      if (response.status >= 400) {
        final err = response.data is Map ? response.data['error'] : null;
        throw AuthFailure(
          response.status == 403
              ? AuthFailureCode.forbidden
              : AuthFailureCode.unknown,
          err?.toString() ?? 'تعذر دعوة العامل.',
        );
      }
      final data = response.data as Map<String, dynamic>;
      return AuthGatewayProfile(
        id: data['user_id'] as String,
        shopId: data['shop_id'] as String,
        fullName: data['full_name'] as String,
        role: data['role'] as String,
        isActive: true,
        currency: 'ر.ي',
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final err = details is Map ? details['error'] : null;
      throw AuthFailure(
        e.status == 401
            ? AuthFailureCode.sessionExpired
            : e.status == 403
            ? AuthFailureCode.forbidden
            : AuthFailureCode.unknown,
        err?.toString() ?? 'تعذر دعوة العامل.',
      );
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}
