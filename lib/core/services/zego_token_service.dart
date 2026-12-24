import '../network/api_client.dart';

/// خدمة جلب توكنات ZEGOCLOUD الديناميكية من السيرفر وإدارة الصوت في الخلفية
class ZegoTokenService {
  static final ZegoTokenService _instance = ZegoTokenService._internal();
  factory ZegoTokenService() => _instance;
  ZegoTokenService._internal();

  static final ApiClient _apiClient = ApiClient();

  /// جلب توكن ديناميكي وإعدادات البث من سيرفر لارافيل (GET /api/v1/zego-token)
  /// دون تضمين ServerSecret أو AppSign داخل التطبيق
  static Future<({int appId, String token, String appSign})> fetchServerCredentials({
    required String roomId,
    int durationSeconds = 7200,
  }) async {
    final res = await _apiClient.getZegoToken(
      roomId: roomId,
      durationSeconds: durationSeconds,
    );
    final data = res.data;
    final payload = data is Map && data['data'] is Map ? data['data'] as Map : (data is Map ? data : {});
    final appId = int.tryParse('${payload['app_id'] ?? ''}') ?? 0;
    final token = (payload['token'] ?? '').toString().trim();
    final appSign = (payload['app_sign'] ?? '').toString().trim();
    if (token.isEmpty && appSign.isEmpty) {
      throw Exception('لم يتم استلام بيانات Zego من السيرفر');
    }
    return (appId: appId, token: token, appSign: appSign);
  }

  static Future<String> fetchServerToken({
    required String roomId,
    int durationSeconds = 7200,
  }) async {
    final creds = await fetchServerCredentials(
      roomId: roomId,
      durationSeconds: durationSeconds,
    );
    return creds.token;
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
