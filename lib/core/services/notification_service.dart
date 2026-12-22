import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../firebase_options.dart';
import '../network/api_client.dart';
import 'secure_token_storage.dart';

/// معالج إشعارات Firebase بالخلفية (عند إغلاق التطبيق أو قفل الموبايل)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
}

/// نموذج بيانات الإشعار
class EtqanNotification {
  final String id;
  final String title;
  final String body;
  final String type; // circle_live, direct_chat, certificate, wallet, study_plan, admin_broadcast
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

/// خدمة إدارة الإشعارات السحابية الحقيقية (Firebase Cloud Messaging: Android / iOS / Web)
/// ومزامنة السيرفر والتنبيهات المحلية
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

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
  bool _firebaseReady = false;
  Timer? _pollTimer;
  StreamSubscription<String>? _tokenRefreshSub;

  /// تهيئة Firebase Messaging والإشعارات المحلية ومزامنة الرمز مع السيرفر
  Future<void> initialize({void Function(String?)? onSelectNotification}) async {
    // 1. تهيئة Firebase Cloud Messaging الحقيقية (تعمل حتى لو الموبايل مغلق أو المتصفح بالخلفية)
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      _firebaseReady = true;
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      }

      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (!kIsWeb) {
        await messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        _fcmToken = await messaging.getToken(
          vapidKey: kIsWeb ? DefaultFirebaseOptions.webVapidKey : null,
        );
        if (!kIsWeb) {
          await messaging.subscribeToTopic('etqan_all').catchError((_) {});
        }
      }

      _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) async {
        _fcmToken = newToken;
        await syncDeviceTokenWithServer();
      });

      // استقبال الإشعارات أثناء فتح التطبيق
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final notif = message.notification;
        final title = notif?.title ?? message.data['title']?.toString() ?? 'منصة إتقان';
        final body = notif?.body ?? message.data['body']?.toString() ?? '';
        if (body.isNotEmpty) {
          showInstantNotification(
            id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
            title: title,
            body: body,
            payload: message.data['type']?.toString(),
          );
        }
        pollServerNotifications();
      });

      // عند الضغط على الإشعار لفتح التطبيق من الخلفية
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        if (onSelectNotification != null) {
          onSelectNotification(message.data['type']?.toString());
        }
      });
    } catch (e) {
      debugPrint('Firebase Messaging init warning: $e');
    }

    // 2. تهيئة قنوات الإشعارات المحلية على Android / iOS
    if (!kIsWeb) {
      try {
        const AndroidInitializationSettings androidSettings =
            AndroidInitializationSettings('@mipmap/ic_launcher');

        const DarwinInitializationSettings iosSettings = DarwinNotificationDetailsInitStub.settings;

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
          description: 'قناة إشعارات الحلقات القرآنية المباشرة والرسائل والتنبيهات الهامة',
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
    }

    await syncDeviceTokenWithServer();
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      pollServerNotifications();
    });
  }

  /// ربط رمز إشعارات FCM الحقيقي بالسيرفر بعد تسجيل الدخول
  Future<void> syncDeviceTokenWithServer() async {
    try {
      final authToken = await SecureTokenStorage.getToken();
      if (authToken == null || authToken.isEmpty) return;

      if (_firebaseReady && (_fcmToken == null || _fcmToken!.isEmpty)) {
        try {
          _fcmToken = await FirebaseMessaging.instance.getToken(
            vapidKey: kIsWeb ? DefaultFirebaseOptions.webVapidKey : null,
          );
        } catch (_) {}
      }

      if (_fcmToken != null && _fcmToken!.isNotEmpty) {
        await _apiClient.registerFcmToken(_fcmToken!);
      }
      await pollServerNotifications();
    } catch (_) {}
  }

  /// سحب الإشعارات الجديدة من السيرفر لتحديث الجرس داخل التطبيق (وإطلاق تنبيه محلي عند غياب FCM)
  Future<void> pollServerNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final authToken = await SecureTokenStorage.getToken();
      if (authToken == null || authToken.isEmpty) return;

      final res = await _apiClient.getAppNotifications();
      if (res.statusCode == 200 && res.data != null && res.data['data'] is List) {
        final List raw = res.data['data'];
        final notifications = raw
            .map((m) => EtqanNotification.fromMap(Map<String, dynamic>.from(m as Map)))
            .toList();
        _notificationsController.add(notifications);

        // عند توفر FCM الحقيقي لا نكرر الإشعار المحلي لنفس الرسالة إلا في حال عدم وجود رمز مسجّل
        if (!_firebaseReady || _fcmToken == null || _fcmToken!.isEmpty) {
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
      }
    } catch (_) {}
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb) {
      if (!_firebaseReady) return false;
      try {
        final s = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        return s.authorizationStatus == AuthorizationStatus.authorized;
      } catch (_) {
        return false;
      }
    }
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
    if (kIsWeb || !_isLocalInitialized) return;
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

class DarwinNotificationDetailsInitStub {
  static const DarwinInitializationSettings settings = DarwinInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );
}
