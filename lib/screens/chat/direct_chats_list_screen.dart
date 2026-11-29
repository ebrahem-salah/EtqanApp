import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/app_feedback.dart';
import 'chat_conversation_screen.dart';

class DirectChatsListScreen extends StatefulWidget {
  const DirectChatsListScreen({super.key});

  @override
  State<DirectChatsListScreen> createState() => _DirectChatsListScreenState();
}

class _DirectChatsListScreenState extends State<DirectChatsListScreen> {
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = true;
  List<Map<String, dynamic>> _threads = [];

  @override
  void initState() {
    super.initState();
    _loadThreads();
  }

  Future<void> _loadThreads() async {
    setState(() => _isLoading = true);
    try {
      final res = await _apiClient.getDirectChatThreads();
      if (res.statusCode == 200 && res.data != null) {
        final List raw = res.data['data'] is List ? res.data['data'] : [];
        if (mounted) {
          setState(() {
            _threads = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل المحادثات', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'محادثاتي 💬',
            style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _loadThreads,
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadThreads,
          color: AppColors.primary,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Fixed Technical Support Conversation Entry (server-backed)
              Card(
                color: const Color(0xFFEEF7F1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: AppColors.primary.withOpacity(0.3)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  leading: CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.primary,
                    child: const Icon(Icons.headset_mic_rounded, color: Colors.white),
                  ),
                  title: const Text(
                    'مشرف الدعم الفني — منصة إتقان',
                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                  subtitle: const Text(
                    'تواصل مباشر مع فريق الدعم والإدارة على السيرفر',
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 12),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: AppColors.primary),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ChatConversationScreen(
                          userName: 'الدعم الفني - منصة إتقان',
                          isSupportChat: true,
                        ),
                      ),
                    ).then((_) => _loadThreads());
                  },
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'المحادثات المباشرة:',
                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF191919)),
              ),
              const SizedBox(height: 8),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                )
              else if (_threads.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Text(
                    'لا توجد محادثات خاصة بعد. يمكنك بدء محادثة من ملف أي شيخ أو طالب.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 13, color: Colors.grey.shade600),
                  ),
                )
              else
                ..._threads.map((t) {
                  final int peerId = int.tryParse('${t['peer_id'] ?? 0}') ?? 0;
                  final int unread = int.tryParse('${t['unread_count'] ?? 0}') ?? 0;
                  final String name = (t['peer_name'] ?? 'مستخدم').toString();
                  final String avatar = (t['peer_avatar'] ?? 'assets/images/profile.png').toString();
                  final String lastMsg = (t['last_message'] ?? '').toString();
                  final String lastAt = (t['last_at'] ?? '').toString();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      leading: CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.primary.withOpacity(0.12),
                        backgroundImage: avatar.startsWith('http') ? NetworkImage(avatar) as ImageProvider : null,
                        child: avatar.startsWith('http') ? null : const Icon(Icons.person, color: AppColors.primary),
                      ),
                      title: Text(name, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14)),
                      subtitle: Text(
                        lastMsg,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey.shade700),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            lastAt.length >= 16 ? lastAt.substring(11, 16) : lastAt,
                            style: const TextStyle(fontFamily: 'Dubai', fontSize: 10.5, color: Colors.grey),
                          ),
                          if (unread > 0) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$unread',
                                style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                      onTap: peerId <= 0
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ChatConversationScreen(
                                    peerUserId: peerId,
                                    userName: name,
                                    userAvatar: avatar,
                                  ),
                                ),
                              ).then((_) => _loadThreads());
                            },
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
