import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../services/auth/local_mock_auth_gateway.dart';
import '../../services/auth_controller.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/ui_helpers.dart';

/// شاشة تسجيل الدخول وتسجيل محل جديد (Admin) وإكمال الحساب غير المكتمل.
/// تحافظ على نفس هوية ثَمَن: RTL، خط Cairo، الألوان الداكنة والذهبية.
class AuthScreen extends StatefulWidget {
  final AuthController controller;
  const AuthScreen({super.key, required this.controller});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _shopName = TextEditingController();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _registerMode = false;
  bool _obscure = true;

  @override
  void dispose() {
    for (final c in [_shopName, _fullName, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final c = widget.controller;
    if (c.status == AuthStatus.incompleteAccount) {
      await c.completeShopSetup(
        shopName: _shopName.text,
        fullName: _fullName.text,
      );
    } else if (_registerMode) {
      await c.registerShopOwner(
        shopName: _shopName.text,
        fullName: _fullName.text,
        email: _email.text,
        password: _password.text,
      );
    } else {
      await c.signIn(email: _email.text, password: _password.text);
    }
  }

  Future<void> _demoLogin(String email) async {
    setState(() {
      _registerMode = false;
      _email.text = email;
      _password.text = LocalMockAuthGateway.demoPassword;
    });
    await widget.controller.signIn(
      email: email,
      password: LocalMockAuthGateway.demoPassword,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final isIncomplete = c.status == AuthStatus.incompleteAccount;
        final isInit = c.status == AuthStatus.initializing;

        return Scaffold(
          body: SafeArea(
            child: isInit
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.gold),
                  )
                : PageBody(
                    children: [
                      const AppHeader(),
                      Text(
                        isIncomplete
                            ? 'إكمال إعداد المحل'
                            : _registerMode
                            ? 'إنشاء حساب محل جديد'
                            : 'تسجيل الدخول',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isIncomplete
                            ? 'حسابك مسجّل لكنه غير مرتبط بمحل بعد. أدخل بيانات المحل للإكمال.'
                            : _registerMode
                            ? 'أنشئ حساب المدير (Admin) واربطه بمحلك بالريال اليمني.'
                            : 'سجّل دخولك ببيانات تجريبية لمتابعة وإدارة أسعار متجرك.',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 13.5,
                        ),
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
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: c.isBusy ? null : c.initialize,
                          icon: const Icon(Icons.refresh),
                          label: const Text('إعادة المحاولة'),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (!isIncomplete) ...[
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('دخول'),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('تسجيل محل جديد'),
                            ),
                          ],
                          selected: {_registerMode},
                          onSelectionChanged: c.isBusy
                              ? null
                              : (s) => setState(() => _registerMode = s.first),
                        ),
                        const SizedBox(height: 18),
                      ],
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Form(
                            key: _form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_registerMode || isIncomplete) ...[
                                  TextFormField(
                                    key: const Key('auth-shop-name'),
                                    controller: _shopName,
                                    enabled: !c.isBusy,
                                    maxLength: 80,
                                    decoration: const InputDecoration(
                                      labelText: 'اسم المحل',
                                      prefixIcon: Icon(
                                        Icons.storefront_outlined,
                                      ),
                                    ),
                                    validator: (v) =>
                                        v == null || v.trim().isEmpty
                                        ? 'أدخل اسم المحل'
                                        : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const Key('auth-full-name'),
                                    controller: _fullName,
                                    enabled: !c.isBusy,
                                    maxLength: 80,
                                    decoration: const InputDecoration(
                                      labelText: 'اسم صاحب المحل',
                                      prefixIcon: Icon(Icons.person_outline),
                                    ),
                                    validator: (v) =>
                                        v == null || v.trim().isEmpty
                                        ? 'أدخل الاسم الكامل'
                                        : null,
                                  ),
                                  const SizedBox(height: 12),
                                  const ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      Icons.payments_outlined,
                                      color: AppColors.gold,
                                    ),
                                    title: Text('العملة: الريال اليمني (ر.ي)'),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (!isIncomplete) ...[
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
                                    validator: (v) =>
                                        v == null || !v.contains('@')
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
                                      prefixIcon: const Icon(
                                        Icons.lock_outline,
                                      ),
                                      suffixIcon: IconButton(
                                        tooltip: _obscure ? 'إظهار' : 'إخفاء',
                                        icon: Icon(
                                          _obscure
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                        ),
                                        onPressed: () => setState(
                                          () => _obscure = !_obscure,
                                        ),
                                      ),
                                    ),
                                    validator: (v) =>
                                        v == null ||
                                            (_registerMode
                                                ? v.length < 6
                                                : v.isEmpty)
                                        ? _registerMode
                                              ? 'كلمة المرور 6 أحرف على الأقل'
                                              : 'أدخل كلمة المرور'
                                        : null,
                                  ),
                                  const SizedBox(height: 20),
                                ],
                                FilledButton.icon(
                                  key: const Key('auth-submit'),
                                  onPressed: c.isBusy ? null : _submit,
                                  icon: Icon(
                                    isIncomplete
                                        ? Icons.check
                                        : _registerMode
                                        ? Icons.store_mall_directory_outlined
                                        : Icons.login,
                                  ),
                                  label: Text(
                                    c.isBusy
                                        ? 'جارٍ التنفيذ...'
                                        : isIncomplete
                                        ? 'إكمال إنشاء المحل'
                                        : _registerMode
                                        ? 'إنشاء حساب المحل'
                                        : 'دخول',
                                  ),
                                ),
                                if (!isIncomplete && !_registerMode) ...[
                                  const SizedBox(height: 14),
                                  const Row(
                                    children: [
                                      Expanded(child: Divider()),
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Text(
                                          'أو',
                                          style: TextStyle(
                                            color: AppColors.mint,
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
                                    onPressed: c.isBusy
                                        ? null
                                        : c.signInWithGoogle,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 14,
                                      ),
                                      side: const BorderSide(
                                        color: AppColors.gold,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.g_mobiledata,
                                      color: AppColors.gold,
                                      size: 28,
                                    ),
                                    label: const Text(
                                      'تسجيل الدخول عبر جوجل',
                                      style: TextStyle(
                                        color: AppColors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                                if (isIncomplete) ...[
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: c.isBusy ? null : c.signOut,
                                    icon: const Icon(Icons.logout),
                                    label: const Text('تسجيل الخروج'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (c.isDemoMode && !isIncomplete) ...[
                        const SizedBox(height: 12),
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
                                    side: const BorderSide(
                                      color: AppColors.gold,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 14,
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.admin_panel_settings_outlined,
                                    color: AppColors.gold,
                                  ),
                                  label: const Text(
                                    'دخول سريع كمدير · ${LocalMockAuthGateway.demoManagerEmail} / ${LocalMockAuthGateway.demoPassword}',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.white,
                                      fontSize: 12,
                                    ),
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
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: AppColors.border),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 14,
                                    ),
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
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
