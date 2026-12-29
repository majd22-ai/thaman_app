import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/models/session_models.dart';
import 'package:thaman_app/repositories/supabase_auth_repository.dart';
import 'package:thaman_app/services/auth_controller.dart';

class _FakeAuthGateway implements SupabaseAuthGateway {
  String? activeUserId;
  bool failNetwork = false;
  bool invalidCreds = false;
  final Map<String, String> users = {};
  final Map<String, AuthGatewayProfile> profiles = {};
  int _seq = 1;

  @override
  Future<String?> getCurrentSessionUserId() async {
    if (failNetwork) throw Exception('network error');
    return activeUserId;
  }

  @override
  Future<String> signInWithPassword({
    required String email,
    required String password,
  }) async {
    if (failNetwork) throw Exception('network error');
    if (invalidCreds || !users.containsKey(email)) {
      throw Exception('invalid credentials');
    }
    final uid = users[email]!;
    activeUserId = uid;
    return uid;
  }

  @override
  Future<String> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    if (failNetwork) throw Exception('network error');
    final uid = 'uid-${_seq++}';
    users[email] = uid;
    activeUserId = uid;
    return uid;
  }

  @override
  Future<AuthGatewayProfile?> fetchProfile(String userId) async {
    if (failNetwork) throw Exception('network error');
    return profiles[userId];
  }

  @override
  Future<AuthGatewayProfile> registerShopOwnerRpc({
    required String shopName,
    required String fullName,
  }) async {
    final uid = activeUserId!;
    if (profiles.containsKey(uid)) {
      throw const AuthFailure(
        AuthFailureCode.alreadyRegistered,
        'الحساب مرتبط بمحل بالفعل',
      );
    }
    final profile = AuthGatewayProfile(
      id: uid,
      shopId: 'shop-$uid',
      fullName: fullName,
      role: 'admin',
      shopName: shopName,
      currency: 'ر.ي',
    );
    profiles[uid] = profile;
    return profile;
  }

  @override
  Future<AuthGatewayProfile> invokeInviteEmployeeFunction({
    required String fullName,
    required String email,
    required String role,
  }) async {
    final caller = profiles[activeUserId!]!;
    if (caller.role != 'admin') {
      throw const AuthFailure(
        AuthFailureCode.forbidden,
        'إضافة العمال متاحة لصاحب المحل (Admin) فقط',
      );
    }
    final uid = 'emp-${_seq++}';
    final profile = AuthGatewayProfile(
      id: uid,
      shopId: caller.shopId,
      fullName: fullName,
      role: role,
      shopName: caller.shopName,
      currency: 'ر.ي',
    );
    users[email] = uid;
    profiles[uid] = profile;
    return profile;
  }

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> signOut() async {
    activeUserId = null;
  }
}

void main() {
  test('registers new admin and links a dedicated shop in Yemeni Rial', () async {
    final gateway = _FakeAuthGateway();
    final repo = SupabaseAuthRepository(gateway);
    final controller = AuthController(repo);

    final ok = await controller.registerShopOwner(
      shopName: 'متجر الخير',
      fullName: 'محمد',
      email: 'owner@thaman.ye',
      password: 'password123',
    );

    expect(ok, isTrue);
    expect(controller.status, AuthStatus.authenticated);
    expect(controller.isAdmin, isTrue);
    expect(controller.currentShopId, isNotNull);
    expect(controller.currentShopName, 'متجر الخير');
  });

  test('signs out and restores session automatically', () async {
    final gateway = _FakeAuthGateway();
    final repo = SupabaseAuthRepository(gateway);
    final controller = AuthController(repo);

    await controller.registerShopOwner(
      shopName: 'متجر النور',
      fullName: 'أحمد',
      email: 'ahmed@thaman.ye',
      password: 'secret!',
    );
    final originalShop = controller.currentShopId;

    // محاكاة إعادة فتح التطبيق والجلسة محفوظة في الخادم
    final freshRepo = SupabaseAuthRepository(gateway);
    final freshController = AuthController(freshRepo);
    await freshController.initialize();
    expect(freshController.status, AuthStatus.authenticated);
    expect(freshController.currentShopId, originalShop);

    await freshController.signOut();
    expect(freshController.status, AuthStatus.unauthenticated);
    expect(freshController.currentUser, isNull);
  });

  test('admin invites employee bound to the exact same shop_id', () async {
    final gateway = _FakeAuthGateway();
    final repo = SupabaseAuthRepository(gateway);

    final admin = await repo.registerShopOwner(
      shopName: 'سوبر ماركت السلام',
      fullName: 'خالد',
      email: 'khalid@thaman.ye',
      password: 'password123',
    );
    final employee = await repo.inviteEmployee(
      fullName: 'سالم',
      email: 'salem@thaman.ye',
      role: UserRole.viewer,
    );

    expect(employee.shopId, admin.shopId);
    expect(employee.role, UserRole.viewer);
    expect(employee.role.isAdmin, isFalse);
  });

  test('employee cannot invite users or access admin actions', () async {
    final gateway = _FakeAuthGateway();
    final repo = SupabaseAuthRepository(gateway);

    await repo.registerShopOwner(
      shopName: 'متجر البركة',
      fullName: 'علي',
      email: 'ali@thaman.ye',
      password: 'password123',
    );
    await repo.inviteEmployee(
      fullName: 'سارة',
      email: 'sara@thaman.ye',
      role: UserRole.viewer,
    );

    await repo.signOut();
    await repo.signIn(email: 'sara@thaman.ye', password: 'password123');

    await expectLater(
      repo.inviteEmployee(
        fullName: 'عامل غير مصرح',
        email: 'unauth@thaman.ye',
        role: UserRole.viewer,
      ),
      throwsA(
        isA<AuthFailure>().having((e) => e.code, 'code', AuthFailureCode.forbidden),
      ),
    );
  });

  test('handles incomplete account and network failure cleanly', () async {
    final gateway = _FakeAuthGateway();
    final repo = SupabaseAuthRepository(gateway);
    final controller = AuthController(repo);

    // مستخدم مسجّل في Auth بدون صف في profiles
    gateway.activeUserId = 'orphan-user';
    await controller.initialize();
    expect(controller.status, AuthStatus.incompleteAccount);

    // انقطاع الشبكة
    gateway.failNetwork = true;
    await controller.initialize();
    expect(controller.status, AuthStatus.error);
    expect(controller.errorMessage, isNotNull);
  });
}
