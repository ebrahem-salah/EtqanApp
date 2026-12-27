import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/language_provider.dart';
import '../services/error_reporter_service.dart';

/// أداة موحدة أنيقة لإظهار نتائج العمليات (نجاح / تنبيه / خطأ) برسائل مفهومة للمستخدم (عربي + إنجليزي)
/// مع إرسال التفاصيل التقنية الكاملة سراً إلى لوحة تحكم الأدمن (/error-logs).
class AppFeedback {
  AppFeedback._();

  static final RegExp _arabicChars = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _technicalLeak = RegExp(
    r'SQLSTATE|DioException|SocketException|FormatException|RangeError|TypeError|NoSuchMethodError|Null check|StackTrace|XMLHttpRequest|Failed host lookup|HandshakeException|HttpException|ClientException|RenderBox|LateInitializationError|StateError|Exception:|Error:|\[[0-9]{3}\]|\/var\/www\/|\.php|\.dart|Illuminate\\',
    caseSensitive: false,
  );

  static bool _isArabic(BuildContext? context) {
    if (context == null) return true;
    try {
      return Provider.of<LanguageProvider>(context, listen: false).isArabic;
    } catch (_) {
      return Localizations.maybeLocaleOf(context)?.languageCode != 'en';
    }
  }

  /// استخراج سبب الخطأ التقني الكامل (يُستخدم داخلياً وللتبليغ في لوحة الأدمن /error-logs)
  static String formatError(Object error) {
    if (error is DioException) {
      final code = error.response?.statusCode;
      final data = error.response?.data;

      if (data is Map) {
        final msg = data['message']?.toString();
        final errors = data['errors'];
        final List<String> details = [];
        if (errors is Map) {
          for (final entry in errors.entries) {
            final val = entry.value;
            if (val is List && val.isNotEmpty) {
              details.add('${entry.key}: ${val.join("، ")}');
            } else if (val != null) {
              details.add('${entry.key}: $val');
            }
          }
        }
        final combined = [
          if (msg != null && msg.isNotEmpty) msg,
          if (details.isNotEmpty) details.join(' | '),
        ].join(' — ');
        if (combined.isNotEmpty) {
          return code != null ? '[$code] $combined' : combined;
        }
      }

      if (code == 401) return '[401] Unauthorized';
      if (code == 403) return '[403] Forbidden';
      if (code == 404) return '[404] Not Found';
      if (code == 422) return '[422] Validation Error';
      if (code != null && code >= 500) return '[$code] Server Error';

      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'انتهت مهلة الاتصال بالخادم (Timeout)';
        case DioExceptionType.connectionError:
          return 'تعذر الاتصال بالإنترنت أو الخادم';
        default:
          return error.message ?? error.toString();
      }
    }

