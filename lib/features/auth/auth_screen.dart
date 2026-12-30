import 'package:flutter/material.dart';
import '../../services/auth_controller.dart';
import 'login_screen.dart';

/// واجهة توافقية توجّه إلى شاشة تسجيل الدخول الجديدة (`LoginScreen`).
class AuthScreen extends StatelessWidget {
  final AuthController controller;
  const AuthScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => LoginScreen(controller: controller);
}
