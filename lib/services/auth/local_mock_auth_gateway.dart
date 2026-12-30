import '../../repositories/supabase_auth_repository.dart';

/// بوابة تسجيل دخول محلية/تجريبية تعمل بالكامل دون إنترنت أو Supabase.
/// توفّر حسابين جاهزين للتجربة وتدعم إنشاء حساب محل جديد والدخول التجريبي عبر جوجل.
class LocalMockAuthGateway implements SupabaseAuthGateway {
  static const String demoManagerEmail = 'admin@thaman.local';
  static const String demoViewerEmail = 'viewer@thaman.local';
  static const String demoPassword = '123456';

  final Map<String, _MockAccount> _accounts = {};
  final Map<String, AuthGatewayProfile> _profiles = {};
  String? _currentUserId;
  int _counter = 100;

  LocalMockAuthGateway({String defaultShopName = 'متجر ثَمَن'}) {
    _seed(
      id: 'u1',
      email: demoManagerEmail,
      password: demoPassword,
      fullName: 'أحمد — مدير تجريبي',
      role: 'admin',
      shopId: 'local-shop',
      shopName: defaultShopName,
    );
    _seed(
      id: 'u2',
      email: demoViewerEmail,
      password: demoPassword,
      fullName: 'سارة — مشاهدة تجريبية',
      role: 'employee',
      shopId: 'local-shop',
      shopName: defaultShopName,
    );
  }

  void _seed({
    required String id,
    required String email,
    required String password,
    required String fullName,
    required String role,
    required String shopId,
    required String shopName,
  }) {
    final key = email.trim().toLowerCase();
    _accounts[key] = _MockAccount(id: id, email: key, password: password);
    _profiles[id] = AuthGatewayProfile(
      id: id,
      shopId: shopId,
      fullName: fullName,
      role: role,
      isActive: true,
      shopName: shopName,
      currency: 'ر.ي',
    );
  }

  @override
  Future<String?> getCurrentSessionUserId() async => _currentUserId;

  @override
  Future<String> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    final acc = _accounts[key];
    if (acc == null || acc.password != password) {
      throw const AuthFailure(
        AuthFailureCode.invalidCredentials,
        'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
      );
    }
    _currentUserId = acc.id;
    return acc.id;
  }

  @override
  Future<String> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) {
      throw const AuthFailure(
        AuthFailureCode.alreadyRegistered,
        'هذا البريد الإلكتروني مسجّل مسبقاً. جرّب تسجيل الدخول.',
      );
    }
    final id = 'mock-${_counter++}';
    _accounts[key] = _MockAccount(id: id, email: key, password: password);
    _currentUserId = id;
    return id;
  }

  @override
  Future<void> signInWithGoogle() async {
    // محاكاة محلية فورية للدخول بحساب المدير التجريبي دون فتح متصفح OAuth.
    _currentUserId = 'u1';
  }

  @override
  Future<AuthGatewayProfile?> fetchProfile(String userId) async =>
      _profiles[userId];

  @override
  Future<AuthGatewayProfile> registerShopOwnerRpc({
    required String shopName,
    required String fullName,
  }) async {
    final uid = _currentUserId;
    if (uid == null) {
      throw const AuthFailure(
        AuthFailureCode.sessionExpired,
        'انتهت الجلسة. حاول مرة أخرى.',
      );
    }
    final profile = AuthGatewayProfile(
      id: uid,
      shopId: 'local-shop',
      fullName: fullName.trim(),
      role: 'admin',
      isActive: true,
      shopName: shopName.trim(),
      currency: 'ر.ي',
    );
    _profiles[uid] = profile;
    return profile;
  }

  @override
  Future<AuthGatewayProfile> invokeInviteEmployeeFunction({
    required String fullName,
    required String email,
    required String role,
  }) async {
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) {
      throw const AuthFailure(
        AuthFailureCode.alreadyRegistered,
        'هذا البريد الإلكتروني مسجّل مسبقاً.',
      );
    }
    final id = 'mock-${_counter++}';
    _seed(
      id: id,
      email: key,
      password: demoPassword,
      fullName: fullName.trim(),
      role: role,
      shopId: 'local-shop',
      shopName: _profiles['u1']?.shopName ?? 'متجر ثَمَن',
    );
    return _profiles[id]!;
  }

  @override
  Future<void> signOut() async {
    _currentUserId = null;
  }
}

class _MockAccount {
  final String id;
  final String email;
  final String password;
  const _MockAccount({
    required this.id,
    required this.email,
    required this.password,
  });
}
