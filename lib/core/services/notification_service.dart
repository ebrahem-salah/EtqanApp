import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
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

        const AndroidNotificationChannel adhanChannel = AndroidNotificationChannel(
          'etqan_adhan_sound_v1',
          'صوت الأذان ومواقيت الصلاة',
          description: 'تنبيهات مواقيت الصلاة الخمسة بصوت الأذان الكامل',
          importance: Importance.max,
          playSound: true,
          sound: RawResourceAndroidNotificationSound('adhan_sound'),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          enableVibration: true,
        );

        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(channel);
        await androidPlugin?.createNotificationChannel(adhanChannel);

        try {
          tz_data.initializeTimeZones();
        } catch (_) {}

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

  /// التحقق وطلب أذونات الإشعارات والمنبه الدقيق لتشغيل صوت الأذان في وقته
  Future<({bool notificationsGranted, bool exactAlarmGranted})> requestAdhanPermissions() async {
    if (kIsWeb) {
      final ok = await requestPermissions();
      return (notificationsGranted: ok, exactAlarmGranted: ok);
    }
    bool notifOk = true;
    bool exactOk = true;
    try {
      final androidImpl = _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final enabled = await androidImpl.areNotificationsEnabled();
        notifOk = enabled ?? false;
        if (!notifOk) {
          notifOk = (await androidImpl.requestNotificationsPermission()) ?? false;
        }
        final canExact = await androidImpl.canScheduleExactNotifications();
        exactOk = canExact ?? true;
        if (!exactOk) {
          exactOk = (await androidImpl.requestExactAlarmsPermission()) ?? false;
        }
      }
      final iosImpl = _localNotifications
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (iosImpl != null) {
        final granted = await iosImpl.requestPermissions(alert: true, badge: true, sound: true);
        notifOk = granted ?? true;
      }
    } catch (_) {}
    return (notificationsGranted: notifOk, exactAlarmGranted: exactOk);
  }

  /// جدولة مواقيت الصلاة الخمسة يومياً بصوت الأذان الحقيقي حتى لو التطبيق مغلق
  Future<int> scheduleDailyAdhanNotifications(
    List<Map<String, dynamic>> prayers, {
    required String cityLabel,
    required bool enabled,
  }) async {
    if (kIsWeb || !_isLocalInitialized) return 0;

    // إلغاء أي جدول سابق للأذان (IDs: 7101..7106)
    for (int id = 7101; id <= 7106; id++) {
      try {
        await _localNotifications.cancel(id);
      } catch (_) {}
    }
    if (!enabled) return 0;

    try {
      tz_data.initializeTimeZones();
    } catch (_) {}

    bool canExact = false;
    try {
      final androidImpl = _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      canExact = (await androidImpl?.canScheduleExactNotifications()) ?? false;
    } catch (_) {}

    const adhanDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        'etqan_adhan_sound_v1',
        'صوت الأذان ومواقيت الصلاة',
        channelDescription: 'تنبيهات مواقيت الصلاة الخمسة بصوت الأذان الكامل',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('adhan_sound'),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        category: AndroidNotificationCategory.alarm,
        color: Color(0xFF00875A),
        enableVibration: true,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    const prayerIds = <String, int>{
      'الفجر': 7101,
      'الظهر': 7102,
      'العصر': 7103,
      'المغرب': 7104,
      'العشاء': 7105,
    };

    int scheduledCount = 0;
    final nowLocal = DateTime.now();

    for (final p in prayers) {
      final name = (p['name'] ?? '').toString();
      final id = prayerIds[name];
      if (id == null) continue; // تخطي الشروق

      final int? totalMin = p['minutes'] is int
          ? p['minutes'] as int
          : _parse12HourToMinutes((p['time'] ?? '').toString());
      if (totalMin == null) continue;

      final normMin = ((totalMin % 1440) + 1440) % 1440;
      final hour = normMin ~/ 60;
      final minute = normMin % 60;

      var targetLocal = DateTime(nowLocal.year, nowLocal.month, nowLocal.day, hour, minute);
      if (!targetLocal.isAfter(nowLocal)) {
        targetLocal = targetLocal.add(const Duration(days: 1));
      }
      final tzTarget = tz.TZDateTime.from(targetLocal.toUtc(), tz.UTC);

      try {
        await _localNotifications.zonedSchedule(
          id,
          'حان الآن موعد أذان $name 🕌',
          'حي على الصلاة • حي على الفلاح ($cityLabel)',
          tzTarget,
          adhanDetails,
          androidScheduleMode: canExact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: 'adhan_$name',
        );
        scheduledCount++;
      } catch (e) {
        debugPrint('scheduleDailyAdhanNotifications error ($name): $e');
      }
    }
    return scheduledCount;
  }

  int? _parse12HourToMinutes(String formatted) {
    final parts = formatted.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return null;
    final hm = parts.first.split(':');
    if (hm.length < 2) return null;
    int h = int.tryParse(hm[0]) ?? 0;
    final int m = int.tryParse(hm[1]) ?? 0;
    final suffix = parts.length > 1 ? parts[1].toUpperCase() : '';
    if (suffix == 'PM' && h < 12) h += 12;
    if (suffix == 'AM' && h == 12) h = 0;
    return h * 60 + m;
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
