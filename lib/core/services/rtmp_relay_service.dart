import 'package:shared_preferences/shared_preferences.dart';

class RtmpRelayConfig {
  final bool enabled;
  final String youtubeKeyOrUrl;
  final String facebookKeyOrUrl;
  final String customRtmpUrl;

  const RtmpRelayConfig({
    this.enabled = false,
    this.youtubeKeyOrUrl = '',
    this.facebookKeyOrUrl = '',
    this.customRtmpUrl = '',
  });

  List<String> get resolvedTargetUrls {
    if (!enabled) return const [];
    final urls = <String>[];

    final yt = youtubeKeyOrUrl.trim();
    if (yt.isNotEmpty) {
      urls.add(
        yt.startsWith('rtmp://') || yt.startsWith('rtmps://')
            ? yt
            : 'rtmp://a.rtmp.youtube.com/live2/$yt',
      );
    }

    final fb = facebookKeyOrUrl.trim();
    if (fb.isNotEmpty) {
      urls.add(
        fb.startsWith('rtmp://') || fb.startsWith('rtmps://')
            ? fb
            : 'rtmps://live-api-s.facebook.com:443/rtmp/$fb',
      );
    }

    final custom = customRtmpUrl.trim();
    if (custom.isNotEmpty &&
        (custom.startsWith('rtmp://') || custom.startsWith('rtmps://'))) {
      urls.add(custom);
    }

    return urls;
  }
}

/// حفظ وإدارة مفاتيح البث المتزامن (YouTube / Facebook / Custom RTMP) للشيخ
class RtmpRelayService {
  RtmpRelayService._();

  static const _kEnabled = 'etqan_rtmp_enabled';
  static const _kYoutube = 'etqan_rtmp_youtube';
  static const _kFacebook = 'etqan_rtmp_facebook';
  static const _kCustom = 'etqan_rtmp_custom';

  static Future<RtmpRelayConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    return RtmpRelayConfig(
      enabled: prefs.getBool(_kEnabled) ?? false,
      youtubeKeyOrUrl: prefs.getString(_kYoutube) ?? '',
      facebookKeyOrUrl: prefs.getString(_kFacebook) ?? '',
      customRtmpUrl: prefs.getString(_kCustom) ?? '',
    );
  }

  static Future<void> save(RtmpRelayConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, config.enabled);
    await prefs.setString(_kYoutube, config.youtubeKeyOrUrl.trim());
    await prefs.setString(_kFacebook, config.facebookKeyOrUrl.trim());
    await prefs.setString(_kCustom, config.customRtmpUrl.trim());
  }
}
