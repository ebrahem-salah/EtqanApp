import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/deep_link_service.dart';

/// غلاف الويب المتجاوب لمنصة إتقان:
/// - في شاشة تسجيل الدخول: خلفية هادئة مع البطاقة المزدوجة الموحدة (Option 1 Split Card).
/// - بعد تسجيل الدخول (أو التصفح كزائر): مساحة عمل واسعة للكمبيوتر مع شريط جانبي أنيق وزر تحميل APK مباشر + QR (Option 3 Shell).
class WebDesktopWrapper extends StatelessWidget {
  final Widget child;

  const WebDesktopWrapper({super.key, required this.child});

  static const String androidDownloadUrl =
      'https://etqan.ebnywep.com/downloads/etqan.apk';
  static const String appVersionLabel = 'v1.0.17';
  static const String privacyUrl = 'https://etqan.ebnywep.com/privacy-policy';
  static const String termsUrl = 'https://etqan.ebnywep.com/terms';

  static int _authRouteDepth = 0;
  static final ValueNotifier<bool> isAuthView = ValueNotifier<bool>(false);

  static void enterAuthView() {
    _authRouteDepth++;
    _syncAuthView();
  }

  static void exitAuthView() {
    if (_authRouteDepth > 0) _authRouteDepth--;
    _syncAuthView();
  }

  static void _syncAuthView() {
    final next = _authRouteDepth > 0;
    if (isAuthView.value == next) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      isAuthView.value = _authRouteDepth > 0;
    });
  }

  static Future<void> openDownload() async {
    await launchUrl(
      Uri.parse(androidDownloadUrl),
      mode: LaunchMode.externalApplication,
    );
  }

  static Future<void> openExternal(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  static void showQrDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text(
            'تحميل تطبيق إتقان للأندرويد',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Dubai',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF08623C),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFD5E3DA)),
                ),
                child: QrImageView(
                  data: androidDownloadUrl,
                  version: QrVersions.auto,
                  size: 190,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF08623C),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF103525),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'امسح الرمز بكاميرا جوال الأندرويد للتحميل المباشر',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 13,
                  color: Color(0xFF475C51),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '$appVersionLabel • رابط مباشر من الموقع',
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 11.5,
                  color: Color(0xFF08623C),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF08623C),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              onPressed: openDownload,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text(
                'تحميل مباشر (APK)',
                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return child;

    final mq = MediaQuery.of(context);
    final screenWidth = mq.size.width;
    final screenHeight = mq.size.height;

    if (screenWidth < 860) {
      return child;
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        type: MaterialType.transparency,
        child: ValueListenableBuilder<bool>(
        valueListenable: isAuthView,
        builder: (context, inAuth, _) {
          if (inAuth) {
            // Option 1: خلفية هادئة فقط مع ترك LoginScreen يعرض البطاقة المزدوجة 50/50 كاملة بدون شريط مقصوص
            return EtqanDesktopBackdrop(
              child: child,
            );
          }

          // Option 3 Shell: مساحة عمل واسعة ومريحة للكمبيوتر مع شريط جانبي أنيق وزر تحميل APK مباشر + QR
          final bool showRail = screenWidth >= 1120;
          final double railWidth = showRail ? 210 : 0;
          final double horizontalPad = showRail ? 44 : 32;
          final double contentWidth =
              (screenWidth - railWidth - horizontalPad).clamp(720.0, 1180.0);
          final double contentHeight = (screenHeight - 36).clamp(540.0, 920.0);

          return EtqanDesktopBackdrop(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Container(
                  width: contentWidth + railWidth,
                  height: contentHeight,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0xFF08623C).withValues(alpha: 0.16),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF08623C).withValues(alpha: 0.12),
                        blurRadius: 34,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22.5),
                    child: Row(
                      children: [
                        if (showRail)
                          _DesktopBrandRail(
                            width: railWidth,
                          ),
                        Expanded(
                          child: MediaQuery(
                            data: mq.copyWith(
                              size: Size(contentWidth, contentHeight),
                              padding: EdgeInsets.zero,
                              viewPadding: EdgeInsets.zero,
                            ),
                            child: child,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        ),
      ),
    );
  }
}

/// خلفية سطح المكتب الهادئة بألوان إتقان مع نقش هندسي شفاف في الزوايا
class EtqanDesktopBackdrop extends StatelessWidget {
  final Widget child;
  final bool showFooter;

  const EtqanDesktopBackdrop({
    super.key,
    required this.child,
    this.showFooter = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFFCFBE8),
            Color(0xFFF3F8F4),
            Color(0xFFE7F2EC),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: EtqanIslamicPatternPainter(
                  color: const Color(0xFF08623C).withValues(alpha: 0.045),
                  step: 84,
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
          if (showFooter)
            Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: EtqanWebFooterLinks(),
            ),
        ],
      ),
    );
  }
}

