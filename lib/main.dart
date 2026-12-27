import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'core/services/notification_service.dart';
import 'core/services/deep_link_service.dart';
import 'core/services/error_reporter_service.dart';
import 'core/widgets/web_desktop_wrapper.dart';
import 'providers/auth_provider.dart';
import 'providers/language_provider.dart';
import 'screens/splash/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // التقاط أخطاء الواجهة في Flutter وإرسالها للوحة التحكم
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    ErrorReporterService.reportError(
      message: details.exceptionAsString(),
      stackTrace: details.stack?.toString(),
      level: 'error',
      screen: details.context?.toString(),
    );
  };

  // التقاط الأخطاء غير المتزامنة في التطبيق وإرسالها للوحة التحكم
  PlatformDispatcher.instance.onError = (error, stack) {
    ErrorReporterService.reportError(
      message: error.toString(),
      stackTrace: stack.toString(),
      level: 'fatal',
    );
    return true;
  };

  // منع الشاشة البيضاء في النسخة النهائية وإظهار رسالة واضحة مع زر رجوع
  ErrorWidget.builder = (FlutterErrorDetails details) {
    ErrorReporterService.reportError(
      message: 'Widget Build Error: ${details.exceptionAsString()}',
      stackTrace: details.stack?.toString(),
      level: 'fatal',
    );
    return Material(
      color: const Color(0xFFFCFBE8),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFD6E4DA)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: Color(0xFFFEF3C7),
                    child: Icon(Icons.refresh_rounded, color: Color(0xFFD97706), size: 30),
                  ),
                  SizedBox(height: 14),
                  Text(
                    'حدث عطل مؤقت في عرض هذه الصفحة / Temporary display issue',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 15.5, fontWeight: FontWeight.bold, color: Color(0xFF182921)),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'تم إبلاغ فريق الدعم الفني تلقائياً، يرجى الرجوع والمحاولة مرة أخرى.\nOur support team has been notified. Please go back and try again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 12.5, color: Color(0xFF53665C), height: 1.45),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  };

  // 1. تهيئة خدمة الإشعارات اللحظية والمنبهات لنظامي أندرويد وآبل
  await NotificationService().initialize(
    onSelectNotification: (payload) {
      if (payload != null && payload.startsWith('circle_')) {
        final id = int.tryParse(payload.replaceAll('circle_', ''));
        if (id != null) {
          DeepLinkService.instance.handleIncomingUri(Uri.parse('etqan://circle/$id'));
        }
      }
    },
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ],
      child: const EtqanApp(),
    ),
  );
}

class EtqanApp extends StatelessWidget {
  const EtqanApp({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context);
    return MaterialApp(
      navigatorKey: DeepLinkService.navigatorKey,
      title: lang.tr('إتقان', 'Etqan'),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: lang.locale,
      supportedLocales: const [
        Locale('ar', 'SA'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final wrapped = ColoredBox(
          color: const Color(0xFF1A1A1A),
          child: SafeArea(
            top: false,
            left: false,
            right: false,
            bottom: true,
            child: child ?? const SizedBox.shrink(),
          ),
        );
        return WebDesktopWrapper(child: wrapped);
      },
      home: const SplashScreen(),
    );
  }
}
