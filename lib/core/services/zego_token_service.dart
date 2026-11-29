import '../network/api_client.dart';

/// خدمة جلب توكنات ZEGOCLOUD الديناميكية من السيرفر وإدارة الصوت في الخلفية
class ZegoTokenService {
  static final ZegoTokenService _instance = ZegoTokenService._internal();
  factory ZegoTokenService() => _instance;
  ZegoTokenService._internal();

  static final ApiClient _apiClient = ApiClient();

  /// جلب توكن ديناميكي موثّق من سيرفر لارافيل (GET /api/v1/zego-token)
  /// دون تضمين ServerSecret أو AppSign داخل التطبيق
  static Future<String> fetchServerToken({
    required String roomId,
    int durationSeconds = 7200,
  }) async {
    final res = await _apiClient.getZegoToken(
      roomId: roomId,
      durationSeconds: durationSeconds,
    );
    final data = res.data;
    final token = (data is Map ? (data['data']?['token'] ?? data['token']) : null)
        ?.toString()
        .trim();
    if (token == null || token.isEmpty) {
      throw Exception('لم يتم استلام توكن Zego من السيرفر');
    }
    return token;
  }

  /// إعدادات الصوت في الخلفية (Background Audio & Wakelock)
  /// لضمان استمرار سماع التسميع وحلقة القرآن حتى في حال إغلاق أو قفل شاشة الهاتف
  static Map<String, dynamic> getBackgroundAudioConfig() {
    return {
      'enableBackgroundAudio': true,
      'keepAliveWhenScreenOff': true,
      'audioFocusMode': 'focusGainTransientMayDuck', // خفض الأصوات الأخرى مع استمرار التلاوة
      'bluetoothHeadsetSupport': true,
      'echoCancellation': true, // إلغاء صدى الصوت لضمان نقاء قراءة القرآن
      'noiseSuppression': true, // حجب الضوضاء المحيطة
    };
  }
}
