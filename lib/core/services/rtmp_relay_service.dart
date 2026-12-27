import 'package:shared_preferences/shared_preferences.dart';
import '../network/api_client.dart';

class SheikhStreamChannel {
  final int id;
  final String platform; // youtube | facebook | tiktok | twitch | x | instagram | custom
  final String label;
  final String rtmpUrl;
  final String streamKey;
  final String resolvedRtmpUrl;
  final bool isEnabled;

  const SheikhStreamChannel({
    required this.id,
    required this.platform,
    required this.label,
    this.rtmpUrl = '',
    this.streamKey = '',
    this.resolvedRtmpUrl = '',
    this.isEnabled = true,
  });

  factory SheikhStreamChannel.fromJson(Map<String, dynamic> json) {
    final platform = (json['platform'] ?? 'custom').toString();
    final rtmp = (json['rtmp_url'] ?? '').toString();
    final key = (json['stream_key'] ?? '').toString();
    final resolved = (json['resolved_rtmp_url'] ?? '').toString().trim();
    return SheikhStreamChannel(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      platform: platform,
      label: (json['label'] ?? platformLabel(platform)).toString(),
      rtmpUrl: rtmp,
      streamKey: key,
      resolvedRtmpUrl: resolved.isNotEmpty ? resolved : resolveUrl(platform, rtmp, key),
      isEnabled: json['is_enabled'] != false,
    );
  }

  static String platformLabel(String platform) {
    switch (platform) {
      case 'youtube':
        return 'يوتيوب (YouTube)';
      case 'facebook':
        return 'فيسبوك (Facebook)';
      case 'tiktok':
        return 'تيك توك (TikTok)';
      case 'twitch':
        return 'تويتش (Twitch)';
      case 'x':
        return 'إكس / تويتر (X)';
      case 'instagram':
        return 'إنستغرام (Instagram)';
      default:
        return 'قناة RTMP مخصصة';
    }
  }

  static String resolveUrl(String platform, String rtmpUrl, String streamKey) {
    final url = rtmpUrl.trim();
    final key = streamKey.trim();

    if (url.isNotEmpty && (url.startsWith('rtmp://') || url.startsWith('rtmps://'))) {
      if (key.isNotEmpty && !url.contains(key)) {
        final base = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
        final suffix = key.startsWith('/') ? key.substring(1) : key;
        return '$base/$suffix';
      }
      return url;
    }

    if (key.isNotEmpty && (key.startsWith('rtmp://') || key.startsWith('rtmps://'))) {
      return key;
    }

    if (key.isEmpty) return '';

    switch (platform) {
      case 'youtube':
        return 'rtmp://a.rtmp.youtube.com/live2/$key';
      case 'facebook':
        return 'rtmps://live-api-s.facebook.com:443/rtmp/$key';
      case 'twitch':
        return 'rtmp://live.twitch.tv/app/$key';
      case 'instagram':
        return 'rtmps://live-upload.instagram.com:443/rtmp/$key';
      default:
        return '';
    }
  }
}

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

    final yt = SheikhStreamChannel.resolveUrl('youtube', '', youtubeKeyOrUrl);
    if (yt.isNotEmpty) urls.add(yt);

    final fb = SheikhStreamChannel.resolveUrl('facebook', '', facebookKeyOrUrl);
    if (fb.isNotEmpty) urls.add(fb);

    final custom = SheikhStreamChannel.resolveUrl('custom', customRtmpUrl, '');
    if (custom.isNotEmpty) urls.add(custom);

    return urls;
  }
}

/// إدارة قنوات البث المتزامن للشيخ (محفوظة على السيرفر لكل الأجهزة + توافق مع التخزين المحلي)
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

  /// Fetch server channels together with Multi-Stream plan entitlement (Admin / VIP / $10/mo Store Sub)
  static Future<Map<String, dynamic>> fetchChannelsWithEntitlement() async {
    try {
      final res = await ApiClient().getSheikhStreamChannels();
      if (res.statusCode == 200 && res.data is Map) {
        final rawList = res.data['data'] is List ? res.data['data'] as List : const [];
        final channels = rawList
            .whereType<Map>()
            .map((m) => SheikhStreamChannel.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        final ent = res.data['entitlement'] is Map
            ? Map<String, dynamic>.from(res.data['entitlement'] as Map)
            : <String, dynamic>{'has_access': false, 'max_channels': 5, 'price_usd': 10.0};
        return {'channels': channels, 'entitlement': ent};
      }
    } catch (_) {}
    return {
      'channels': const <SheikhStreamChannel>[],
      'entitlement': <String, dynamic>{'has_access': false, 'max_channels': 5, 'price_usd': 10.0},
    };
  }

  /// Fetch all server-saved Sheikh channels (multi-platform, synced across devices)
  static Future<List<SheikhStreamChannel>> fetchServerChannels() async {
    final res = await fetchChannelsWithEntitlement();
    return (res['channels'] as List<SheikhStreamChannel>);
  }

  /// Load ALL enabled target RTMP URLs ONLY if the Sheikh has Multi-Stream access (Admin / VIP / Subscribed)
  static Future<List<String>> loadAllEnabledUrls() async {
    final res = await fetchChannelsWithEntitlement();
    final ent = res['entitlement'] as Map<String, dynamic>;
    if (ent['has_access'] != true) {
      return const [];
    }
    final maxCh = int.tryParse('${ent['max_channels'] ?? 5}') ?? 5;
    final channels = res['channels'] as List<SheikhStreamChannel>;
    final urls = <String>[];
    for (final ch in channels) {
      if (ch.isEnabled && ch.resolvedRtmpUrl.isNotEmpty && !urls.contains(ch.resolvedRtmpUrl)) {
        urls.add(ch.resolvedRtmpUrl);
        if (urls.length >= maxCh) break;
      }
    }
    return urls;
  }
}
