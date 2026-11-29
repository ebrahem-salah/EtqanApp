import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../network/api_client.dart';

/// نموذج بيانات الإشعار
class EtqanNotification {
  final String id;
  final String title;
  final String body;
  final String type; // circle_live, direct_chat, certificate, wallet, study_plan
  final bool isRead;
  final DateTime createdAt;

  EtqanNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.isRead = false,
    required this.createdAt,
  });

  factory EtqanNotification.fromMap(Map<String, dynamic> map) {
    return EtqanNotification(
      id: map['id']?.toString() ?? '',
      title: (map['title'] ?? '').toString(),
      body: (map['body'] ?? map['message'] ?? '').toString(),
      type: (map['type'] ?? map['notification_type'] ?? 'general').toString(),
      isRead: map['is_read'] == true,
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ?? DateTime.now(),
    );
  }
}

/// خدمة إدارة الإشعارات السحابية ومزامنة السيرفر والتنبيهات المحلية
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const String _devicePushKey = 'etqan_device_push_id_v1';
  static const String _seenIdsKey = 'etqan_seen_push_ids_v1';

  final ApiClient _apiClient = ApiClient();
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  final StreamController<List<EtqanNotification>> _notificationsController =
      StreamController<List<EtqanNotification>>.broadcast();

  Stream<List<EtqanNotification>> get notificationsStream =>
      _notificationsController.stream;

  String? _fcmToken;
  String? get fcmToken => _fcmToken;
  bool _isLocalInitialized = false;
  Timer? _pollTimer;

  /// تهيئة خدمة الإشعارات ومزامنتها مع سيرفر إتقان
  Future<void> initialize({void Function(String?)? onSelectNotification}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String? savedToken = prefs.getString(_devicePushKey);
      if (savedToken == null || savedToken.isEmpty) {
        final rand = Random.secure();
        final suffix = List.generate(16, (_) => rand.nextInt(16).toRadixString(16)).join();
        savedToken = 'etqan_dev_$suffix';
        await prefs.setString(_devicePushKey, savedToken);
      }
      _fcmToken = savedToken;
    } catch (_) {}

    try {
      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          if (onSelectNotification != null) {
            onSelectNotification(response.payload);
          }
        },
      );

      const AndroidNotificationChannel channel = AndroidNotificationChannel(
        'etqan_high_importance_channel',
        'حلقات وتنبيهات إتقان',
        description: 'قناة إشعارات الحلقات القرآنية المباشرة والتنبيهات الهامة',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

      await _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);

      _isLocalInitialized = true;
      await requestPermissions();
    } catch (e) {
      debugPrint('Local notifications init error: $e');
    }

    await syncDeviceTokenWithServer();
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      pollServerNotifications();
    });
  }

  /// ربط رمز إشعارات الجهاز بالسيرفر بعد تسجيل الدخول
  Future<void> syncDeviceTokenWithServer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final authToken = prefs.getString('auth_token');
      if (authToken == null || authToken.isEmpty || _fcmToken == null) return;
      await _apiClient.registerFcmToken(_fcmToken!);
      await pollServerNotifications();
    } catch (_) {}
  }

  /// سحب الإشعارات الجديدة غير المقروءة من السيرفر وإطلاق تنبيه محلي لها
  Future<void> pollServerNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final authToken = prefs.getString('auth_token');
      if (authToken == null || authToken.isEmpty) return;

      final res = await _apiClient.getAppNotifications();
      if (res.statusCode == 200 && res.data != null && res.data['data'] is List) {
        final List raw = res.data['data'];
        final notifications = raw
            .map((m) => EtqanNotification.fromMap(Map<String, dynamic>.from(m as Map)))
            .toList();
        _notificationsController.add(notifications);

        final seen = (prefs.getStringList(_seenIdsKey) ?? []).toSet();
        bool changed = false;
        for (final n in notifications) {
          if (!n.isRead && n.id.isNotEmpty && seen.add(n.id)) {
            changed = true;
            await showInstantNotification(
              id: n.id.hashCode,
              title: n.title,
              body: n.body,
              payload: n.type,
            );
          }
        }
        if (changed) {
          final list = seen.toList();
          await prefs.setStringList(
            _seenIdsKey,
            list.length > 120 ? list.sublist(list.length - 120) : list,
          );
        }
      }
    } catch (_) {}
  }

  Future<bool> requestPermissions() async {
    try {
      final androidImpl = _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final granted = await androidImpl.requestNotificationsPermission();
        return granted ?? false;
      }
    } catch (_) {}
    return true;
  }

  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_isLocalInitialized) return;
    try {
      const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        'etqan_high_importance_channel',
        'حلقات وتنبيهات إتقان',
        channelDescription: 'إشعارات الحلقات القرآنية والتسميع المباشر',
        importance: Importance.max,
        priority: Priority.high,
        color: Color(0xFF0F5B46),
        enableLights: true,
        playSound: true,
      );

      const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _localNotifications.show(
        id,
        title,
        body,
        platformDetails,
        payload: payload,
      );
    } catch (e) {
      debugPrint('showInstantNotification error: $e');
    }
  }

  Future<void> subscribeToSheikhAlerts(String sheikhName) async {
    await showInstantNotification(
      id: sheikhName.hashCode,
      title: 'متابعة المقرئ ✨',
      body: 'تم اشتراكك في تنبيهات $sheikhName وسيصلك إشعار فور بدء حلقته.',
    );
  }

  Future<void> scheduleSessionReminder({
    required String circleTitle,
    required String timeSlot,
    int? circleId,
  }) async {
    final id = circleId ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await showInstantNotification(
      id: id,
      title: 'تأكيد حجز الحلقة القرآنية 📖',
      body: 'تم تأكيد حجزك في ($circleTitle) في الموعد ($timeSlot).',
      payload: 'circle_$circleId',
    );
  }

  Future<void> scheduleDailyQuranWird() async {
    await showInstantNotification(
      id: 9999,
      title: 'وردك اليومي من القرآن الكريم ✨',
      body: 'قال ﷺ: "خيركم من تعلم القرآن وعلمه". حان وقت قراءة وتلاوة آيات الذكر الحكيم.',
      payload: 'quran_wird',
    );
  }

  void showLocalBanner(BuildContext context, {required String title, required String body}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF00875A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            const Icon(Icons.notifications_active, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'Dubai')),
                  Text(body, style: const TextStyle(fontSize: 12, color: Colors.white70, fontFamily: 'Dubai')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
