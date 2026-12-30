import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../services/auth_controller.dart';
import '../../shared/widgets/ui_helpers.dart';

/// الواجهة 2: شاشة إنشاء حساب محل جديد (مدير تجريبي).
/// تعمل محلياً في الذاكرة دون قاعدة بيانات.
class RegisterShopScreen extends StatefulWidget {
  final AuthController controller;
  const RegisterShopScreen({super.key, required this.controller});

  @override
  State<RegisterShopScreen> createState() => _RegisterShopScreenState();
}

class _RegisterShopScreenState extends State<RegisterShopScreen> {
  final _form = GlobalKey<FormState>();
  final _shopName = TextEditingController();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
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
    final ok = await widget.controller.registerShopOwner(
      shopName: _shopName.text,
      fullName: _fullName.text,
      email: _email.text,
      password: _password.text,
    );
    if (ok && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        return Scaffold(
          appBar: AppBar(title: const Text('تسجيل محل جديد')),
          body: SafeArea(
            child: PageBody(
              children: [
                const Text(
                  'إنشاء حساب صاحب محل',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'أنشئ حساب مدير تجريبي في الذاكرة مرتبطاً باسم متجرك وبالريال اليمني.',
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
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            key: const Key('auth-shop-name'),
                            controller: _shopName,
                            enabled: !c.isBusy,
                            maxLength: 80,
                            decoration: const InputDecoration(
                              labelText: 'اسم المحل',
                              prefixIcon: Icon(Icons.storefront_outlined),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty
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
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'أدخل الاسم الكامل'
                                : null,
                          ),
                          const SizedBox(height: 8),
                          const ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.payments_outlined,
                              color: AppColors.gold,
                            ),
                            title: Text('العملة المعتمدة: الريال اليمني (ر.ي)'),
                          ),
                          const SizedBox(height: 12),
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
                              helperText: '6 أحرف على الأقل',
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
                            validator: (v) => v == null || v.length < 6
                                ? 'كلمة المرور 6 أحرف على الأقل'
                                : null,
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            key: const Key('auth-submit'),
                            onPressed: c.isBusy ? null : _submit,
                            icon: const Icon(Icons.check_circle_outline),
                            label: Text(
                              c.isBusy ? 'جارٍ الإنشاء...' : 'إنشاء حساب المحل',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('العودة إلى تسجيل الدخول'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
