import 'package:flutter/services.dart';

class ShareService {
  static const MethodChannel _channel = MethodChannel('com.etqan.app/share');

  static Future<void> shareText({required String text, String title = 'مشاركة'}) async {
    try {
      await _channel.invokeMethod('shareText', {
        'text': text,
        'title': title,
      });
    } catch (_) {}
  }

  static Future<bool> shareFile({
    required String filePath,
    required String mimeType,
    String title = 'مشاركة الوثيقة',
    String? text,
  }) async {
    try {
      final res = await _channel.invokeMethod('shareFile', {
        'filePath': filePath,
        'mimeType': mimeType,
        'title': title,
        if (text != null) 'text': text,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openUrl(String url) async {
    try {
      final res = await _channel.invokeMethod('openUrl', {'url': url});
      return res == true;
    } catch (_) {
      return false;
    }
  }
}
