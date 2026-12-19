import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/parent_children_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import 'chat_conversation_screen.dart';

class DirectChatsListScreen extends StatefulWidget {
  const DirectChatsListScreen({super.key});

  @override
  State<DirectChatsListScreen> createState() => _DirectChatsListScreenState();
}

class _DirectChatsListScreenState extends State<DirectChatsListScreen> {
  final ApiClient _apiClient = ApiClient();
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isLoading = true;
  bool _isSearchingPeers = false;
  List<Map<String, dynamic>> _threads = [];
  List<Map<String, dynamic>> _suggestedPeers = [];
  int _searchReqId = 0;

  @override
  void initState() {
    super.initState();
    _loadThreads();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadThreads() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isAuthenticated) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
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

  Future<void> _searchFriendsOrSheikhs(String query, {StateSetter? setSheet}) async {
    final q = query.trim();
    final int reqId = ++_searchReqId;
    if (mounted) {
      setState(() => _isSearchingPeers = true);
      setSheet?.call(() {});
    }
    final List<Map<String, dynamic>> results = [];
    final Set<int> seenIds = {};

    // 1. Check if user entered a direct ID or ETQ-xxx code
    final parsedId = ParentChildrenService.parseStudentId(q);
    if (parsedId != null) {
      seenIds.add(parsedId);
      results.add({
        'id': parsedId,
        'name': 'مستخدم #$parsedId (ETQ-$parsedId)',
        'role_label': 'بدء محادثة مباشرة بالكود',
      });
    }

    // 2 & 3. Search certified Sheikhs & eligible students in parallel
    final responses = await Future.wait<dynamic>([
      (() async {
        try {
          return await _apiClient.getSheikhs();
        } catch (_) {
          return null;
        }
      })(),
      (() async {
        try {
          return await _apiClient.getEligibleCertificateStudents(query: q);
        } catch (_) {
          return null;
        }
      })(),
    ]);

    final shRes = responses[0];
    if (shRes != null && shRes.statusCode == 200 && shRes.data?['data'] is List) {
      for (final item in (shRes.data['data'] as List)) {
        if (item is! Map) continue;
        final u = item['user'] is Map ? item['user'] as Map : item;
        final int? uid = int.tryParse('${u['id'] ?? item['user_id'] ?? ''}');
        final String name = (u['name'] ?? item['name'] ?? '').toString().trim();
        if (uid == null || uid <= 0 || name.isEmpty) continue;
        if (q.isNotEmpty && !name.toLowerCase().contains(q.toLowerCase())) continue;
        if (seenIds.add(uid)) {
          results.add({
            'id': uid,
            'name': name,
            'role_label': 'شيخ / محفّظ',
          });
        }
      }
    }

    final stRes = responses[1];
    if (stRes != null && stRes.statusCode == 200 && stRes.data?['data'] is List) {
      for (final item in (stRes.data['data'] as List)) {
        if (item is! Map) continue;
        final int? uid = int.tryParse('${item['id'] ?? item['user_id'] ?? ''}');
        final String name = (item['name'] ?? '').toString().trim();
        if (uid == null || uid <= 0 || name.isEmpty) continue;
        if (seenIds.add(uid)) {
          results.add({
            'id': uid,
            'name': name,
            'role_label': 'طالب / صديق',
          });
        }
      }
    }

    if (mounted && reqId == _searchReqId) {
      setState(() {
        _suggestedPeers = results;
        _isSearchingPeers = false;
      });
      setSheet?.call(() {});
    }
  }

  void _openAddFriendSheet() {
    _searchCtrl.clear();
    StateSetter? sheetSetter;
    _searchFriendsOrSheikhs('', setSheet: (fn) => sheetSetter?.call(fn));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          sheetSetter = setSheet;
          return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'إضافة صديق / بدء محادثة جديدة',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'ابحث بالاسم أو أدخل كود الصديق (مثل ETQ-138)...',
                      hintStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.send_rounded, color: AppColors.primary),
                        onPressed: () => _searchFriendsOrSheikhs(_searchCtrl.text, setSheet: setSheet),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onChanged: (v) => _searchFriendsOrSheikhs(v, setSheet: setSheet),
                  ),
                  const SizedBox(height: 12),
                  if (_isSearchingPeers)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                    )
                  else if (_suggestedPeers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'لا توجد نتائج مطابقة — يمكنك كتابة كود الصديق (مثل ETQ-12) لبدء المحادثة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'Dubai', color: Colors.grey, fontSize: 12.5),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _suggestedPeers.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final p = _suggestedPeers[idx];
                          final int pid = p['id'] as int;
                          final String pname = p['name'].toString();
                          final String roleLabel = p['role_label'].toString();
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFE9F4ED),
                              child: Text(
                                pname.isNotEmpty ? pname[0] : 'م',
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: AppColors.primary),
                              ),
                            ),
                            title: Text(pname, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14)),
                            subtitle: Text(roleLabel, style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.grey)),
                            trailing: const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primary),
                            onTap: () {
                              Navigator.pop(ctx);
                              Navigator.of(context)
                                  .push(
                                    MaterialPageRoute(
                                      builder: (_) => ChatConversationScreen(
                                        peerUserId: pid,
                                        userName: pname,
                                      ),
                                    ),
                                  )
                                  .then((_) => _loadThreads());
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context);
    return Directionality(
      textDirection: lang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          elevation: 0,
          centerTitle: true,
          title: Text(
            lang.tr('محادثاتي 💬', 'My Chats 💬'),
            style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
          ),
          actions: [
            IconButton(
              tooltip: lang.tr('إضافة صديق / محادثة', 'Add friend / chat'),
              icon: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white),
              onPressed: _openAddFriendSheet,
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _loadThreads,
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: true,
          child: RefreshIndicator(
            onRefresh: _loadThreads,
            color: AppColors.primary,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _openAddFriendSheet,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                  label: Text(
                    lang.tr('إضافة صديق أو بدء محادثة جديدة', 'Add Friend or Start New Chat'),
                    style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  lang.tr('المحادثات المباشرة:', 'Direct Chats:'),
                  style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF191919)),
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
                      lang.tr(
                        'لا توجد محادثات بعد. اضغط على "إضافة صديق أو بدء محادثة جديدة" بالأعلى للتواصل مع أي شيخ أو صديق.',
                        'No chats yet. Tap "Add Friend or Start New Chat" above to message a sheikh or friend.',
                      ),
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
                        leading: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: const Color(0xFFE8F5E9),
                              backgroundImage: avatar.startsWith('http') ? NetworkImage(avatar) : null,
                              child: avatar.startsWith('http')
                                  ? null
                                  : Text(
                                      name.isNotEmpty ? name[0] : 'م',
                                      style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: AppColors.primary),
                                    ),
                            ),
                            if (unread > 0)
                              Positioned(
                                top: -2,
                                right: -2,
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 1.5),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: TextStyle(
                                  fontFamily: 'Dubai',
                                  fontWeight: unread > 0 ? FontWeight.w900 : FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (unread > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '$unread',
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          lastMsg.isNotEmpty ? lastMsg : lastAt,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 12,
                            fontWeight: unread > 0 ? FontWeight.bold : FontWeight.normal,
                            color: unread > 0 ? Colors.black87 : Colors.grey.shade600,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
                        onTap: () {
                          if (peerId <= 0) return;
                          Navigator.of(context)
                              .push(
                                MaterialPageRoute(
                                  builder: (_) => ChatConversationScreen(
                                    peerUserId: peerId,
                                    userName: name,
                                  ),
                                ),
                              )
                              .then((_) => _loadThreads());
                        },
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
