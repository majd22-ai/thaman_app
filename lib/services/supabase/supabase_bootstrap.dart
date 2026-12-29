import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config/app_config.dart';

/// تهيئة Supabase باستخدام `SUPABASE_URL` و`SUPABASE_ANON_KEY` من `--dart-define` فقط.
/// لا يحتوي على `service_role` أو أي مفاتيح سرية ثابتة.
class SupabaseBootstrap {
  SupabaseBootstrap._();

  static bool _initialized = false;

  static bool get isInitialized => _initialized;

  static SupabaseClient get client => Supabase.instance.client;

  static Future<bool> initializeIfConfigured() async {
    if (_initialized) return true;
    if (!AppConfig.isCloudConfigured) return false;
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
    _initialized = true;
    return true;
  }
}
