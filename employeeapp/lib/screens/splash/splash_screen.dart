// lib/screens/splash/splash_screen.dart
//
// Splash screen with session check:
//   - If a valid session exists  -> /home
//   - If no session              -> /login

import 'dart:async';

import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/login_service.dart';

class EmployeeSplashScreen extends StatefulWidget {
  const EmployeeSplashScreen({super.key});

  @override
  State<EmployeeSplashScreen> createState() => _EmployeeSplashScreenState();
}

class _EmployeeSplashScreenState extends State<EmployeeSplashScreen> {
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _navTimer = Timer(const Duration(seconds: 3), _checkSessionAndNavigate);
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkSessionAndNavigate() async {
    if (!mounted) return;

    final service = LoginService();
    final role = await service.getActiveRole();

    if (!mounted) return;
    if (role == 'employee') {
      Navigator.of(context).pushReplacementNamed('/home');
    } else if (role == 'student') {
      Navigator.of(context).pushReplacementNamed('/student/dashboard');
    } else {
      Navigator.of(context).pushReplacementNamed('/portal');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: AppColors.gradientPrimary,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        const Spacer(flex: 3),

                        // ChakoraHub Logo
                        Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(38),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(8.0),
                          child: Image.asset(
                            'assets/images/logo.png',
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => const Icon(
                              Icons.favorite_rounded,
                              size: 50,
                              color: Color(0xFF00BFA5),
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        const Text(
                          'ChakoraHub',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                        ),

                        const SizedBox(height: 24),

                        // "Truth is Beautiful" theme GIF
                        Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(30),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.asset(
                            'assets/gifs/theme.gif',
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => const Center(
                              child: Text(
                                'TRUTH IS\nBEAUTIFUL',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFF4CAF50),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ),
                        ),

                        const Spacer(flex: 3),

                        const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        ),

                        const SizedBox(height: 16),

                        const Text(
                          'v1.0.0 (2)',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                          ),
                        ),

                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
