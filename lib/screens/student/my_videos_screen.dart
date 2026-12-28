import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/user_videos_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../core/widgets/fullscreen_video_player_dialog.dart';
import '../../providers/auth_provider.dart';
import '../home/add_video_screen.dart';

class MyVideosScreen extends StatefulWidget {
  const MyVideosScreen({super.key});

  @override
  State<MyVideosScreen> createState() => _MyVideosScreenState();
}

class _MyVideosScreenState extends State<MyVideosScreen> {
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = false;
  int? _deletingVideoId;
  List<Map<String, dynamic>> _videos = [];

  @override
  void initState() {
    super.initState();
    _loadVideos();
  }

  Future<void> _loadVideos() async {
    setState(() => _isLoading = true);
    try {
      dynamic res;
      try {
        res = await _apiClient.getMyVideos();
      } catch (e) {
        final uid = Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
        if (uid != null) {
          res = await _apiClient.getUserVideos(uid);
        } else {
          rethrow;
        }
      }
      if (res != null && res.statusCode == 200 && res.data != null) {
        final List items = res.data['data'] ?? [];
        _videos = items.map<Map<String, dynamic>>((v) => {
          'id': v['id'],
          'title': v['description'] ?? v['title'] ?? 'مقطع تلاوة قرآنية',
          'video_url': v['video_url'] ?? '',
          'views_count': v['views_count'] ?? 0,
          'likes_count': v['likes_count'] ?? 0,
        }).toList();
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل فيديوهاتك من السيرفر', e);
      }
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _confirmAndDeleteVideo(Map<String, dynamic> vid) async {
    final int? videoId = vid['id'] is int ? vid['id'] as int : int.tryParse('${vid['id']}');
    if (videoId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'حذف الفيديو',
          textAlign: TextAlign.right,
          style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
        ),
        content: Text(
          'هل أنت متأكد من حذف فيديو "${vid['title']}" نهائياً من السيرفر؟',
          textAlign: TextAlign.right,
          style: const TextStyle(fontFamily: 'Dubai'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف نهائياً', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deletingVideoId = videoId);
    try {
      final res = await _apiClient.deleteVideo(videoId);
      if (res.statusCode == 200 || res.statusCode == 204) {
        if (mounted) {
          setState(() {
            _videos.removeWhere((item) => '${item['id']}' == '$videoId');
          });
          UserVideosService.instance.notifyChanged();
          AppFeedback.showSuccess(context, 'تم حذف الفيديو من السيرفر بنجاح');
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'حذف الفيديو من السيرفر', e);
      }
    } finally {
      if (mounted) {
        setState(() => _deletingVideoId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8),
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
          'فيديوهاتي',
          style: TextStyle(
            fontFamily: 'Dubai',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Color(0xFF191919),
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF00875A),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: IconButton(
              tooltip: 'إضافة فيديو جديد',
              icon: const Icon(Icons.add, size: 20, color: Colors.white),
              onPressed: () {
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const AddVideoScreen()))
                    .then((_) => _loadVideos());
              },
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _videos.isEmpty
              ? _buildEmptyState()
              : _buildVideosGrid(),
    );
  }

  Widget _buildEmptyState() {
    return Column(
      children: [
        const SizedBox(height: 20),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9ECC9).withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.video_library_outlined,
                    size: 46,
                    color: Color(0xFF8D6E63),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'لا توجد فيديوهات',
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00875A),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    ),
                    icon: const Icon(Icons.add, color: Colors.white, size: 19),
                    label: const Text(
                      'إضافة مقطع جديد',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 14, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AddVideoScreen()),
                      ).then((_) => _loadVideos());
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVideosGrid() {
    return RefreshIndicator(
      color: const Color(0xFF00875A),
      onRefresh: _loadVideos,
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final cols = constraints.maxWidth >= 900 ? 4 : (constraints.maxWidth >= 620 ? 3 : 2);
            return GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.78,
              ),
              itemCount: _videos.length,
              itemBuilder: (context, index) {
            final vid = _videos[index];
            final int? vidId = vid['id'] is int ? vid['id'] as int : int.tryParse('${vid['id']}');
            final isDeleting = _deletingVideoId != null && _deletingVideoId == vidId;
            final String videoUrl = (vid['video_url'] ?? '').toString().trim();

            return GestureDetector(
              onTap: () {
                if (videoUrl.isNotEmpty) {
                  FullscreenVideoPlayerDialog.show(
                    context,
                    videoUrl: videoUrl,
                    caption: (vid['title'] ?? '').toString(),
                  );
                }
              },
              child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1A221E),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                children: [
                  const Center(
                    child: Icon(Icons.play_circle_fill_rounded, size: 50, color: Colors.white70),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: GestureDetector(
                      onTap: isDeleting ? null : () => _confirmAndDeleteVideo(vid),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.red.shade700.withOpacity(0.9),
                          shape: BoxShape.circle,
                        ),
                        child: isDeleting
                            ? const Padding(
                                padding: EdgeInsets.all(8.0),
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            vid['title'] ?? '',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '${vid['likes_count']}',
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.favorite, size: 13, color: Colors.redAccent),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            );
          },
            );
          },
        ),
      ),
    );
  }
}
