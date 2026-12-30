import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/constants/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'models/session_models.dart';
import 'services/auth_controller.dart';
import 'services/product_service.dart';
import 'services/session_scope.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';
import 'features/products/products_screen.dart';
import 'features/pricing/update_screen.dart';
import 'features/pricing/price_calculator_screen.dart';
import 'features/history/history_screen.dart';
import 'features/staff/staff_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/settings/units_screen.dart';
import 'features/settings/unit_converter_screen.dart';
import 'features/reports/reports_screen.dart';

class ThamanApp extends StatefulWidget {
  final ProductService? service;
  final AuthController? authController;
  const ThamanApp({super.key, this.service, this.authController});
  @override
  State<ThamanApp> createState() => _ThamanAppState();
}

class _ThamanAppState extends State<ThamanApp> {
  late final ProductService service = widget.service ?? ProductService();

  @override
  void initState() {
    super.initState();
    widget.authController?.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  @override
  void didUpdateWidget(covariant ThamanApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.authController != widget.authController) {
      oldWidget.authController?.removeListener(_onAuthChanged);
      widget.authController?.addListener(_onAuthChanged);
      _onAuthChanged();
    }
  }

  void _onAuthChanged() {
    final auth = widget.authController;
    final user = auth?.currentUser;
    if (auth != null && auth.status == AuthStatus.authenticated && user != null) {
      service.syncAuthenticatedUser(user, storeName: auth.currentShopName);
    }
  }

  @override
  void dispose() {
    widget.authController?.removeListener(_onAuthChanged);
    if (widget.service == null) service.dispose();
    super.dispose();
  }

  Widget _buildHome() {
    final auth = widget.authController;
    if (auth == null) return const MainNavigation();
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => auth.status == AuthStatus.authenticated
          ? MainNavigation(onSignOut: auth.signOut)
          : LoginScreen(controller: auth),
    );
  }

  @override
  Widget build(BuildContext context) => SessionScope(
    service: service,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ثَمَن | THAMAN',
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _buildHome(),
    ),
  );
}

class MainNavigation extends StatefulWidget {
  final Future<void> Function()? onSignOut;
  const MainNavigation({super.key, this.onSignOut});
  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selected = 0;
  final _scrolledTabs = List<bool>.filled(5, false);

  Widget _trackScroll(int index, Widget child) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical) {
            final scrolled = notification.metrics.extentBefore > 0;
            if (_scrolledTabs[index] != scrolled) {
              setState(() => _scrolledTabs[index] = scrolled);
            }
          }
          return false;
        },
        child: child,
      );

  void _navigateTo(int index) => setState(() => _selected = index);
  void _showUsers() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final service = SessionScope.of(context);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'الحساب الحالي والأدوار',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'تبديل تجريبي سريع للصلاحيات أثناء الجلسة',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: service.users
                      .map(
                        (u) => ListTile(
                          leading: Icon(
                            u.role == UserRole.manager
                                ? Icons.admin_panel_settings_outlined
                                : Icons.visibility_outlined,
                          ),
                          title: Text(u.name),
                          subtitle: Text(u.role.label),
                          trailing: service.currentUser.id == u.id
                              ? const Icon(
                                  Icons.check_circle,
                                  color: AppColors.gold,
                                )
                              : null,
                          onTap: () {
                            service.selectUser(u.id);
                            Navigator.pop(context);
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
              if (widget.onSignOut != null) ...[
                const Divider(),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('sheet-sign-out'),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onSignOut!();
                    },
                    icon: const Icon(Icons.logout, color: AppColors.gold),
                    label: const Text('تسجيل الخروج'),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
  @override
  Widget build(BuildContext context) {
    final service = SessionScope.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _scrolledTabs[_selected]
            ? AppColors.deep
            : AppColors.bg,
        animateColor: true,
        title: Text(
          service.settings.storeName,
          style: const TextStyle(fontSize: 17),
        ),
        actions: [
          IconButton(
            key: const Key('switch-user'),
            tooltip: 'الحساب والصلاحيات',
            onPressed: _showUsers,
            icon: const Icon(Icons.account_circle_outlined),
          ),
          PopupMenuButton<String>(
            key: const Key('more-menu'),
            tooltip: 'المزيد',
            onSelected: (value) {
              if (value == 'logout') {
                widget.onSignOut?.call();
                return;
              }
              final Widget page = switch (value) {
                'settings' => const SettingsScreen(),
                'calculator' => const PriceCalculatorScreen(),
                'units' => const UnitsScreen(),
                'converter' => const UnitConverterScreen(),
                _ => const ReportsScreen(),
              };
              Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => page),
              );
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'settings', child: Text('الإعدادات')),
              const PopupMenuItem(
                value: 'reports',
                child: Text('التقارير والتصدير'),
              ),
              const PopupMenuItem(
                value: 'calculator',
                child: Text('حاسبة سعر البيع'),
              ),
              const PopupMenuItem(
                value: 'units',
                child: Text('وحدات القياس'),
              ),
              const PopupMenuItem(
                value: 'converter',
                child: Text('محوّل الوحدات'),
              ),
              if (widget.onSignOut != null)
                const PopupMenuItem(
                  key: Key('menu-sign-out'),
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout, size: 18, color: AppColors.danger),
                      SizedBox(width: 8),
                      Text('تسجيل الخروج'),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: AppColors.deep,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
              child: Row(
                children: [
                  Icon(
                    service.canManage
                        ? Icons.verified_user_outlined
                        : Icons.visibility_outlined,
                    color: AppColors.gold,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${service.currentUser.name} · ${service.currentUser.role.label}',
                      style: const TextStyle(fontSize: 11.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.goldSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'تجريبي · بدون قاعدة بيانات',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _selected,
                children: [
                  _trackScroll(0, HomeScreen(onNavigateTo: _navigateTo)),
                  _trackScroll(1, const ProductsScreen()),
                  _trackScroll(2, const UpdateScreen()),
                  _trackScroll(3, const HistoryScreen()),
                  _trackScroll(4, const StaffScreen()),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
        onDestinationSelected: _navigateTo,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'المنتجات',
          ),
          NavigationDestination(
            icon: Icon(Icons.price_change_outlined),
            selectedIcon: Icon(Icons.price_change),
            label: 'الأسعار',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'السجل'),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            label: 'المناوبون',
          ),
        ],
      ),
    );
  }
}
