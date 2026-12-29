/// محدد معدل محاولات تسجيل الدخول (Rate Limiting) مع قفل مؤقت متدرج.
/// يعمل لكل زوج `(ip, username)` دون كشف ما إذا كان اسم المستخدم موجوداً.
class LoginRateLimiter {
  final int maxAttempts;
  final List<Duration> lockoutSteps;
  final DateTime Function() _clock;

  final Map<String, _AttemptState> _states = {};

  LoginRateLimiter({
    this.maxAttempts = 5,
    this.lockoutSteps = const [
      Duration(seconds: 30),
      Duration(minutes: 2),
      Duration(minutes: 5),
      Duration(minutes: 15),
    ],
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  String _key(String ip, String username) =>
      '${ip.trim()}|${username.trim().toLowerCase()}';

  /// يرجع المدة المتبقية للقفل إن كان المستخدم/IP مقفولاً حالياً، وإلا `null`.
  Duration? remainingLockout({required String ip, required String username}) {
    final state = _states[_key(ip, username)];
    if (state?.lockedUntil == null) return null;
    final remaining = state!.lockedUntil!.difference(_clock());
    if (remaining <= Duration.zero) {
      state.lockedUntil = null;
      return null;
    }
    return remaining;
  }

  /// تسجيل محاولة دخول فاشلة وتفعيل قفل مؤقت متدرج عند تجاوز الحد.
  void recordFailure({required String ip, required String username}) {
    final key = _key(ip, username);
    final state = _states.putIfAbsent(key, _AttemptState.new);
    state.failures++;
    if (state.failures >= maxAttempts) {
      final stepIdx =
          (state.lockoutCount).clamp(0, lockoutSteps.length - 1);
      state.lockedUntil = _clock().add(lockoutSteps[stepIdx]);
      state.lockoutCount++;
      state.failures = 0;
    }
  }

  /// تصفير العداد عند نجاح تسجيل الدخول.
  void recordSuccess({required String ip, required String username}) {
    _states.remove(_key(ip, username));
  }
}

class _AttemptState {
  int failures = 0;
  int lockoutCount = 0;
  DateTime? lockedUntil;
}
