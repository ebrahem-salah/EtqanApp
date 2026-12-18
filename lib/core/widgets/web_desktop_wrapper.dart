import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// غلاف أنيق لنسخة الويب على شاشات الكمبيوتر العريضة:
/// يحصر التطبيق في عرض 480px متناسق مع خلفية إتقان وأزرار تحميل الموبايل بجانبه.
class WebDesktopWrapper extends StatelessWidget {
  final Widget child;

  const WebDesktopWrapper({super.key, required this.child});

  static const String _androidDownloadUrl =
      'https://github.com/ebrahem-salah/EtqanApp/actions/runs/49501945086';

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return child;

    final mq = MediaQuery.of(context);
    final screenWidth = mq.size.width;
    final screenHeight = mq.size.height;

    if (screenWidth < 820) {
      return child;
    }

    final bool showSidePanel = screenWidth >= 1060;
    final double sidePanelWidth = showSidePanel
        ? (screenWidth * 0.34).clamp(380.0, 480.0)
        : 0;
    final double frameWidth = showSidePanel
        ? (screenWidth - sidePanelWidth - 88).clamp(560.0, 800.0)
        : (screenWidth - 56).clamp(560.0, 860.0);
    final double frameHeight = (screenHeight - 44).clamp(480.0, 620.0);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                Color(0xFFEAF4EE),
                Color(0xFFFCFBE8),
                Color(0xFFF3F7F4),
              ],
            ),
          ),
          child: Center(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // إطار التابلت بالعرض المتناسق
                    Container(
                      width: frameWidth,
                      height: frameHeight,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                          color: const Color(0xFF08623C).withValues(alpha: 0.25),
                          width: 4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF08623C).withValues(alpha: 0.14),
                            blurRadius: 36,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: MediaQuery(
                          data: mq.copyWith(
                            size: Size(frameWidth, frameHeight),
                            padding: EdgeInsets.zero,
                            viewPadding: EdgeInsets.zero,
                          ),
                          child: child,
                        ),
                      ),
                    ),

                    if (showSidePanel) ...[
                      const SizedBox(width: 28),
                      SizedBox(
                        width: sidePanelWidth,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              height: frameHeight,
                              width: 175,
                              child: Center(
                                child: Image.asset(
                                  'assets/logo/etqan_logo_original.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                            const Text(
                              'منصة إتقان',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF08623C),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'حلقات القرآن والسنة والعلوم الشرعية',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF3A5247),
                              ),
                            ),
                            const SizedBox(height: 18),
                            _buildFeatureItem('حلقات تحفيظ ومراجعة مباشرة بالصوت والفيديو'),
                            const SizedBox(height: 8),
                            _buildFeatureItem('مكتبة إسلامية شاملة بكتب ومصاحف PDF كاملة'),
                            const SizedBox(height: 8),
                            _buildFeatureItem('متابعة أولياء الأمور وتقييمات الحفظ والشهادات'),
                            const SizedBox(height: 24),
                            const Text(
                              'حمّل تطبيق الموبايل:',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF182921),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              children: [
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF08623C),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    elevation: 2,
                                  ),
                                  onPressed: () {
                                    launchUrl(
                                      Uri.parse(_androidDownloadUrl),
                                      mode: LaunchMode.externalApplication,
                                    );
                                  },
                                  icon: const Icon(Icons.android_rounded, size: 22),
                                  label: const Text(
                                    'تحميل للأندرويد (APK)',
                                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: const Color(0xFF182921),
                                    side: const BorderSide(color: Color(0xFFCBD8D1)),
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                  onPressed: () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'نسخة الآيفون (App Store) قيد التجهيز للنشر قريباً بإذن الله',
                                          style: TextStyle(fontFamily: 'Dubai'),
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.apple_rounded, size: 22),
                                  label: const Text(
                                    'آيفون (قريباً)',
                                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5),
                                  ),
                                ),
                              ],
                            ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureItem(String text) {
    return Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: Color(0xFF08623C), size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontFamily: 'Dubai',
              fontSize: 13.5,
              color: Color(0xFF2D4036),
            ),
          ),
        ),
      ],
    );
  }
}
