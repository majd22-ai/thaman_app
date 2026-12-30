import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../services/auth/local_mock_auth_gateway.dart';
import '../../services/auth_controller.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/ui_helpers.dart';
import 'register_shop_screen.dart';

/// الواجهة 1: شاشة تسجيل الدخول الإلزامية قبل فتح التطبيق.
/// تعمل ببيانات تجريبية في الذاكرة دون أي قاعدة بيانات أو إنترنت.
class LoginScreen extends StatefulWidget {
  final AuthController controller;
  const LoginScreen({super.key, required this.controller});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await widget.controller.signIn(
      email: _email.text,
      password: _password.text,
    );
  }

  Future<void> _demoLogin(String email) async {
    setState(() {
      _email.text = email;
      _password.text = LocalMockAuthGateway.demoPassword;
    });
    await widget.controller.signIn(
      email: email,
      password: LocalMockAuthGateway.demoPassword,
    );
  }

  void _openRegister() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterShopScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        if (c.status == AuthStatus.initializing) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: AppColors.gold),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(
            child: PageBody(
              children: [
                const SizedBox(height: 12),
                const AppHeader(),
                const Text(
                  'تسجيل الدخول',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'سجّل دخولك ببيانات تجريبية لمتابعة وإدارة أسعار متجرك.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13.5),
                ),
                const SizedBox(height: 18),
                if (c.errorMessage != null)
                  Card(
                    color: AppColors.dangerSoft,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.danger),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.error_outline,
                        color: AppColors.danger,
                      ),
                      title: Text(
                        c.errorMessage!,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                if (c.status == AuthStatus.error) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: c.isBusy ? null : c.initialize,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                  const SizedBox(height: 12),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            key: const Key('auth-email'),
                            controller: _email,
                            enabled: !c.isBusy,
                            textDirection: TextDirection.ltr,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'البريد الإلكتروني',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            validator: (v) => v == null || !v.contains('@')
                                ? 'أدخل بريداً إلكترونياً صحيحاً'
                                : null,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const Key('auth-password'),
                            controller: _password,
                            enabled: !c.isBusy,
                            obscureText: _obscure,
                            textDirection: TextDirection.ltr,
                            decoration: InputDecoration(
                              labelText: 'كلمة المرور',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _obscure ? 'إظهار' : 'إخفاء',
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (v) => v == null || v.isEmpty
                                ? 'أدخل كلمة المرور'
                                : null,
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            key: const Key('auth-submit'),
                            onPressed: c.isBusy ? null : _submit,
                            icon: const Icon(Icons.login),
                            label: Text(c.isBusy ? 'جارٍ الدخول...' : 'دخول'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: const Key('open-register-screen'),
                            onPressed: c.isBusy ? null : _openRegister,
                            icon: const Icon(
                              Icons.store_mall_directory_outlined,
                              color: AppColors.gold,
                            ),
                            label: const Text('تسجيل محل جديد'),
                          ),
                          const SizedBox(height: 14),
                          const Row(
                            children: [
                              Expanded(child: Divider()),
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 12),
                                child: Text(
                                  'أو',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            key: const Key('auth-google'),
                            onPressed: c.isBusy ? null : c.signInWithGoogle,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppColors.gold),
                            ),
                            icon: const Icon(
                              Icons.g_mobiledata,
                              color: AppColors.gold,
                              size: 28,
                            ),
                            label: const Text('الدخول التجريبي عبر جوجل'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (c.isDemoMode) ...[
                  const SizedBox(height: 10),
                  Card(
                    key: const Key('auth-demo-card'),
                    color: AppColors.cardElevated,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.science_outlined,
                                color: AppColors.gold,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'حسابات تجريبية جاهزة (بدون قاعدة بيانات)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.gold,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'اضغط للتعبئة والدخول الفوري، أو اكتب البيانات يدوياً للتجربة.',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: const Key('auth-demo-manager'),
                            onPressed: c.isBusy
                                ? null
                                : () => _demoLogin(
                                    LocalMockAuthGateway.demoManagerEmail,
                                  ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppColors.gold),
                            ),
                            icon: const Icon(
                              Icons.admin_panel_settings_outlined,
                              color: AppColors.gold,
                            ),
                            label: const Text(
                              'دخول سريع كمدير · ${LocalMockAuthGateway.demoManagerEmail} / ${LocalMockAuthGateway.demoPassword}',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            key: const Key('auth-demo-viewer'),
                            onPressed: c.isBusy
                                ? null
                                : () => _demoLogin(
                                    LocalMockAuthGateway.demoViewerEmail,
                                  ),
                            icon: const Icon(
                              Icons.visibility_outlined,
                              color: AppColors.mint,
                            ),
                            label: const Text(
                              'دخول سريع كمشاهد · ${LocalMockAuthGateway.demoViewerEmail} / ${LocalMockAuthGateway.demoPassword}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.mint,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                const Text(
                  'ملاحظة: جميع البيانات تجريبية في الذاكرة المؤقتة أثناء الجلسة فقط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
