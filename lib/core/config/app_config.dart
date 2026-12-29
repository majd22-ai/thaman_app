/// إعدادات الاتصال الخارجية — تُمرَّر عبر `--dart-define` دون حفظ أي مفاتيح سرية داخل الكود.
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String _publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// يقبل `SUPABASE_ANON_KEY` أو الاسم الحديث `SUPABASE_PUBLISHABLE_KEY`.
  static String get supabaseAnonKey =>
      _publishableKey.isNotEmpty ? _publishableKey : _anonKey;

  static bool get isCloudConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