    return error.toString().replaceFirst('Exception: ', '');
  }

  /// هل الخطأ سببه شبكة الإنترنت أو بطء الاتصال؟
  static bool isNetworkError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.connectionError) {
        return true;
      }
    }
    final raw = error.toString().toLowerCase();
    return raw.contains('socketexception') ||
        raw.contains('failed host lookup') ||
        raw.contains('network is unreachable') ||
        raw.contains('connection error') ||
        raw.contains('connection timed out') ||
        raw.contains('xmlhttprequest');
  }

  /// تحويل أي خطأ تقني إلى رسالة واضحة ومطمئنة للمستخدم (عربي أو إنجليزي، بدون أكواد تقنية)
  static String formatUserFriendlyError(Object error, {bool isArabic = true}) {
    if (isNetworkError(error)) {
      return isArabic
          ? 'تحقق من اتصالك بالإنترنت وحاول مرة أخرى.'
          : 'Please check your internet connection and try again.';
    }

    if (error is DioException) {
      final code = error.response?.statusCode;
      final data = error.response?.data;

      if (code != null && code >= 500) {
        return isArabic
            ? 'حدث عطل مؤقت في الخدمة، تم إبلاغ الدعم الفني تلقائياً — يرجى المحاولة بعد قليل.'
            : 'A temporary service issue occurred. Our support team was notified — please try again shortly.';
      }
      if (code == 429) {
        return isArabic
            ? 'أجريت عدة محاولات متتالية، يرجى الانتظار لحظة ثم المحاولة مجدداً.'
            : 'Too many attempts. Please wait a moment and try again.';
      }
      if (code == 401) {
        final srvMsg = _extractCleanServerMessage(data, isArabic: isArabic);
        if (srvMsg != null) return srvMsg;
        return isArabic
            ? 'يرجى تسجيل الدخول مرة أخرى أو التأكد من صحة بيانات الدخول.'
            : 'Please sign in again or verify your credentials.';
      }
      if (code == 403) {
        final srvMsg = _extractCleanServerMessage(data, isArabic: isArabic);
        if (srvMsg != null) return srvMsg;
        return isArabic
            ? 'عذراً، هذا الإجراء غير متاح لحسابك حالياً.'
            : 'Sorry, this action is not available for your account.';
      }
      if (code == 404) {
        final srvMsg = _extractCleanServerMessage(data, isArabic: isArabic);
        if (srvMsg != null) return srvMsg;
        return isArabic
            ? 'العنصر المطلوب غير متاح حالياً.'
            : 'The requested item is currently unavailable.';
      }
      if (code == 400 || code == 402 || code == 409 || code == 422) {
        final srvMsg = _extractCleanServerMessage(data, isArabic: isArabic);
        if (srvMsg != null) return srvMsg;
        return isArabic
            ? 'يرجى مراجعة البيانات المدخلة والتأكد من اكتمالها بشكل صحيح.'
            : 'Please review the entered details and make sure they are valid.';
      }
      return isArabic
          ? 'تعذر إتمام الطلب حالياً، يرجى المحاولة مرة أخرى.'
          : 'Could not complete your request right now. Please try again.';
    }

    final text = error.toString().replaceFirst('Exception: ', '').trim();
    if (text.isNotEmpty && !_technicalLeak.hasMatch(text)) {
      if (isArabic && _arabicChars.hasMatch(text)) return text;
      if (!isArabic && !_arabicChars.hasMatch(text)) return text;
    }
    return isArabic
        ? 'حدث خطأ مؤقت، يرجى المحاولة مرة أخرى بعد قليل.'
        : 'A temporary error occurred. Please try again shortly.';
  }

  static String? _extractCleanServerMessage(dynamic data, {required bool isArabic}) {
    if (data is! Map) return null;

    bool matchesLang(String s) {
      if (s.isEmpty || _technicalLeak.hasMatch(s)) return false;
      return isArabic ? _arabicChars.hasMatch(s) : !_arabicChars.hasMatch(s);
    }

    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      for (final val in errors.values) {
        final candidate = (val is List && val.isNotEmpty) ? val.first?.toString() : val?.toString();
        if (candidate != null && matchesLang(candidate.trim())) {
          return candidate.trim();
        }
      }
    }

    final msg = data['message']?.toString().trim();
    if (msg != null && matchesLang(msg)) {
      return msg;
    }
    return null;
  }

  /// إظهار بطاقة تنبيه عائمة أنيقة للنجاح
  static void showSuccess(BuildContext? context, String message, {String? title}) {
    final isAr = _isArabic(context);
    _showFloatingToast(
      context,
      title: title ?? (isAr ? 'تم بنجاح' : 'Success'),
      message: message,
      accentColor: const Color(0xFF00875A),
      iconBgColor: const Color(0xFFE8F5E9),
      icon: Icons.check_circle_rounded,
      duration: const Duration(seconds: 3),
    );
  }

  /// إظهار بطاقة تنبيه معلومات / تحذير لطيفة
  static void showInfo(BuildContext? context, String message, {String? title}) {
    final isAr = _isArabic(context);
    _showFloatingToast(
      context,
      title: title ?? (isAr ? 'تنبيه' : 'Notice'),
      message: message,
      accentColor: const Color(0xFFD97706),
      iconBgColor: const Color(0xFFFEF3C7),
      icon: Icons.info_rounded,
      duration: const Duration(seconds: 4),
    );
  }

  /// إظهار رسالة خطأ ودودة ومفهومة للمستخدم مع إرسال التفاصيل التقنية كاملة للوحة الأدمن
  static void showError(BuildContext? context, String action, Object error) {
    final isAr = _isArabic(context);
    final technicalReason = formatError(error);
    ErrorReporterService.reportError(
      message: 'فشل $action: $technicalReason',
      stackTrace: error is Error ? error.stackTrace?.toString() : null,
      screen: action,
    );

    final isNet = isNetworkError(error);
    final friendlyMessage = formatUserFriendlyError(error, isArabic: isAr);

    final fallbackTitle = isAr ? 'تعذر إتمام العملية' : 'Action Could Not Complete';
    final cleanTitle = action.trim().isNotEmpty && (isAr || !_arabicChars.hasMatch(action))
        ? action.trim()
        : fallbackTitle;

    _showFloatingToast(
      context,
      title: isNet ? (isAr ? 'مشكلة في الاتصال بالإنترنت' : 'Connection Issue') : cleanTitle,
      message: friendlyMessage,
      accentColor: isNet ? const Color(0xFFD97706) : const Color(0xFFDC2626),
      iconBgColor: isNet ? const Color(0xFFFEF3C7) : const Color(0xFFFEE2E2),
      icon: isNet ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
      duration: const Duration(seconds: 4),
    );
  }

  static void _showFloatingToast(
    BuildContext? context, {
    required String title,
    required String message,
    required Color accentColor,
    required Color iconBgColor,
    required IconData icon,
    required Duration duration,
  }) {
    if (context == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final isAr = _isArabic(context);

    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        duration: duration,
        content: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Directionality(
              textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accentColor.withValues(alpha: 0.25), width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: 5, color: accentColor),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: iconBgColor,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(icon, color: accentColor, size: 20),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                          color: accentColor,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        message,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 12.5,
                                          color: Color(0xFF1F2937),
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () => messenger.hideCurrentSnackBar(),
                                  borderRadius: BorderRadius.circular(12),
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(Icons.close_rounded, size: 17, color: Color(0xFF9CA3AF)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
