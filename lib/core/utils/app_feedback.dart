import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../services/error_reporter_service.dart';

/// أداة موحدة أنيقة لإظهار نتائج العمليات (نجاح / تنبيه / خطأ) برسائل مفهومة للمستخدم
/// مع إرسال التفاصيل التقنية الكاملة سراً إلى لوحة تحكم الأدمن (/error-logs).
class AppFeedback {
  AppFeedback._();

  static final RegExp _arabicChars = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _technicalLeak = RegExp(
    r'SQLSTATE|DioException|SocketException|FormatException|RangeError|TypeError|NoSuchMethodError|Null check|StackTrace|XMLHttpRequest|Failed host lookup|HandshakeException|HttpException|ClientException|RenderBox|LateInitializationError|StateError|Exception:|Error:|\[[0-9]{3}\]|\/var\/www\/|\.php|\.dart|Illuminate\\',
    caseSensitive: false,
  );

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

      if (code == 401) {
        return '[401] غير مصرح — يرجى تسجيل الخروج وإعادة الدخول';
      }
      if (code == 403) {
        return '[403] غير مسموح لهذا الحساب بهذا الإجراء';
      }
      if (code == 404) {
        return '[404] المسار غير موجود على الخادم';
      }
      if (code == 422) {
        return '[422] بيانات غير صالحة أو ناقصة';
      }
      if (code != null && code >= 500) {
        return '[$code] خطأ داخلي في الخادم';
      }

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

  /// تحويل أي خطأ تقني إلى رسالة عربية واضحة ومطمئنة للمستخدم (بدون أكواد أو تفاصيل برمجية)
  static String formatUserFriendlyError(Object error) {
    if (isNetworkError(error)) {
      return 'تحقق من اتصالك بالإنترنت وحاول مرة أخرى.';
    }

    if (error is DioException) {
      final code = error.response?.statusCode;
      final data = error.response?.data;

      if (code != null && code >= 500) {
        return 'حدث عطل مؤقت في الخدمة، تم إبلاغ الدعم الفني تلقائياً — يرجى المحاولة بعد قليل.';
      }
      if (code == 429) {
        return 'أجريت عدة محاولات متتالية، يرجى الانتظار لحظة ثم المحاولة مجدداً.';
      }
      if (code == 401) {
        final srvMsg = _extractCleanArabicServerMessage(data);
        if (srvMsg != null) return srvMsg;
        return 'يرجى تسجيل الدخول مرة أخرى أو التأكد من صحة بيانات الدخول.';
      }
      if (code == 403) {
        final srvMsg = _extractCleanArabicServerMessage(data);
        if (srvMsg != null) return srvMsg;
        return 'عذراً، هذا الإجراء غير متاح لحسابك حالياً.';
      }
      if (code == 404) {
        final srvMsg = _extractCleanArabicServerMessage(data);
        if (srvMsg != null) return srvMsg;
        return 'العنصر المطلوب غير متاح حالياً.';
      }
      if (code == 400 || code == 402 || code == 409 || code == 422) {
        final srvMsg = _extractCleanArabicServerMessage(data);
        if (srvMsg != null) return srvMsg;
        return 'يرجى مراجعة البيانات المدخلة والتأكد من اكتمالها بشكل صحيح.';
      }
      return 'تعذر إتمام الطلب حالياً، يرجى المحاولة مرة أخرى.';
    }

    final text = error.toString().replaceFirst('Exception: ', '').trim();
    if (text.isNotEmpty && _arabicChars.hasMatch(text) && !_technicalLeak.hasMatch(text)) {
      return text;
    }
    return 'حدث خطأ مؤقت، يرجى المحاولة مرة أخرى بعد قليل.';
  }

  static String? _extractCleanArabicServerMessage(dynamic data) {
    if (data is! Map) return null;

    // أولوية لأول رسالة تحقق عربية واضحة إن وجدت
    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      for (final val in errors.values) {
        final candidate = (val is List && val.isNotEmpty) ? val.first?.toString() : val?.toString();
        if (candidate != null) {
          final clean = candidate.trim();
          if (clean.isNotEmpty && _arabicChars.hasMatch(clean) && !_technicalLeak.hasMatch(clean)) {
            return clean;
          }
        }
      }
    }

    final msg = data['message']?.toString().trim();
    if (msg != null &&
        msg.isNotEmpty &&
        _arabicChars.hasMatch(msg) &&
        !_technicalLeak.hasMatch(msg)) {
      return msg;
    }
    return null;
  }

  /// إظهار بطاقة تنبيه عائمة أنيقة للنجاح (بنفس تصميم التنبيهات الموحد)
  static void showSuccess(BuildContext? context, String message, {String title = 'تم بنجاح'}) {
    _showFloatingToast(
      context,
      title: title,
      message: message,
      accentColor: const Color(0xFF00875A),
      iconBgColor: const Color(0xFFE8F5E9),
      icon: Icons.check_circle_rounded,
      duration: const Duration(seconds: 3),
    );
  }

  /// إظهار بطاقة تنبيه معلومات / تحذير لطيفة
  static void showInfo(BuildContext? context, String message, {String title = 'تنبيه'}) {
    _showFloatingToast(
      context,
      title: title,
      message: message,
      accentColor: const Color(0xFFD97706),
      iconBgColor: const Color(0xFFFEF3C7),
      icon: Icons.info_rounded,
      duration: const Duration(seconds: 4),
    );
  }

  /// إظهار رسالة خطأ ودودة ومفهومة للمستخدم مع إرسال التفاصيل التقنية كاملة للوحة الأدمن
  static void showError(BuildContext? context, String action, Object error) {
    final technicalReason = formatError(error);
    ErrorReporterService.reportError(
      message: 'فشل $action: $technicalReason',
      stackTrace: error is Error ? error.stackTrace?.toString() : null,
      screen: action,
    );

    final isNet = isNetworkError(error);
    final friendlyMessage = formatUserFriendlyError(error);

    _showFloatingToast(
      context,
      title: isNet ? 'مشكلة في الاتصال بالإنترنت' : (action.trim().isNotEmpty ? action.trim() : 'تعذر إتمام العملية'),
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
              textDirection: TextDirection.rtl,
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
