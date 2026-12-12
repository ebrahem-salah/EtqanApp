import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_assets.dart';
import '../../core/network/api_client.dart';
import '../auth/login_screen.dart';
import '../student/student_home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _markSlide;
  late Animation<double> _fadeAnimation;
  late Animation<double> _arcTrace;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _markSlide = Tween<double>(begin: 34.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.15, 0.68, curve: Curves.easeOutBack),
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.15, 0.72, curve: Curves.easeOut),
      ),
    );

    _arcTrace = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.65, curve: Curves.easeInOutCubic),
      ),
    );

    _controller.forward();

    Future.delayed(const Duration(milliseconds: 2900), _navigateNext);
  }

  Future<void> _navigateNext() async {
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString('auth_token');
    bool hasToken = savedToken != null &&
        savedToken.isNotEmpty &&
        !savedToken.startsWith('offline_session_') &&
        !savedToken.startsWith('otp_session_') &&
        !savedToken.startsWith('google_token_') &&
        !savedToken.startsWith('apple_token_');

    if (hasToken) {
      try {
        await ApiClient().getProfile();
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) {
          await prefs.remove('auth_token');
          hasToken = false;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => hasToken ? const StudentHomeScreen() : const LoginScreen(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (_, __) => Opacity(
              opacity: _fadeAnimation.value.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, _markSlide.value),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/logo/etqan_splash_square.png',
                      width: 185,
                      height: 185,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Image.asset(
                        AppAssets.logo,
                        width: 185,
                        height: 185,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'أهلاً بك في إتقان',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF08623C),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'حلقات القرآن والسنة والعلوم الشرعية',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 13.5,
                        color: Color(0xFF53665C),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
