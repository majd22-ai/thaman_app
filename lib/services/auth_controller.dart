import 'package:flutter/foundation.dart';
import '../models/session_models.dart';
import '../repositories/supabase_auth_repository.dart';

enum AuthStatus {
  initializing,
  unauthenticated,
  authenticated,
  incompleteAccount,
  error,
}

/// يدير حالة المصادقة وجلسة المستخدم في التطبيق ويعكسها للواجهات.
class AuthController extends ChangeNotifier {
  final SupabaseAuthRepository repository;
  final bool isDemoMode;
  AuthStatus _status = AuthStatus.initializing;
  String? _errorMessage;
  bool _busy = false;

  AuthController(this.repository, {this.isDemoMode = false});

  AuthStatus get status => _status;
  String? get errorMessage => _errorMessage;
  bool get isBusy => _busy;
  AppUser? get currentUser => repository.currentUser;
  String? get currentShopId => repository.currentShopId;
  String? get currentShopName => repository.currentShopName;
  bool get isAdmin => repository.currentUser?.role.isAdmin ?? false;

  Future<void> initialize() async {
    _status = AuthStatus.initializing;
    _errorMessage = null;
    notifyListeners();
    try {
      final user = await repository.restoreSession();
      _status = user == null
          ? AuthStatus.unauthenticated
          : AuthStatus.authenticated;
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      _status = e.code == AuthFailureCode.incompleteAccount
          ? AuthStatus.incompleteAccount
          : AuthStatus.error;
    }
    notifyListeners();
  }

  Future<bool> signIn({required String email, required String password}) async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await repository.signIn(email: email, password: password);
      _status = AuthStatus.authenticated;
      return true;
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      _status = e.code == AuthFailureCode.incompleteAccount
          ? AuthStatus.incompleteAccount
          : AuthStatus.unauthenticated;
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> registerShopOwner({
    required String shopName,
    required String fullName,
    required String email,
    required String password,
  }) async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await repository.registerShopOwner(
        shopName: shopName,
        fullName: fullName,
        email: email,
        password: password,
        currency: 'ر.ي',
      );
      _status = AuthStatus.authenticated;
      return true;
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      _status = AuthStatus.unauthenticated;
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> completeShopSetup({
    required String shopName,
    required String fullName,
  }) async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await repository.completeShopSetup(
        shopName: shopName,
        fullName: fullName,
      );
      _status = AuthStatus.authenticated;
      return true;
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<AppUser?> inviteEmployee({
    required String fullName,
    required String email,
    required UserRole role,
  }) async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      return await repository.inviteEmployee(
        fullName: fullName,
        email: email,
        role: role,
      );
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await repository.signInWithGoogle();
      if (isDemoMode) {
        final user = await repository.restoreSession();
        if (user != null) {
          _status = AuthStatus.authenticated;
        }
      }
    } on AuthFailure catch (e) {
      _errorMessage = e.message;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await repository.signOut();
    } finally {
      _busy = false;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    }
  }
}
