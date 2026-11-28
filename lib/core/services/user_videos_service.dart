import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared helper for YouTube ID extraction and notifying UI screens after server video upload/delete.
class UserVideosService {
  UserVideosService._();
  static final UserVideosService instance = UserVideosService._();

  static const String _legacyVideosKey = 'user_uploaded_videos_v1';

  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);

  /// Clears any legacy locally-cached videos so videos come strictly from the server.
  Future<void> init() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.containsKey(_legacyVideosKey)) {
        await sp.remove(_legacyVideosKey);
      }
    } catch (_) {}
  }

  void notifyChanged() {
    changeNotifier.value++;
  }

  String? extractYouTubeId(String url) {
    if (!url.contains('youtu')) return null;
    try {
      final uri = Uri.parse(url);
      if (uri.host.contains('youtu.be')) {
        return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
      } else if (uri.host.contains('youtube.com')) {
        if (uri.pathSegments.contains('shorts')) {
          final idx = uri.pathSegments.indexOf('shorts');
          if (idx + 1 < uri.pathSegments.length) {
            return uri.pathSegments[idx + 1];
          }
        }
        return uri.queryParameters['v'];
      }
    } catch (_) {}
    return null;
  }
}
