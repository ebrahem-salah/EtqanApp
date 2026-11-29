import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/notification_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = true;
  final List<Map<String, dynamic>> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadLiveNotifications();
  }

  Future<void> _loadLiveNotifications() async {
    setState(() => _isLoading = true);
    final List<Map<String, dynamic>> loaded = [];
    final Set<String> seenKeys = {};

    Future<void> fetchEndpoint(Future<dynamic> call, {required bool isAppEndpoint}) async {
      try {
        final res = await call;
        if (res.statusCode == 200 && res.data != null) {
          final List apiNotifs = res.data['data'] is List ? res.data['data'] : [];
          for (final n in apiNotifs) {
            final title = (n['title'] ?? 'إشعار جديد').toString();
            final body = (n['message'] ?? n['body'] ?? '').toString();
            final key = '${n['id']}_$title';
            if (!seenKeys.add(key)) continue;
            final rawTime = (n['created_at'] ?? '').toString();
            loaded.add({
              'id': int.tryParse('${n['id'] ?? 0}') ?? 0,
              'isApp': isAppEndpoint,
              'title': title,
              'body': body,
              'time': rawTime.length >= 16 ? rawTime.substring(0, 16) : (rawTime.isNotEmpty ? rawTime : 'مؤخراً'),
            });
          }
        }
      } catch (_) {}
    }

    await fetchEndpoint(_apiClient.getAppNotifications(), isAppEndpoint: true);
    await fetchEndpoint(_apiClient.getNotifications(), isAppEndpoint: false);

    if (mounted) {
      setState(() {
        _notifications
          ..clear()
          ..addAll(loaded);
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteNotification(Map<String, dynamic> notif) async {
    final int id = int.tryParse('${notif['id'] ?? 0}') ?? 0;
    final bool isApp = notif['isApp'] == true;
    setState(() {
      _notifications.removeWhere((n) => n['id'] == notif['id'] && n['title'] == notif['title']);
    });
    if (isApp && id > 0) {
      try {
        await _apiClient.deleteAppNotification(id);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8), // الخلفية الكريمية الرسمية من الصورة 19
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF191919)),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: const Text(
          'الاشعارات',
          style: TextStyle(
            fontFamily: 'Dubai',
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: Color(0xFF191919),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
          : _notifications.isEmpty
              ? RefreshIndicator(
                  onRefresh: _loadLiveNotifications,
                  color: const Color(0xFF00875A),
                  child: ListView(
                    children: [
                      const SizedBox(height: 160),
                      Icon(Icons.notifications_off_outlined, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      Text(
                        'لا توجد إشعارات حالياً',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 16,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadLiveNotifications,
                  color: const Color(0xFF00875A),
                  child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              itemCount: _notifications.length,
              itemBuilder: (context, index) {
                final notif = _notifications[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.grey.shade200, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.02),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Bell icon outline on left
                      const Icon(Icons.notifications_none_rounded, color: Color(0xFF191919), size: 24),
                      const SizedBox(width: 10),

                      // Timestamp on left
                      Text(
                        notif['time'],
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 12,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      const Spacer(),

                      // Title & Subtitle on right
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            notif['title'],
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00875A), // أخضر مطابق للصورة 19
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            notif['body'],
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF191919),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),

                      // Close 'X' Button on right
                      GestureDetector(
                        onTap: () => _deleteNotification(notif),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Icon(Icons.close, size: 14, color: Colors.grey),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
    );
  }
}
