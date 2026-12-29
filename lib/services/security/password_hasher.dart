import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:pointycastle/export.dart';

/// تجزئة كلمات المرور باستخدام **PBKDF2-HMAC-SHA256** مع Salt عشوائي
/// ومقارنة زمن ثابت (Constant-Time) لمنع هجمات التوقيت.
class PasswordHasher {
  PasswordHasher._();

  static const int defaultIterations = 100000;
  static const int defaultSaltLength = 16;
  static const int defaultKeyLength = 32;

  static final Random _secureRandom = Random.secure();

  /// توليد Salt عشوائي آمن بترميز Base64.
  static String generateSalt({int length = defaultSaltLength}) {
    final bytes = Uint8List.fromList(
      List<int>.generate(length, (_) => _secureRandom.nextInt(256)),
    );
    return base64Encode(bytes);
  }

  /// توليد رمز جلسة عشوائي آمن (32 بايت افتراضياً) بترميز Base64URL.
  static String generateSessionToken({int byteLength = 32}) {
    final bytes = Uint8List.fromList(
      List<int>.generate(byteLength, (_) => _secureRandom.nextInt(256)),
    );
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// تجزئة رمز الجلسة بـ SHA-256 قبل حفظه في SQLite.
  static String hashToken(String token) {
    final digest = SHA256Digest().process(
      Uint8List.fromList(utf8.encode(token)),
    );
    return base64Encode(digest);
  }

  /// تجزئة كلمة المرور بـ PBKDF2-HMAC-SHA256 وإرجاعها بصيغة Base64.
  static String hashPassword({
    required String password,
    required String salt,
    int iterations = defaultIterations,
    int keyLength = defaultKeyLength,
  }) {
    final saltBytes = base64Decode(salt);
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(saltBytes, iterations, keyLength));
    final key = derivator.process(Uint8List.fromList(utf8.encode(password)));
    return base64Encode(key);
  }

  /// التحقق من كلمة المرور بمقارنة زمن ثابت.
  static bool verifyPassword({
    required String password,
    required String salt,
    required String expectedHash,
    int iterations = defaultIterations,
    int keyLength = defaultKeyLength,
  }) {
    try {
      final actual = base64Decode(
        hashPassword(
          password: password,
          salt: salt,
          iterations: iterations,
          keyLength: keyLength,
        ),
      );
      final expected = base64Decode(expectedHash);
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  /// نسخة غير متزامنة تشغّل PBKDF2 داخل Isolate مستقل لتجنب تجميد واجهة التطبيق.
  static Future<String> hashPasswordAsync({
    required String password,
    required String salt,
    int iterations = defaultIterations,
    int keyLength = defaultKeyLength,
  }) => Isolate.run(
    () => hashPassword(
      password: password,
      salt: salt,
      iterations: iterations,
      keyLength: keyLength,
    ),
  );

  /// التحقق من كلمة المرور داخل Isolate مستقل لتجنب تجميد واجهة التطبيق.
  static Future<bool> verifyPasswordAsync({
    required String password,
    required String salt,
    required String expectedHash,
    int iterations = defaultIterations,
    int keyLength = defaultKeyLength,
  }) => Isolate.run(
    () => verifyPassword(
      password: password,
      salt: salt,
      expectedHash: expectedHash,
      iterations: iterations,
      keyLength: keyLength,
    ),
  );

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
