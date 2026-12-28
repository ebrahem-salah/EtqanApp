import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../providers/auth_provider.dart';
import '../notifications/notifications_screen.dart';
import '../profile/user_profile_screen.dart';

class SheikhsScreen extends StatefulWidget {
  const SheikhsScreen({super.key});

  @override
  State<SheikhsScreen> createState() => _SheikhsScreenState();
}

class _SheikhsScreenState extends State<SheikhsScreen> {
  final ApiClient _apiClient = ApiClient();
  String _searchQuery = '';
  bool _isSearchOpen = false;
  bool _isLoading = false;

  List<Map<String, dynamic>> _liveSheikhs = [];
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadLiveSheikhs();
  }

  Future<void> _loadLiveSheikhs() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final viewer = Provider.of<AuthProvider>(context, listen: false).currentUser;
      final res = await _apiClient.getSheikhs();
      if (res.statusCode == 200 && res.data != null) {
        final List items = res.data['data'] ?? [];
        _liveSheikhs = items.where((s) {
          final u = s['user'] ?? {};
          return AgeStageHelper.canUserViewSheikhOrVideo(s['gender'] ?? u['gender'], viewer);
        }).map<Map<String, dynamic>>((s) {
          final user = s['user'] ?? {};
          final inst = s['institution'] ?? {};
          return {
            'id': s['id'] ?? user['id'] ?? 1,
            'user_id': user['id'] ?? s['user_id'] ?? s['id'] ?? 1,
            'name': user['name'] ?? s['name'] ?? 'فضيلة الشيخ المقرئ',
            'gender': AgeStageHelper.normalizeUserGender(s['gender'] ?? user['gender']) ?? 'male',
            'institution': inst['name'] ?? 'مقرأة مستقلة',
            'institution_logo': inst['image_url'],
            'friends': s['friends_count'] ?? s['followers_count'] ?? 0,
            'videos': s['videos_count'] ?? 0,
            'episodes': s['classes_count'] ?? 0,
            'is_following': s['is_following'] ?? false,
            'avatar': user['avatar_url'],
          };
        }).toList();
      }
    } catch (_) {
      _loadError = 'تعذر الاتصال بالسيرفر لتحميل قائمة الشيوخ';
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleFriend(Map<String, dynamic> sheikh) async {
    final bool current = sheikh['is_following'] == true;
    setState(() {
      sheikh['is_following'] = !current;
      sheikh['friends'] = (sheikh['friends'] ?? 0) + (!current ? 1 : -1);
      if (sheikh['friends'] < 0) sheikh['friends'] = 0;
    });

    try {
      await _apiClient.toggleFriend(int.tryParse('${sheikh['user_id'] ?? sheikh['id']}') ?? sheikh['id']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !current
                  ? 'تمت إضافة الشيخ ${sheikh['name']} إلى الأصدقاء'
                  : 'تمت إزالة المتابعة للشيخ ${sheikh['name']}',
              style: const TextStyle(fontFamily: 'Dubai'),
            ),
            backgroundColor: AppColors.primary,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final list = _liveSheikhs.where((s) {
      final name = s['name'].toString().toLowerCase();
      final inst = s['institution'].toString().toLowerCase();
      final q = _searchQuery.toLowerCase();
      return name.contains(q) || inst.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8), // الخلفية الكريمية الرسمية
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar matching the exact screenshot (media_1795163147266_149a2aad.jpg)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      // Notification Bell Button
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.notifications_none, color: Color(0xFF191919), size: 22),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Search Button
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: IconButton(
                          icon: Icon(
                            _isSearchOpen ? Icons.close : Icons.search,
                            color: const Color(0xFF191919),
                            size: 22,
                          ),
                          onPressed: () {
                            setState(() {
                              _isSearchOpen = !_isSearchOpen;
                              if (!_isSearchOpen) _searchQuery = '';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'الشيوخ',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF191919),
                    ),
                  ),
                ],
              ),
            ),

            // Search Bar (if opened)
            if (_isSearchOpen)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 6.0),
                child: TextField(
                  autofocus: true,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن شيخ أو مؤسسة...',
                    prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Colors.grey.shade200),
                    ),
                  ),
                ),
              ),

            const SizedBox(height: 6),

            // Sheikhs List
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : RefreshIndicator(
                      onRefresh: _loadLiveSheikhs,
                      color: AppColors.primary,
                      child: list.isEmpty
                          ? ListView(
                              padding: const EdgeInsets.all(32),
                              children: [
                                const SizedBox(height: 60),
                                Icon(
                                  _loadError != null ? Icons.cloud_off_rounded : Icons.people_outline_rounded,
                                  size: 56,
                                  color: Colors.grey.shade400,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _loadError ?? 'لا يوجد شيوخ مطابقون حالياً',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontFamily: 'Dubai', fontSize: 15, color: Colors.grey.shade600),
                                ),
                                const SizedBox(height: 14),
                                Center(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                                    onPressed: _loadLiveSheikhs,
                                    icon: const Icon(Icons.refresh, color: Colors.white),
                                    label: const Text('إعادة التحميل', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final sheikh = list[index];
                          final isFollowing = sheikh['is_following'] == true;

                          return GestureDetector(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => UserProfileScreen(
                                    userId: int.tryParse('${sheikh['user_id'] ?? sheikh['id'] ?? ''}'),
                                    userName: sheikh['name'] ?? 'فضيلة الشيخ',
                                    userAvatar: (sheikh['avatar'] ?? '').toString(),
                                    episodesCount: sheikh['episodes'] ?? 0,
                                    videosCount: sheikh['videos'] ?? 0,
                                    friendsCount: sheikh['friends'] ?? 0,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFEEEEEE), width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.02),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  // Row 1: Left Friend Button, Center Info, Right Avatar
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      // Action button: Green square +👤
                                      GestureDetector(
                                        onTap: () => _toggleFriend(sheikh),
                                        child: Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: isFollowing
                                                ? const Color(0xFF2E7D32)
                                                : const Color(0xFF00875A),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Icon(
                                            isFollowing ? Icons.check : Icons.person_add_alt_1_outlined,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),

                                      // Center: Name & Institution Badge
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              sheikh['name'],
                                              textAlign: TextAlign.right,
                                              style: const TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF191919),
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            // Institution pill badge
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFE8F5E9),
                                                borderRadius: BorderRadius.circular(20),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    sheikh['institution'],
                                                    style: const TextStyle(
                                                      fontFamily: 'Dubai',
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w600,
                                                      color: Color(0xFF00875A),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    width: 22,
                                                    height: 22,
                                                    decoration: const BoxDecoration(
                                                      color: Color(0xFF00875A),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(
                                                      Icons.mosque_outlined,
                                                      size: 13,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),

                                      // Right: Sheikh Avatar
                                      CircleAvatar(
                                        radius: 28,
                                        backgroundColor: const Color(0xFFF9ECC9),
                                        backgroundImage: sheikh['avatar'] != null
                                            ? NetworkImage(sheikh['avatar'])
                                            : null,
                                        child: sheikh['avatar'] == null
                                            ? const Icon(
                                                Icons.person,
                                                size: 34,
                                                color: Color(0xFF8D6E63),
                                              )
                                            : null,
                                      ),
                                    ],
                                  ),

                                  // Divider
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12.0),
                                    child: Divider(
                                      color: Color(0xFFF0F0F0),
                                      thickness: 1,
                                      height: 1,
                                    ),
                                  ),

                                  // Row 2: 3 Stats Columns (الحلقات، الفيديوهات، الاصدقاء)
                                  Row(
                                    children: [
                                      // الحلقات
                                      Expanded(
                                        child: Column(
                                          children: [
                                            Text(
                                              '${sheikh['episodes']}',
                                              style: const TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF191919),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'الحلقات',
                                              style: TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 30,
                                        color: const Color(0xFFEEEEEE),
                                      ),

                                      // الفيديوهات
                                      Expanded(
                                        child: Column(
                                          children: [
                                            Text(
                                              '${sheikh['videos']}',
                                              style: const TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF191919),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'الفيديوهات',
                                              style: TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 30,
                                        color: const Color(0xFFEEEEEE),
                                      ),

                                      // الاصدقاء
                                      Expanded(
                                        child: Column(
                                          children: [
                                            Text(
                                              '${sheikh['friends']}',
                                              style: const TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF191919),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'الاصدقاء',
                                              style: TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