class EtqanWebFooterLinks extends StatelessWidget {
  const EtqanWebFooterLinks({super.key});

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontFamily: 'Dubai',
      fontSize: 12,
      color: Color(0xFF53665C),
      fontWeight: FontWeight.w500,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      children: [
        InkWell(
          onTap: () => WebDesktopWrapper.openExternal(WebDesktopWrapper.privacyUrl),
          child: const Text('سياسة الخصوصية', style: style),
        ),
        const Text('•', style: style),
        InkWell(
          onTap: () => WebDesktopWrapper.openExternal(WebDesktopWrapper.termsUrl),
          child: const Text('الشروط والأحكام', style: style),
        ),
        const Text('•', style: style),
        const Text('etqan.ebnywep.com', style: style),
      ],
    );
  }
}

/// الشريط الجانبي الأخضر الأنيق للنسخة الواسعة بعد تسجيل الدخول (تمهيداً للتوسع الكامل للخيار 3)
class _DesktopBrandRail extends StatelessWidget {
  final double width;

  const _DesktopBrandRail({required this.width});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF0A6C43),
            Color(0xFF08623C),
            Color(0xFF064B2E),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: EtqanIslamicPatternPainter(
                  color: Colors.white.withValues(alpha: 0.05),
                  step: 56,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFEF9),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'assets/logo/etqan_logo_original.png',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'منصة إتقان',
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const Text(
                  'حلقات القرآن والسنة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 12,
                    color: Color(0xFFC6E3D4),
                  ),
                ),
                const SizedBox(height: 20),
                Divider(color: Colors.white.withValues(alpha: 0.16), height: 1),
                const SizedBox(height: 16),
                // أزرار تنقّل سريعة دائمة على الكمبيوتر حتى لا يعلق المستخدم في أي صفحة
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () {
                      final nav = DeepLinkService.navigatorKey.currentState;
                      if (nav != null && nav.canPop()) {
                        nav.maybePop();
                      }
                    },
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                      foregroundColor: Colors.white,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: const Text(
                      'رجوع',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 13.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () {
                      final nav = DeepLinkService.navigatorKey.currentState;
                      if (nav != null) {
                        nav.popUntil((route) => route.isFirst);
                      }
                    },
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                      foregroundColor: Colors.white,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.home_rounded, size: 18),
                    label: const Text(
                      'الصفحة الرئيسية',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 13.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: QrImageView(
                    data: WebDesktopWrapper.androidDownloadUrl,
                    version: QrVersions.auto,
                    size: 108,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF08623C),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Color(0xFF103525),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'امسح لتحميل الأندرويد',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 11,
                    color: Color(0xFFD6ECE0),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF08623C),
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    onPressed: WebDesktopWrapper.openDownload,
                    icon: const Icon(Icons.android_rounded, size: 18),
                    label: const Text(
                      'تحميل APK مباشر',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => WebDesktopWrapper.showQrDialog(context),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFD6ECE0),
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                  ),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                  label: const Text(
                    'تكبير رمز QR',
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5),
                  ),
                ),
                const SizedBox(height: 14),
                Divider(color: Colors.white.withValues(alpha: 0.16), height: 1),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    InkWell(
                      onTap: () => WebDesktopWrapper.openExternal(WebDesktopWrapper.privacyUrl),
                      child: const Text(
                        'الخصوصية',
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 11,
                          color: Color(0xFFC6E3D4),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text('•', style: TextStyle(color: Color(0xFFC6E3D4), fontSize: 11)),
                    ),
                    InkWell(
                      onTap: () => WebDesktopWrapper.openExternal(WebDesktopWrapper.termsUrl),
                      child: const Text(
                        'الشروط',
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 11,
                          color: Color(0xFFC6E3D4),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// لوحة الهوية الخضراء داخل بطاقة تسجيل الدخول المزدوجة (Option 1)
class EtqanSplitBrandPanel extends StatelessWidget {
  const EtqanSplitBrandPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF0A6C43),
            Color(0xFF08623C),
            Color(0xFF06482C),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: EtqanIslamicPatternPainter(
                  color: Colors.white.withValues(alpha: 0.055),
                  step: 64,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // الشعار المتناسق والعنوان
                Column(
                  children: [
                    Container(
                      width: 88,
                      height: 88,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFEF9),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Image.asset(
                        'assets/logo/etqan_logo_original.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'منصة إتقان',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'حلقات القرآن والسنة والعلوم الشرعية',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFD0ECDD),
                      ),
                    ),
                  ],
                ),

                // المميزات الثلاث
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      _BrandFeatureRow('حلقات تحفيظ ومراجعة مباشرة بالصوت والفيديو'),
                      SizedBox(height: 11),
                      _BrandFeatureRow('مكتبة إسلامية شاملة بمصاحف وكتب PDF'),
                      SizedBox(height: 11),
                      _BrandFeatureRow('متابعة أولياء الأمور وتقييمات الحفظ والشهادات'),
                    ],
                  ),
                ),

                // بطاقة التحميل المباشر + QR Code
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF08623C),
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: WebDesktopWrapper.openDownload,
                              child: const Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.android_rounded, size: 19, color: Color(0xFF08623C)),
                                      SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'تحميل مباشر للأندرويد',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Dubai',
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF08623C),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '${WebDesktopWrapper.appVersionLabel} • APK سريع من الموقع',
                                    style: TextStyle(
                                      fontFamily: 'Dubai',
                                      fontSize: 10.5,
                                      color: Color(0xFF3E6A55),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.24),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.apple_rounded, size: 15, color: Colors.white70),
                                  SizedBox(width: 5),
                                  Text(
                                    'آيفون (قريباً على App Store)',
                                    style: TextStyle(
                                      fontFamily: 'Dubai',
                                      fontSize: 11.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () => WebDesktopWrapper.showQrDialog(context),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: QrImageView(
                                data: WebDesktopWrapper.androidDownloadUrl,
                                version: QrVersions.auto,
                                size: 78,
                                eyeStyle: const QrEyeStyle(
                                  eyeShape: QrEyeShape.square,
                                  color: Color(0xFF08623C),
                                ),
                                dataModuleStyle: const QrDataModuleStyle(
                                  dataModuleShape: QrDataModuleShape.square,
                                  color: Color(0xFF103525),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'امسح للتحميل',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 10.5,
                                color: Color(0xFFD9F0E3),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandFeatureRow extends StatelessWidget {
  final String text;
  const _BrandFeatureRow(this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: const Color(0xFF9CE2BC).withValues(alpha: 0.22),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_rounded,
            color: Color(0xFFB5F5D1),
            size: 15,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontFamily: 'Dubai',
              fontSize: 13.5,
              color: Color(0xFFEAF7F0),
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

/// رسام نقش النجمة الإسلامية الثمانية الهندسية بخطوط خفيفة للغاية
class EtqanIslamicPatternPainter extends CustomPainter {
  final Color color;
  final double step;

  const EtqanIslamicPatternPainter({
    required this.color,
    this.step = 64,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final double radius = step * 0.34;
    for (double y = step / 2; y < size.height + step; y += step) {
      for (double x = step / 2; x < size.width + step; x += step) {
        final center = Offset(x, y);
        _drawOctagram(canvas, center, radius, paint);
      }
    }
  }

  void _drawOctagram(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (int i = 0; i < 8; i++) {
      final a = (i * math.pi / 4);
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);

    final innerR = r * 0.68;
    final diamond = Path()
      ..moveTo(c.dx, c.dy - innerR)
      ..lineTo(c.dx + innerR, c.dy)
      ..lineTo(c.dx, c.dy + innerR)
      ..lineTo(c.dx - innerR, c.dy)
      ..close();
    canvas.drawPath(diamond, paint);
  }

  @override
  bool shouldRepaint(covariant EtqanIslamicPatternPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.step != step;
}
