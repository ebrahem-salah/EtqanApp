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
        backgroundColor: const Color(0xFF103525),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Soft radial emerald glow
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.1),
                  radius: 0.85,
                  colors: [
                    const Color(0xFF265840).withValues(alpha: 0.65),
                    const Color(0xFF103525),
                  ],
                ),
              ),
            ),

            // Triple concentric Islamic arches
            AnimatedBuilder(
              animation: _arcTrace,
              builder: (_, __) => CustomPaint(
                painter: _ModernArchesPainter(progress: _arcTrace.value),
                size: Size.infinite,
              ),
            ),

            // Center emblem arch card + copy
            Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, __) => Opacity(
                  opacity: _fadeAnimation.value.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, _markSlide.value),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 112,
                          height: 140,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFEF9),
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(56),
                              topRight: Radius.circular(56),
                              bottomLeft: Radius.circular(18),
                              bottomRight: Radius.circular(18),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 32,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(20),
                          child: Image.asset(
                            'assets/logo/etqan_launcher_icon.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Image.asset(
                              AppAssets.logo,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'أهلاً بك في إتقان',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFF5FAF3),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'حلقات القرآن والعلوم الشرعية',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 13.5,
                            color: Color(0xFFC4D9CB),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModernArchesPainter extends CustomPainter {
  final double progress;
  _ModernArchesPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final bottomY = size.height + 8;

    final radii = [
      size.width * 0.34,
      size.width * 0.42,
      size.width * 0.50,
    ];
    final opacities = [0.22, 0.28, 0.36];

    for (var i = 0; i < radii.length; i++) {
      final w = radii[i] * 2;
      final h = size.height * (0.64 + i * 0.06);
      final rect = Rect.fromLTWH(centerX - radii[i], bottomY - h, w, h);
      final rrect = RRect.fromRectAndCorners(
        rect,
        topLeft: Radius.circular(radii[i]),
        topRight: Radius.circular(radii[i]),
      );
      final paint = Paint()
        ..color = const Color(0xFFC6E8CB).withValues(alpha: opacities[i] * progress)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawRRect(rrect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ModernArchesPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
