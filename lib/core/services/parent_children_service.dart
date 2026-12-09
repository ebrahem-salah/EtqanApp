import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../network/api_client.dart';
import 'notification_service.dart';
import 'student_rating_service.dart';

class LinkedChildItem {
  final int studentId;
  final String name;
  final String code;

  String get followCode => code;

  const LinkedChildItem({
    required this.studentId,
    required this.name,
    required this.code,
  });

  factory LinkedChildItem.fromJson(Map<String, dynamic> json) {
    final sid = int.tryParse('${json['student_id'] ?? json['user_id'] ?? 0}') ?? 0;
    return LinkedChildItem(
      studentId: sid,
      name: (json['name'] ?? 'طالب #$sid').toString(),
      code: (json['code'] ?? 'ETQ-$sid').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'student_id': studentId,
        'name': name,
        'code': code,
      };
}

/// خدمة ربط حساب الوالد بأطفاله ومتابعة تقييمهم وتقريرهم الأسبوعي عبر السيرفر
class ParentChildrenService {
  ParentChildrenService._();
  static final ParentChildrenService instance = ParentChildrenService._();

  static const String _storagePrefix = 'etqan_parent_children_v1_';
  static const String _alertSeenPrefix = 'etqan_parent_seen_alert_v1_';
  final ApiClient _apiClient = ApiClient();

  static String buildFollowCode(int studentId) => 'ETQ-$studentId';

  static int? parseStudentId(String input) {
    final cleaned = input.trim().toUpperCase().replaceAll('ETQ-', '').replaceAll('#', '');
    final id = int.tryParse(cleaned);
    if (id != null && id > 0) return id;
    final digits = RegExp(r'\d+').firstMatch(cleaned)?.group(0);
    if (digits != null) {
      final parsed = int.tryParse(digits);
      if (parsed != null && parsed > 0) return parsed;
    }
    return null;
  }

  Future<List<LinkedChildItem>> getChildren(int parentUserId) async {
    try {
      final res = await _apiClient.getParentChildren();
      if (res.statusCode == 200 && res.data != null) {
        final List raw = res.data['data'] is List ? res.data['data'] : [];
        final list = raw
            .map((e) => LinkedChildItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .where((c) => c.studentId > 0)
            .toList();
        await _saveCache(parentUserId, list);
        return list;
      }
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_storagePrefix$parentUserId');
    if (raw == null || raw.isEmpty) return [];
    try {
      final List list = jsonDecode(raw);
      return list
          .map((e) => LinkedChildItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((c) => c.studentId > 0)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveCache(int parentUserId, List<LinkedChildItem> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_storagePrefix$parentUserId',
        jsonEncode(list.map((c) => c.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> addChild(
    int parentUserId, {
    required int studentId,
    String? name,
  }) async {
    final code = buildFollowCode(studentId);
    final res = await _apiClient.addParentChild(code: code, name: name);
    if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
      await getChildren(parentUserId);
      return;
    }
    throw Exception('تعذر ربط الطالب على السيرفر');
  }

  Future<void> removeChild(int parentUserId, int studentId) async {
    await _apiClient.removeParentChild(studentId);
    final list = await getChildren(parentUserId);
    await _saveCache(parentUserId, list);
  }

  Future<Map<String, dynamic>?> fetchWeeklyReport(int studentUserId) async {
    try {
      final res = await _apiClient.getChildWeeklyReport(studentUserId);
      if (res.statusCode == 200 && res.data != null && res.data['data'] is Map) {
        return Map<String, dynamic>.from(res.data['data'] as Map);
      }
    } catch (_) {}
    return null;
  }

  /// حساب عدد حالات الغياب المتتالية الأحدث للطالب
  int countConsecutiveAbsences(StudentRatingSummary summary) {
    int count = 0;
    for (final rec in summary.records) {
      final status = (rec['attendance_status'] ?? '').toString().toLowerCase();
      if (status == 'absent') {
        count++;
      } else if (status == 'present') {
        break;
      }
    }
    return count;
  }

  /// إطلاق إشعار محلي لولي الأمر عند رصد غياب جديد أو غياب متكرر أو عدم تسميع للطفل
  Future<bool> checkAndNotifyNewAlert({
    required int parentUserId,
    required LinkedChildItem child,
    required StudentRatingSummary summary,
  }) async {
    final alert = summary.latestAlert;
    if (alert == null) return false;

    final String alertKey = '${alert['id'] ?? ''}_${alert['created_at'] ?? ''}';
    if (alertKey.isEmpty) return false;

    final prefs = await SharedPreferences.getInstance();
    final seenKey = '$_alertSeenPrefix${parentUserId}_${child.studentId}';
    final lastSeen = prefs.getString(seenKey);
    if (lastSeen == alertKey) return false;

    await prefs.setString(seenKey, alertKey);
    final status = alert['attendance_status']?.toString() ?? '';
    final consecutiveAbsences = countConsecutiveAbsences(summary);
    final String title = status == 'absent'
        ? (consecutiveAbsences >= 2
            ? '🚨 تنبيه غياب متكرر ($consecutiveAbsences حصص): ${child.name}'
            : '🚨 تنبيه غياب: ${child.name}')
        : '⚠️ تنبيه عدم تسميع: ${child.name}';
    final String body = consecutiveAbsences >= 2
        ? 'تغيّب ${child.name} عن $consecutiveAbsences حصص متتالية — يرجى المتابعة مع الشيخ.'
        : (alert['message'] ?? 'يرجى متابعة حضور الابن في الحلقة').toString();

    await NotificationService().showInstantNotification(
      id: 7000 + child.studentId,
      title: title,
      body: body,
    );
    return true;
  }
}
