import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_config.dart';
import 'secure_token_storage.dart';

class ErrorReporterService {
  ErrorReporterService._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ),
  );

  static final Map<String, DateTime> _recentErrors = {};

  static Future<void> reportError({
    required String message,
    String? stackTrace,
    String level = 'error',
    String? screen,
  }) async {
    try {
      final cleanMsg = message.trim();
      if (cleanMsg.isEmpty) return;

      final key = '${cleanMsg.length > 120 ? cleanMsg.substring(0, 120) : cleanMsg}::${screen ?? ''}';
      final now = DateTime.now();
      final last = _recentErrors[key];
      if (last != null && now.difference(last).inSeconds < 30) {
        return;
      }
      _recentErrors[key] = now;
      if (_recentErrors.length > 100) {
        _recentErrors.clear();
      }

      String? token;
      int? userId;
      String? userName;
      try {
        final prefs = await SharedPreferences.getInstance();
        token = await SecureTokenStorage.getToken();
        userId = prefs.getInt('user_id');
        userName = prefs.getString('user_name');
      } catch (_) {}

      final deviceInfo = kIsWeb
          ? 'Flutter Web'
          : '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

      await _dio.post(
        '/error-logs',
        data: {
          'source': 'app',
          'level': level,
          'message': cleanMsg,
          'stack_trace': stackTrace,
          'screen_or_route': screen,
          'user_id': userId,
          'user_name': userName,
          'device_info': deviceInfo,
          'app_version': 'flutter-mobile',
        },
        options: Options(
          headers: token != null && token.isNotEmpty
              ? {'Authorization': 'Bearer $token'}
              : null,
        ),
      );
    } catch (_) {
      // Never throw from error reporter
    }
  }
}
