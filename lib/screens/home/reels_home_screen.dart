import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_assets.dart';
import '../../core/constants/app_config.dart';
import '../../core/network/api_client.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../../core/services/share_service.dart';
import '../../core/services/moderation_service.dart';
import '../../core/services/reels_preload_manager.dart';
import '../../core/services/live_streams_service.dart';
import '../competitions/competitions_screen.dart';
import '../profile/user_profile_screen.dart';
import '../notifications/notifications_screen.dart';
import '../call/live_recitation_room.dart';
import '../sections/sections_hub_screen.dart';
import '../sections/dialogs/create_section_session_dialog.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/services/user_videos_service.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';
import 'add_video_screen.dart';
import 'live_broadcasts_screen.dart';

class ReelsHomeScreen extends StatefulWidget {
  final bool isActive;
  const ReelsHomeScreen({super.key, this.isActive = true});

  @override
  State<ReelsHomeScreen> createState() => _ReelsHomeScreenState();
}

class _ReelsHomeScreenState extends State<ReelsHomeScreen> with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  final ApiClient _apiClient = ApiClient();
  int _currentIndex = 0;
  int _liveBroadcastsCount = 0;
  bool _isLoading = false;
  bool _isOverlayVisible = true;

  // Real Dynamic Reels fetched strictly from Backend API
  final List<Map<String, dynamic>> _reels = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LiveStreamsService.instance.addListener(_onLiveStreamsChanged);
    UserVideosService.instance.changeNotifier.addListener(_onLiveStreamsChanged);
    _loadLiveVideos();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      ReelsPreloadManager.instance.pauseAll();
    } else if (state == AppLifecycleState.resumed && widget.isActive) {
      ReelsPreloadManager.instance.resumeIndex(_currentIndex);
    }
  }

  @override
  void didUpdateWidget(covariant ReelsHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isActive && oldWidget.isActive) {
      ReelsPreloadManager.instance.pauseAll();
    } else if (widget.isActive && !oldWidget.isActive) {
      ReelsPreloadManager.instance.resumeIndex(_currentIndex);
    }
  }

  void _onLiveStreamsChanged() {
    if (mounted) _loadLiveVideos();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LiveStreamsService.instance.removeListener(_onLiveStreamsChanged);
    UserVideosService.instance.changeNotifier.removeListener(_onLiveStreamsChanged);
    _pageController.dispose();
    ReelsPreloadManager.instance.disposeAll();
    super.dispose();
  }

  void _navigateTo(Widget page) {
    ReelsPreloadManager.instance.pauseAll();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => page),
    ).then((_) {
      if (mounted && widget.isActive) {
        ReelsPreloadManager.instance.resumeIndex(_currentIndex);
      }
    });
  }

  Future<void> _loadLiveVideos() async {
    setState(() => _isLoading = true);
    final List<Map<String, dynamic>> combined = [];

    // شاشة الريلز تبدأ بفيديوهات الريلز فقط؛ والبث المباشر (قناتي السعودية + الحلقات المباشرة) في شاشته الخاصة من الزر العلوي
    final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;

    // تحديث عداد الحلقات المباشرة الجارية للزر العلوي
    int ongoingCount = LiveStreamsService.instance.activeStreams
        .where((s) => !(s.gender == 'women' && currentUser?.isFemale != true))
        .length;
    try {
      final clsRes = await _apiClient.getClasses();
      if (clsRes.statusCode == 200 && clsRes.data != null && clsRes.data['data'] is List) {
        for (final cls in clsRes.data['data']) {
          final clsMap = Map<String, dynamic>.from(cls as Map);
          final isOngoing = clsMap['is_ongoing'] == true || clsMap['status'] == 'ongoing';
          final isPrivate = clsMap['is_private'] == true;
          if (isOngoing && !isPrivate && AgeStageHelper.canUserViewClass(clsMap, currentUser)) {
            ongoingCount++;
          }
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _liveBroadcastsCount = ongoingCount);
    }

    // 2. Clear legacy local video cache and fetch videos strictly from server
    await UserVideosService.instance.init();

    try {
      final blockedUserIds = await ModerationService.instance.getBlockedUserIds();
      final res = await _apiClient.getVideos();
      if (res.statusCode == 200 && res.data != null) {
        final List items = res.data['data'] ?? [];
        if (items.isNotEmpty) {
          final liveReels = items.where((item) {
            final u = item['user'] ?? {};
            final ownerId = int.tryParse('${item['user_id'] ?? u['id'] ?? ''}');
            if (ownerId != null && blockedUserIds.contains(ownerId)) {
              return false;
            }
            return AgeStageHelper.canUserViewSheikhOrVideo(u['gender'] ?? item['gender'], currentUser);
          }).map<Map<String, dynamic>>((item) {
            final user = item['user'] ?? {};
            final videoUrl = (item['video_url'] ?? '').toString();
            final ytId = UserVideosService.instance.extractYouTubeId(videoUrl);
            return {
              'id': item['id'] ?? 1,
              'user_id': item['user_id'] ?? user['id'],
              'isLive': false,
              'isYouTube': ytId != null,
              'youtubeId': ytId,
              'thumbnail': ytId != null
                  ? 'https://img.youtube.com/vi/$ytId/hqdefault.jpg'
                  : null,
              'userName': user['name'] ?? 'مستخدم إتقان',
              'rawUserType': user['type']?.toString() ?? '',
              'rawGender': user['gender']?.toString() ?? '',
              'userRole': user['type'] == 'Sheikh'
                  ? (AgeStageHelper.normalizeUserGender(user['gender']) == 'female' ? 'قارئة ومحفّظة' : 'قارئ ومقرئ')
                  : (user['is_volunteer'] == true ? 'متطوع' : 'طالب علم'),
              'isVolunteer': user['is_volunteer'] == true,
              'timeAgo': 'جديد',
              'avatar': user['avatar_url'] ?? '',
              'caption': item['description'] ?? 'تلاوة قرآنية مباركة',
              'likes': item['likes_count'] ?? 0,
              'comments': item['comments_count'] ?? 0,
              'shares': 1,
              'isLiked': item['is_liked'] == true,
              'video_path': videoUrl,
            };
          }).toList();
          combined.addAll(liveReels);
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل مقاطع الفيديو', e);
      }
    }

    if (mounted) {
      setState(() {
        _reels.clear();
        _reels.addAll(combined);
        if (_currentIndex >= _reels.length) {
          _currentIndex = _reels.isEmpty ? 0 : _reels.length - 1;
        }
        _isLoading = false;
      });
      final videoPaths = _reels
          .map((r) => (r['isLive'] == true || r['isYouTube'] == true)
              ? ''
              : (r['video_path']?.toString() ?? ''))
          .toList();
      ReelsPreloadManager.instance.setVideos(videoPaths);
      ReelsPreloadManager.instance.preloadAdjacentReels(_currentIndex);
    }
  }

  String _localizedRole(Map<String, dynamic> reel, LanguageProvider lang) {
    final rawType = (reel['rawUserType'] ?? '').toString();
    if (rawType == 'Sheikh') {
      final isFem = AgeStageHelper.normalizeUserGender(reel['rawGender']) == 'female';
      return isFem
          ? lang.tr('قارئة ومحفّظة', 'Female Reciter')
          : lang.tr('قارئ ومقرئ', 'Sheikh & Reciter');
    }
    if (reel['isVolunteer'] == true) {
      return lang.tr('متطوع', 'Volunteer');
    }
    return lang.tr('طالب علم', 'Student');
  }

  Widget _buildAvatarWidget(dynamic avatarRaw, String userName, {double radius = 22}) {
    final url = (avatarRaw ?? '').toString().trim();
    final hasValidHttp = url.startsWith('http://') || url.startsWith('https://');
    final initial = userName.trim().isNotEmpty
        ? String.fromCharCode(userName.trim().runes.first).toUpperCase()
        : 'إ';
    Widget fallback() => CircleAvatar(
          radius: radius,
          backgroundColor: const Color(0xFF00875A),
          child: Text(
            initial,
            style: TextStyle(
              color: Colors.white,
              fontFamily: 'Dubai',
              fontWeight: FontWeight.bold,
              fontSize: radius * 0.82,
            ),
          ),
        );
    if (!hasValidHttp) return fallback();
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback(),
        ),
      ),
    );
  }

  Future<void> _confirmAndDeleteReel(Map<String, dynamic> reel) async {
    final int? videoId = reel['id'] is int ? reel['id'] as int : int.tryParse('${reel['id']}');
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
        content: const Text(
          'هل أنت متأكد من حذف هذا المقطع نهائياً من السيرفر؟',
          textAlign: TextAlign.right,
          style: TextStyle(fontFamily: 'Dubai'),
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
            child: const Text('حذف', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final res = await _apiClient.deleteVideo(videoId);
      if (res.statusCode == 200 || res.statusCode == 204) {
        if (mounted) {
          ReelsPreloadManager.instance.pauseAll();
          setState(() {
            _reels.removeWhere((r) => '${r['id']}' == '$videoId' && r['isLive'] != true);
            if (_currentIndex >= _reels.length) {
              _currentIndex = _reels.isEmpty ? 0 : _reels.length - 1;
            }
          });
          final videoPaths = _reels
              .map((r) => (r['isLive'] == true || r['isYouTube'] == true)
                  ? ''
                  : (r['video_path']?.toString() ?? ''))
              .toList();
          ReelsPreloadManager.instance.setVideos(videoPaths);
          AppFeedback.showSuccess(context, 'تم حذف الفيديو من السيرفر بنجاح');
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'حذف الفيديو من السيرفر', e);
      }
    }
  }

  void _openUserProfile(Map<String, dynamic> reel) {
    if (reel['isLiveTv'] == true) {
      AppFeedback.showSuccess(
        context,
        '${reel['userName']} • اسحب للأعلى لمشاهدة بقية المقاطع والحلقات',
      );
      return;
    }
    _navigateTo(
      UserProfileScreen(
        userId: int.tryParse('${reel['user_id'] ?? ''}'),
        userName: (reel['userName'] ?? 'مستخدم إتقان').toString(),
        userAvatar: (reel['avatar'] ?? '').toString(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context);
    final bool isAr = lang.isArabic;
    final userRole = Provider.of<AuthProvider>(context).currentUser?.role ?? UserRole.student;
    final canUploadVideo = userRole == UserRole.sheikh ||
        userRole == UserRole.supervisor ||
        userRole == UserRole.institution ||
        userRole == UserRole.admin;

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF00875A)),
        ),
      );
    }

    if (_reels.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFF141414),
        body: SafeArea(
          child: Stack(
            children: [
              // Top Bar with Bell, Live, Add Video
              Positioned(
                top: 12,
                left: 16,
                right: 16,
                child: Directionality(
                  textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        lang.tr('إتقان', 'Etqan'),
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Row(
                        children: [
                          if (canUploadVideo) ...[
                            _buildHeaderCircleBtn(
                              icon: Icons.video_call_rounded,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const AddVideoScreen()),
                              ).then((_) => _loadLiveVideos()),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _buildLiveBroadcastsHeaderBtn(lang),
                          const SizedBox(width: 8),
                          _buildHeaderCircleBtn(
                            icon: Icons.notifications_none_rounded,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Empty Content
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.videocam_outlined, size: 38, color: Colors.white54),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        Provider.of<LanguageProvider>(context).tr('لا توجد مقاطع تلاوة حالياً', 'No recitation clips yet'),
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        Provider.of<LanguageProvider>(context).tr('كن أول من يشارك تلاوة خاشعة على منصة إتقان', 'Be the first to share a recitation on Etqan'),
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 13,
                          color: Colors.white60,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                            ),
                            onPressed: () => _navigateTo(const LiveBroadcastsScreen()),
                            icon: const Icon(Icons.live_tv_rounded, color: Colors.white, size: 18),
                            label: Text(
                              _liveBroadcastsCount > 0
                                  ? '${Provider.of<LanguageProvider>(context).tr('بث مباشر', 'Live')} ($_liveBroadcastsCount)'
                                  : Provider.of<LanguageProvider>(context).tr('البث المباشر', 'Live Broadcasts'),
                              style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                          if (canUploadVideo)
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF00875A),
                                minimumSize: const Size(0, 44),
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                              ),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const AddVideoScreen()),
                                ).then((_) => _loadLiveVideos());
                              },
                              icon: const Icon(Icons.add, color: Colors.white, size: 18),
                              label: Text(
                                lang.tr('إضافة فيديو جديد', 'Add New Video'),
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ),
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
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. Vertical PageView for Reels with Real Video Playback
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            itemCount: _reels.length,
            onPageChanged: (index) {
              setState(() {
                _currentIndex = index;
              });
              ReelsPreloadManager.instance.preloadAdjacentReels(index);
            },
            itemBuilder: (context, index) {
              final reel = _reels[index];
              final isCurrent = index == _currentIndex;

              return Stack(
                fit: StackFit.expand,
                children: [
                  // Real Autoplaying Video Item or Live Stream Card or YouTube Reel
                  reel['isLive'] == true
                      ? _buildLiveStreamReelItem(reel)
                      : (reel['isYouTube'] == true
                          ? YouTubeReelPlayerItem(
                              youtubeId: reel['youtubeId']?.toString() ?? '',
                              thumbnail: reel['thumbnail']?.toString(),
                              isLive: reel['isLiveTv'] == true,
                              isCurrent: isCurrent,
                              isActive: widget.isActive,
                              onTap: () {
                                setState(() {
                                  _isOverlayVisible = !_isOverlayVisible;
                                });
                              },
                            )
                          : ReelVideoPlayerItem(
                              index: index,
                              videoPath: reel['video_path'],
                              isCurrent: isCurrent,
                              isActive: widget.isActive,
                              onTap: () {
                                setState(() {
                                  _isOverlayVisible = !_isOverlayVisible;
                                });
                              },
                            )),

                  // Overlay gradient for contrast
                  if (_isOverlayVisible)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withOpacity(0.55),
                                Colors.transparent,
                                Colors.black.withOpacity(0.85),
                              ],
                              stops: const [0.0, 0.4, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // 2. Floating Action Controls (Language-aware side: Left in AR, Right in EN)
                  if (_isOverlayVisible)
                    Positioned(
                      bottom: 75,
                      left: isAr ? 16 : null,
                      right: isAr ? null : 16,
                      child: Column(
                        children: [
                          // Like / Heart
                          _buildActionIcon(
                            icon: reel['isLiked'] ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: reel['isLiked'] ? Colors.redAccent : Colors.white,
                            label: reel['likes'].toString(),
                            onTap: () async {
                              setState(() {
                                reel['isLiked'] = !reel['isLiked'];
                                if (reel['isLiked']) {
                                  reel['likes'] += 1;
                                } else {
                                  reel['likes'] -= 1;
                                }
                              });
                              try {
                                if (reel['id'] != null && reel['id'] is int) {
                                  await _apiClient.toggleLikeVideo(reel['id']);
                                }
                              } catch (e) {
                                if (mounted) {
                                  AppFeedback.showError(context, lang.tr('الإعجاب بالفيديو', 'Like video'), e);
                                }
                              }
                            },
                          ),
                          const SizedBox(height: 16),

                          // Comment
                          _buildActionIcon(
                            icon: Icons.chat_bubble_outline_rounded,
                            color: Colors.white,
                            label: reel['comments'].toString(),
                            onTap: () => _showCommentsSheet(context, reel),
                          ),
                          const SizedBox(height: 16),

                          // Expand / Fullscreen
                          _buildActionIcon(
                            icon: Icons.crop_free_rounded,
                            color: Colors.white,
                            label: '',
                            onTap: () {
                              _showFullscreenPlayer(context, reel);
                            },
                          ),
                          const SizedBox(height: 16),

                          // Share
                          _buildActionIcon(
                            icon: Icons.near_me_outlined,
                            color: Colors.white,
                            label: '',
                            onTap: () {
                              final String shareUrl = reel['isLiveTv'] == true
                                  ? (reel['youtubeUrl']?.toString() ?? 'https://www.youtube.com/watch?v=${reel['youtubeId']}')
                                  : '${AppConfig.host}/videos/${reel['id']}';
                              final textToShare = '${reel['caption']}\n$shareUrl';
                              ShareService.shareText(
                                text: textToShare,
                                title: lang.tr('مشاركة مقطع إتقان', 'Share Etqan Clip'),
                              );
                            },
                          ),
                          if (reel['isLive'] != true &&
                              reel['id'] is int &&
                              (Provider.of<AuthProvider>(context, listen: false).currentUser?.role == UserRole.admin ||
                                  (Provider.of<AuthProvider>(context, listen: false).currentUser?.id != null &&
                                      '${reel['user_id'] ?? ''}' ==
                                          '${Provider.of<AuthProvider>(context, listen: false).currentUser?.id}'))) ...[
                            const SizedBox(height: 16),
                            _buildActionIcon(
                              icon: Icons.delete_outline_rounded,
                              color: Colors.redAccent,
                              label: lang.tr('حذف', 'Delete'),
                              onTap: () => _confirmAndDeleteReel(reel),
                            ),
                          ] else if (reel['isLive'] != true && reel['isLiveTv'] != true) ...[
                            const SizedBox(height: 16),
                            _buildActionIcon(
                              icon: Icons.flag_outlined,
                              color: Colors.white,
                              label: lang.tr('إبلاغ', 'Report'),
                              onTap: () {
                                final ownerId = int.tryParse('${reel['user_id'] ?? ''}');
                                ModerationService.instance.showReportOrBlockSheet(
                                  context,
                                  contentType: 'video',
                                  contentId: '${reel['id']}',
                                  targetUserId: ownerId,
                                  targetUserName: reel['userName']?.toString(),
                                  onBlocked: () {
                                    if (!mounted || ownerId == null) return;
                                    setState(() {
                                      _reels.removeWhere((r) => '${r['user_id'] ?? ''}' == '$ownerId');
                                      if (_currentIndex >= _reels.length) {
                                        _currentIndex = _reels.isEmpty ? 0 : _reels.length - 1;
                                      }
                                    });
                                  },
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),

                  // 3. Bottom Author Info (Language-aware side & textDirection)
                  if (_isOverlayVisible)
                    Positioned(
                      bottom: 24,
                      right: isAr ? 16 : 75,
                      left: isAr ? 75 : 16,
                      child: Directionality(
                        textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: () => _openUserProfile(reel),
                              child: Row(
                                children: [
                                  _buildAvatarWidget(
                                    reel['avatar'],
                                    (reel['userName'] ?? '').toString(),
                                    radius: 22,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                reel['userName'] ?? '',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  fontFamily: 'Dubai',
                                                  shadows: [
                                                    Shadow(color: Colors.black, blurRadius: 4),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            if (reel['isVolunteer'] == true) ...[
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF00875A),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  lang.tr('متطوع', 'Volunteer'),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            Flexible(
                                              child: Text(
                                                _localizedRole(reel, lang),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: Colors.white.withOpacity(0.85),
                                                  fontSize: 11,
                                                  fontFamily: 'Dubai',
                                                  shadows: const [
                                                    Shadow(color: Colors.black, blurRadius: 3),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          lang.tr('جديد', 'New'),
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(0.7),
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            // Caption Text
                            Text(
                              reel['caption'] ?? '',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Dubai',
                                shadows: [
                                  Shadow(color: Colors.black87, blurRadius: 5),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),

          // 4. Top Header Bar (Clean responsive layout, no Search overflow, AR/EN aware)
          if (_isOverlayVisible)
            SafeArea(
              child: Directionality(
                textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Competitions Badge (Fits cleanly inside screen bounds)
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const CompetitionsScreen()),
                          );
                        },
                        child: Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFD4A037), Color(0xFFB88628)],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFFFE082), width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.28),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 17),
                              const SizedBox(width: 5),
                              Text(
                                lang.tr('المسابقات', 'Competitions'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Dubai',
                                  shadows: [
                                    Shadow(color: Colors.black26, blurRadius: 3),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Action Buttons (Add Video, Live Broadcasts, Notification Bell)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (canUploadVideo) ...[
                            GestureDetector(
                              onTap: () {
                                _navigateTo(const AddVideoScreen());
                              },
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.black.withOpacity(0.75),
                                  border: Border.all(color: Colors.white, width: 1.4),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFF00875A),
                                    ),
                                    child: const Icon(Icons.add, color: Colors.white, size: 17),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _buildLiveBroadcastsHeaderBtn(lang),
                          const SizedBox(width: 8),
                          _buildHeaderCircleBtn(
                            icon: Icons.notifications_none_rounded,
                            onTap: () {
                              _navigateTo(const NotificationsScreen());
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLiveStreamReelItem(Map<String, dynamic> reel) {
    return Container(
      color: const Color(0xFF0A1813),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Islamic Background Ambient Glow
          Center(
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFE53935).withOpacity(0.2),
                    blurRadius: 100,
                    spreadRadius: 40,
                  ),
                ],
              ),
            ),
          ),
          // Live Broadcast Content Card
          Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(74.0, 0, 24.0, 40.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Glowing Live Avatar
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFE53935), width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFE53935).withOpacity(0.5),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: _buildAvatarWidget(
                      reel['avatar'],
                      (reel['userName'] ?? '').toString(),
                      radius: 54,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 🔴 Live Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE53935),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFE53935).withOpacity(0.5),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.circle, color: Colors.white, size: 8),
                        const SizedBox(width: 6),
                        Text(
                          'بث مباشر حي • ${reel['viewerCount']} مشاهد',
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Animated Live Audio Equalizer Bars
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(14, (i) {
                      final heights = [14.0, 26.0, 38.0, 18.0, 32.0, 44.0, 28.0, 16.0, 36.0, 24.0, 30.0, 20.0, 40.0, 22.0];
                      return Container(
                        width: 4,
                        height: heights[i % heights.length],
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00875A),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 14),

                  // Section Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00875A).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF00875A).withOpacity(0.4)),
                    ),
                    child: Text(
                      reel['userRole'] ?? 'بث مباشر',
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF66BB6A),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Live Broadcast Title
                  Text(
                    reel['caption'] ?? 'بث مباشر مبارك',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Direct Join Button
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                      elevation: 6,
                    ),
                    onPressed: () {
                      final int? cId = reel['classRoomId'] is int
                          ? reel['classRoomId'] as int
                          : int.tryParse('${reel['classRoomId'] ?? ''}');
                      final isSheikh = (Provider.of<AuthProvider>(context, listen: false).currentUser?.role ?? UserRole.student) != UserRole.student;
                      _navigateTo(
                        LiveRecitationRoom(
                          roomId: reel['roomId'] ?? (cId != null ? 'room_srv_$cId' : 'room_${reel['id']}'),
                          circleTitle: reel['caption'] ?? 'بث مباشر بإتقان',
                          isSheikh: isSheikh,
                          classRoomId: cId,
                          sheikhName: reel['userName']?.toString(),
                          subscribersCount: reel['viewerCount'] is int ? reel['viewerCount'] as int : 1,
                          capacity: reel['capacity'] is int ? reel['capacity'] as int : 30,
                        ),
                      );
                    },
                    icon: const Icon(Icons.sensors_rounded, color: Colors.white, size: 20),
                    label: const Text(
                      'انضم للبث المباشر الآن (تحدث واستمع)',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildYouTubeReelItem(Map<String, dynamic> reel) {
    final thumb = reel['thumbnail'] ??
        (reel['youtubeId'] != null
            ? 'https://img.youtube.com/vi/${reel['youtubeId']}/hqdefault.jpg'
            : '');

    return GestureDetector(
      onTap: () {
        setState(() {
          _isOverlayVisible = !_isOverlayVisible;
        });
      },
      child: Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background High-Res YouTube Thumbnail
            if (thumb.toString().isNotEmpty)
              CachedNetworkImage(
                imageUrl: thumb.toString(),
                fit: BoxFit.cover,
                placeholder: (context, url) => const Center(
                  child: CircularProgressIndicator(color: Color(0xFF00875A)),
                ),
                errorWidget: (context, url, error) => const Center(
                  child: Icon(Icons.video_library_rounded, size: 64, color: Colors.white38),
                ),
              )
            else
              const Center(
                child: Icon(Icons.video_library_rounded, size: 64, color: Colors.white38),
              ),

            // Ambient dark gradient for text legibility
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.6),
                    Colors.transparent,
                    Colors.black.withOpacity(0.85),
                  ],
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),

            // Centered YouTube Play Button & Badge
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 50,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF0000), // Official YouTube Red
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF0000).withOpacity(0.5),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.65),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.ondemand_video_rounded, color: Colors.white, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'فيديو يوتيوب مسجل في المنصة',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveBroadcastsHeaderBtn(LanguageProvider lang) {
    return GestureDetector(
      onTap: () {
        _navigateTo(const LiveBroadcastsScreen());
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.live_tv_rounded, color: Colors.white, size: 16),
            const SizedBox(width: 4),
            Text(
              _liveBroadcastsCount > 0
                  ? '${lang.tr('بث مباشر', 'Live')} ($_liveBroadcastsCount)'
                  : lang.tr('بث مباشر', 'Live'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                fontFamily: 'Dubai',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCircleBtn({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withOpacity(0.4),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }

  Widget _buildActionIcon({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withOpacity(0.35),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          if (label.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Real Per-Reel Comments Bottom Sheet (Server-synced + Profanity Filter + Admin/Owner Delete)
  void _showCommentsSheet(BuildContext context, Map<String, dynamic> reel) {
    final commentController = TextEditingController();
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final bool isAr = lang.isArabic;
    final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final bool isAdmin = currentUser?.role == UserRole.admin;
    final int? videoId = reel['id'] is int ? reel['id'] as int : int.tryParse('${reel['id']}');

    List<Map<String, dynamic>> comments = [];
    bool isLoadingComments = true;
    bool isPosting = false;
    bool didStartLoad = false;

    Map<String, dynamic> normalizeComment(dynamic raw) {
      final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final user = map['user'] is Map ? Map<String, dynamic>.from(map['user'] as Map) : <String, dynamic>{};
      return {
        'id': int.tryParse('${map['id'] ?? ''}'),
        'user_id': int.tryParse('${map['user_id'] ?? user['id'] ?? ''}'),
        'name': (user['name'] ?? map['user_name'] ?? map['name'] ?? lang.tr('مستخدم إتقان', 'Etqan User')).toString(),
        'time': (map['created_at_human'] ?? map['time'] ?? lang.tr('الآن', 'Now')).toString(),
        'text': (map['text'] ?? map['comment'] ?? '').toString(),
        'avatar': (user['avatar_url'] ?? map['avatar_url'] ?? '').toString(),
        'likes': int.tryParse('${map['likes_count'] ?? map['likes'] ?? 0}') ?? 0,
        'isLiked': map['is_liked'] == true,
      };
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          if (!didStartLoad) {
            didStartLoad = true;
            if (videoId == null) {
              isLoadingComments = false;
            } else {
              _apiClient.getVideoComments(videoId).then((res) {
                if (!sheetCtx.mounted) return;
                final dynamic rawList = res.data is Map
                    ? (res.data['data'] ?? res.data['comments'] ?? [])
                    : (res.data is List ? res.data : []);
                final List parsed = rawList is List ? rawList : [];
                setModalState(() {
                  comments = parsed.map(normalizeComment).toList();
                  isLoadingComments = false;
                  reel['comments'] = comments.length;
                });
                if (mounted) setState(() {});
              }).catchError((e) {
                if (!sheetCtx.mounted) return;
                setModalState(() => isLoadingComments = false);
                AppFeedback.showError(sheetCtx, lang.tr('تحميل التعليقات', 'Load comments'), e);
              });
            }
          }

          Future<void> submitComment() async {
            final text = commentController.text.trim();
            if (text.isEmpty || isPosting || videoId == null) return;

            final allowed = await ModerationService.instance.allowOutgoingChatOrAlertAdmin(
              sheetCtx,
              text: text,
              contentType: 'video_comment',
              contentId: '$videoId',
              contextLabel: lang.tr('تعليق على مقطع ريلز', 'Reel comment'),
            );
            if (!allowed) {
              commentController.clear();
              return;
            }

            setModalState(() => isPosting = true);
            try {
              final res = await _apiClient.postVideoComment(videoId, text);
              if (!sheetCtx.mounted) return;
              final dynamic dataObj = res.data is Map ? (res.data['data'] ?? res.data) : null;
              final Map<String, dynamic> created = dataObj is Map
                  ? normalizeComment(dataObj)
                  : {
                      'id': null,
                      'user_id': currentUser?.id,
                      'name': currentUser?.name ?? lang.tr('أنت', 'You'),
                      'time': lang.tr('الآن', 'Now'),
                      'text': text,
                      'avatar': currentUser?.avatar ?? '',
                      'likes': 0,
                      'isLiked': false,
                    };
              setModalState(() {
                comments.insert(0, created);
                reel['comments'] = comments.length;
                isPosting = false;
              });
              if (mounted) setState(() {});
              commentController.clear();
            } catch (e) {
              if (sheetCtx.mounted) {
                setModalState(() => isPosting = false);
                AppFeedback.showError(sheetCtx, lang.tr('إرسال التعليق', 'Post comment'), e);
              }
            }
          }

          Future<void> deleteComment(Map<String, dynamic> c) async {
            final int? cId = c['id'] as int?;
            if (videoId == null || cId == null) return;
            final confirm = await showDialog<bool>(
              context: sheetCtx,
              builder: (dCtx) => Directionality(
                textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                child: AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: Text(
                    lang.tr('حذف التعليق', 'Delete Comment'),
                    style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
                  ),
                  content: Text(
                    lang.tr('هل تريد حذف هذا التعليق نهائياً؟', 'Permanently delete this comment?'),
                    style: const TextStyle(fontFamily: 'Dubai'),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx, false),
                      child: Text(lang.tr('إلغاء', 'Cancel'), style: const TextStyle(fontFamily: 'Dubai', color: Colors.grey)),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                      onPressed: () => Navigator.pop(dCtx, true),
                      child: Text(lang.tr('حذف', 'Delete'), style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
            if (confirm != true || !sheetCtx.mounted) return;
            try {
              await _apiClient.deleteVideoComment(videoId, cId);
              if (!sheetCtx.mounted) return;
              setModalState(() {
                comments.removeWhere((item) => item['id'] == cId);
                reel['comments'] = comments.length;
              });
              if (mounted) setState(() {});
              AppFeedback.showSuccess(sheetCtx, lang.tr('تم حذف التعليق بنجاح', 'Comment deleted'));
            } catch (e) {
              if (sheetCtx.mounted) {
                AppFeedback.showError(sheetCtx, lang.tr('حذف التعليق', 'Delete comment'), e);
              }
            }
          }

          return Directionality(
            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
            child: Container(
              height: MediaQuery.of(sheetCtx).size.height * 0.75,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Center(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF0F2F5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, color: Color(0xFF65676B), size: 20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      '${lang.tr('التعليقات', 'Comments')} (${comments.length})',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Dubai',
                        color: Color(0xFF1E2822),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, thickness: 0.8, color: Color(0xFFEEEEEE)),

                  // Real Server Comments List
                  Expanded(
                    child: isLoadingComments
                        ? const Center(
                            child: CircularProgressIndicator(color: Color(0xFF00875A)),
                          )
                        : comments.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24.0),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.chat_bubble_outline_rounded, size: 44, color: Colors.grey.shade300),
                                      const SizedBox(height: 10),
                                      Text(
                                        lang.tr('لا توجد تعليقات بعد على هذا المقطع', 'No comments on this clip yet'),
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        lang.tr('كن أول من يكتب تعليقاً طيباً', 'Be the first to share a kind comment'),
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 12,
                                          color: Colors.grey.shade400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                itemCount: comments.length,
                                itemBuilder: (context, i) {
                                  final c = comments[i];
                                  final int? cUid = c['user_id'] as int?;
                                  final int? cId = c['id'] as int?;
                                  final bool canDelete = cId != null &&
                                      (isAdmin || (currentUser?.id != null && cUid == currentUser?.id));
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 10.0),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _buildAvatarWidget(c['avatar'], (c['name'] ?? '').toString(), radius: 20),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      c['name'] ?? '',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 14,
                                                        fontFamily: 'Dubai',
                                                        color: Color(0xFF1E2822),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    c['time'] ?? '',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontFamily: 'Dubai',
                                                      color: Colors.grey.shade500,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                c['text'] ?? '',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontFamily: 'Dubai',
                                                  color: Color(0xFF2D3748),
                                                  height: 1.35,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (canDelete) ...[
                                              IconButton(
                                                tooltip: lang.tr('حذف التعليق', 'Delete comment'),
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                                icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 19),
                                                onPressed: () => deleteComment(c),
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                GestureDetector(
                                                  onTap: () {
                                                    setModalState(() {
                                                      c['isLiked'] = !(c['isLiked'] == true);
                                                      c['likes'] = (c['likes'] as int? ?? 0) + (c['isLiked'] ? 1 : -1);
                                                      if ((c['likes'] as int) < 0) c['likes'] = 0;
                                                    });
                                                    if (videoId != null && cId != null) {
                                                      _apiClient.toggleCommentLike(videoId, cId).then((_) {}, onError: (_) {});
                                                    }
                                                  },
                                                  child: Icon(
                                                    c['isLiked'] == true ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                                    color: c['isLiked'] == true ? Colors.redAccent : Colors.grey.shade400,
                                                    size: 20,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${c['likes'] ?? 0}',
                                                  style: TextStyle(
                                                    color: Colors.grey.shade600,
                                                    fontSize: 11,
                                                    fontFamily: 'Dubai',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                  ),

                  // Bottom Input Bar
                  Container(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.of(sheetCtx).viewInsets.bottom +
                          MediaQuery.of(sheetCtx).padding.bottom +
                          12,
                      top: 10,
                      left: 16,
                      right: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.shade200, width: 0.8)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.grey.shade400, width: 1.0),
                            ),
                            child: Center(
                              child: TextField(
                                controller: commentController,
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: lang.tr('اكتب تعليقاً طيباً...', 'Write a comment...'),
                                  hintStyle: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 13,
                                    fontFamily: 'Dubai',
                                  ),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onSubmitted: (_) => submitComment(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        GestureDetector(
                          onTap: isPosting ? null : submitComment,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: isPosting ? Colors.grey : const Color(0xFF00875A),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: isPosting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) {
      commentController.dispose();
      if (mounted && widget.isActive) {
        ReelsPreloadManager.instance.resumeIndex(_currentIndex);
      }
    });
  }

  // Real Fullscreen Video Player (YouTube + MP4 Reels with real scrubbing & playback)
  void _showFullscreenPlayer(BuildContext context, Map<String, dynamic> reel) {
    ReelsPreloadManager.instance.pauseAll();
    final String ytId = reel['youtubeId']?.toString() ?? '';
    final bool isYt = reel['isYouTube'] == true && ytId.isNotEmpty;
    final String videoUrl = (reel['video_path'] ?? '').toString().trim();

    if (isYt) {
      final fsYtCtrl = YoutubePlayerController(
        initialVideoId: ytId,
        flags: YoutubePlayerFlags(
          autoPlay: true,
          mute: false,
          isLive: reel['isLiveTv'] == true,
          loop: reel['isLiveTv'] != true,
        ),
      );
      showDialog(
        context: context,
        useSafeArea: false,
        builder: (ctx) => Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              Center(
                child: YoutubePlayer(
                  controller: fsYtCtrl,
                  showVideoProgressIndicator: reel['isLiveTv'] != true,
                  progressIndicatorColor: const Color(0xFF00875A),
                ),
              ),
              Positioned(
                top: 40,
                left: 20,
                child: GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                    child: const Icon(Icons.close, color: Colors.white, size: 24),
                  ),
                ),
              ),
            ],
          ),
        ),
      ).then((_) {
        try {
          fsYtCtrl.dispose();
        } catch (_) {}
        if (mounted && widget.isActive) {
          ReelsPreloadManager.instance.resumeIndex(_currentIndex);
        }
      });
      return;
    }

    if (videoUrl.isEmpty) {
      if (mounted && widget.isActive) {
        ReelsPreloadManager.instance.resumeIndex(_currentIndex);
      }
      return;
    }

    showDialog(
      context: context,
      useSafeArea: false,
      builder: (ctx) => _FullscreenReelVideoDialog(
        videoUrl: videoUrl,
        caption: (reel['caption'] ?? '').toString(),
      ),
    ).then((_) {
      if (mounted && widget.isActive) {
        ReelsPreloadManager.instance.resumeIndex(_currentIndex);
      }
    });
  }

  void _showSearchScreen(BuildContext context) {
    ReelsPreloadManager.instance.pauseAll();
    String query = '';
    String filter = 'all'; // 'all' | 'reels' | 'sheikhs'
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final q = query.trim().toLowerCase();
          final filteredReels = _reels.asMap().entries.where((e) {
            final r = e.value;
            final name = (r['userName'] ?? '').toString().toLowerCase();
            final caption = (r['caption'] ?? '').toString().toLowerCase();
            final role = (r['userRole'] ?? '').toString().toLowerCase();
            if (filter == 'sheikhs' && !role.contains('قار') && !role.contains('شيخ') && !role.contains('معلم')) {
              return false;
            }
            if (q.isEmpty) return true;
            return name.contains(q) || caption.contains(q);
          }).toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.9,
            decoration: const BoxDecoration(
              color: Color(0xFFFCFBE8),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF191919)),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ),
                      const Text(
                        'بحث',
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF191919),
                        ),
                      ),
                      const SizedBox(width: 38),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: TextField(
                      autofocus: true,
                      textAlign: TextAlign.right,
                      onChanged: (v) => setSheetState(() => query = v),
                      decoration: const InputDecoration(
                        hintText: 'ابحث باسم القارئ أو السورة أو الموضوع...',
                        hintStyle: TextStyle(fontFamily: 'Dubai', color: Colors.grey, fontSize: 13),
                        border: InputBorder.none,
                        prefixIcon: Icon(Icons.search, color: Color(0xFF00875A)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      for (final opt in const [
                        ('all', 'الكل'),
                        ('reels', 'مقاطع الريلز'),
                        ('sheikhs', 'القراء والشيوخ'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(
                              opt.$2,
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 12,
                                color: filter == opt.$1 ? Colors.white : Colors.black87,
                              ),
                            ),
                            selected: filter == opt.$1,
                            selectedColor: const Color(0xFF00875A),
                            onSelected: (_) => setSheetState(() => filter = opt.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filteredReels.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد نتائج مطابقة للبحث',
                            style: TextStyle(fontFamily: 'Dubai', color: Colors.grey, fontSize: 14),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: filteredReels.length,
                          itemBuilder: (_, idx) {
                            final entry = filteredReels[idx];
                            final reel = entry.value;
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFE8F5E9),
                                  child: Icon(Icons.play_circle_fill, color: Color(0xFF00875A)),
                                ),
                                title: Text(
                                  (reel['caption'] ?? '').toString().isNotEmpty
                                      ? reel['caption'].toString()
                                      : (reel['userName'] ?? 'تلاوة مباركة').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5),
                                ),
                                subtitle: Text(
                                  '${reel['userName'] ?? ''} • ${reel['userRole'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.grey),
                                ),
                                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: Color(0xFF00875A)),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  if (_pageController.hasClients) {
                                    _pageController.jumpToPage(entry.key);
                                  }
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    ).then((_) {
      if (mounted && widget.isActive) {
        ReelsPreloadManager.instance.resumeIndex(_currentIndex);
      }
    });
  }
}

/// Dedicated Video Player Item for Auto-play and Loop
class ReelVideoPlayerItem extends StatefulWidget {
  final int index;
  final String videoPath;
  final bool isCurrent;
  final bool isActive;
  final VoidCallback onTap;

  const ReelVideoPlayerItem({
    super.key,
    required this.index,
    required this.videoPath,
    required this.isCurrent,
    this.isActive = true,
    required this.onTap,
  });

  @override
  State<ReelVideoPlayerItem> createState() => _ReelVideoPlayerItemState();
}

class _ReelVideoPlayerItemState extends State<ReelVideoPlayerItem> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  String _errorReason = '';
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      _controller = await ReelsPreloadManager.instance.getControllerForPath(widget.videoPath);
      _ownsController = false;
      final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
      if (widget.isCurrent && widget.isActive && isCurrentRoute && mounted) {
        await _controller!.setVolume(1.0);
        await _controller!.play();
      } else {
        await _controller!.setVolume(0.0);
        await _controller!.pause();
      }
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (_) {
      try {
        final path = widget.videoPath;
        if (path.startsWith('http://') || path.startsWith('https://')) {
          _controller = VideoPlayerController.networkUrl(Uri.parse(path));
        } else if (File(path).existsSync() || path.startsWith('/') || path.contains('\\')) {
          _controller = VideoPlayerController.file(File(path));
        } else {
          _controller = VideoPlayerController.asset(path);
        }
        _ownsController = true;
        await _controller!.initialize();
        _controller!.setLooping(true);
        final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
        if (widget.isCurrent && widget.isActive && isCurrentRoute && mounted) {
          await _controller!.setVolume(1.0);
          await _controller!.play();
        } else {
          await _controller!.setVolume(0.0);
          await _controller!.pause();
        }
        if (mounted) {
          setState(() {
            _isInitialized = true;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _hasError = true;
            _errorReason = e.toString();
          });
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant ReelVideoPlayerItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller != null && _isInitialized) {
      final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
      final shouldPlay = widget.isCurrent && widget.isActive && isCurrentRoute;
      final wasPlaying = oldWidget.isCurrent && oldWidget.isActive;
      if (shouldPlay && !wasPlaying) {
        _controller!.setVolume(1.0);
        _controller!.play();
      } else if (!shouldPlay && wasPlaying) {
        _controller!.setVolume(0.0);
        _controller!.pause();
      }
    }
  }

  @override
  void deactivate() {
    try {
      _controller?.setVolume(0.0);
      _controller?.pause();
    } catch (_) {}
    super.deactivate();
  }

  @override
  void dispose() {
    try {
      _controller?.setVolume(0.0);
      _controller?.pause();
      if (_ownsController) {
        _controller?.dispose();
      }
    } catch (_) {}
    super.dispose();
  }

  void _togglePlayPause() {
    if (_controller == null || !_isInitialized) return;
    setState(() {
      if (_controller!.value.isPlaying) {
        _controller!.pause();
      } else {
        _controller!.play();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 54),
              const SizedBox(height: 12),
              const Text(
                'تعذر تشغيل الفيديو',
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Dubai'),
              ),
              if (_errorReason.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _errorReason,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 11, fontFamily: 'Dubai'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (!_isInitialized || _controller == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Color(0xFF00875A)),
        ),
      );
    }

    final isPlaying = _controller!.value.isPlaying;

    return GestureDetector(
      onTap: () {
        _togglePlayPause();
        widget.onTap();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 1080,
              height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 1920,
              child: VideoPlayer(_controller!),
            ),
          ),

          // Central Play Indicator when Paused
          if (!isPlaying)
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.5),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.4), width: 2),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 44,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// مشغل تفاعلي حقيقي لفيديوهات اليوتيوب داخل الريلز (يدعم التشغيل والتحكم التلقائي بالصوت والبث المباشر)
class YouTubeReelPlayerItem extends StatefulWidget {
  final String youtubeId;
  final String? thumbnail;
  final bool isLive;
  final bool isCurrent;
  final bool isActive;
  final VoidCallback onTap;

  const YouTubeReelPlayerItem({
    super.key,
    required this.youtubeId,
    this.thumbnail,
    this.isLive = false,
    required this.isCurrent,
    this.isActive = true,
    required this.onTap,
  });

  @override
  State<YouTubeReelPlayerItem> createState() => _YouTubeReelPlayerItemState();
}

class _YouTubeReelPlayerItemState extends State<YouTubeReelPlayerItem> {
  YoutubePlayerController? _ytController;
  bool _isPlayerReady = false;

  @override
  void initState() {
    super.initState();
    _initYouTube();
  }

  void _initYouTube() {
    if (widget.youtubeId.isEmpty) return;
    _ytController = YoutubePlayerController(
      initialVideoId: widget.youtubeId,
      flags: YoutubePlayerFlags(
        autoPlay: widget.isCurrent && widget.isActive,
        mute: false,
        isLive: widget.isLive,
        loop: !widget.isLive,
        hideControls: true,
        disableDragSeek: true,
        showLiveFullscreenButton: false,
      ),
    )..addListener(_onPlayerStateChange);
  }

  void _onPlayerStateChange() {
    if (mounted && _ytController != null) {
      if (_ytController!.value.isReady && !_isPlayerReady) {
        setState(() => _isPlayerReady = true);
      }
    }
  }

  @override
  void didUpdateWidget(covariant YouTubeReelPlayerItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ytController != null) {
      if (widget.youtubeId != oldWidget.youtubeId && widget.youtubeId.isNotEmpty) {
        _ytController!.load(widget.youtubeId);
      }
      final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
      final shouldPlay = widget.isCurrent && widget.isActive && isCurrentRoute;
      final wasPlaying = oldWidget.isCurrent && oldWidget.isActive;
      if (shouldPlay && !wasPlaying) {
        _ytController!.unMute();
        _ytController!.play();
      } else if (!shouldPlay && wasPlaying) {
        _ytController!.mute();
        _ytController!.pause();
      }
    }
  }

  @override
  void deactivate() {
    try {
      _ytController?.mute();
      _ytController?.pause();
    } catch (_) {}
    super.deactivate();
  }

  @override
  void dispose() {
    try {
      _ytController?.mute();
      _ytController?.pause();
      _ytController?.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final thumb = widget.thumbnail ??
        (widget.youtubeId.isNotEmpty
            ? 'https://img.youtube.com/vi/${widget.youtubeId}/hqdefault.jpg'
            : '');

    if (_ytController == null || widget.youtubeId.isEmpty) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Icon(Icons.video_library_rounded, size: 64, color: Colors.white38),
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        widget.onTap();
        if (_ytController != null) {
          if (_ytController!.value.isPlaying) {
            _ytController!.pause();
          } else {
            _ytController!.play();
          }
          setState(() {});
        }
      },
      child: Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // مشغل اليوتيوب الحقيقي في كامل مساحة الشاشة
            Center(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: MediaQuery.of(context).size.width,
                  height: MediaQuery.of(context).size.height,
                  child: YoutubePlayer(
                    controller: _ytController!,
                    showVideoProgressIndicator: true,
                    progressIndicatorColor: const Color(0xFF00875A),
                    progressColors: const ProgressBarColors(
                      playedColor: Color(0xFF00875A),
                      handleColor: Color(0xFF00875A),
                    ),
                    onReady: () {
                      if (mounted) setState(() => _isPlayerReady = true);
                    },
                  ),
                ),
              ),
            ),

            // شاشة تحميل وغلاف احتياطي قبل بدء بث الفيديو
            if (!_isPlayerReady && thumb.isNotEmpty)
              Positioned.fill(
                child: CachedNetworkImage(
                  imageUrl: thumb,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => const Center(
                    child: CircularProgressIndicator(color: Color(0xFF00875A)),
                  ),
                ),
              ),

            if (widget.isLive)
              Positioned(
                top: 66,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53935),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFE53935).withOpacity(0.45),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, color: Colors.white, size: 8),
                      SizedBox(width: 5),
                      Text(
                        'بث مباشر رسمي 24/7',
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // أيقونة إيقاف مؤقت عند الضغط
            if (_ytController != null && !_ytController!.value.isPlaying && _isPlayerReady)
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withOpacity(0.4), width: 2),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 44,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FullscreenReelVideoDialog extends StatefulWidget {
  final String videoUrl;
  final String caption;

  const _FullscreenReelVideoDialog({
    required this.videoUrl,
    required this.caption,
  });

  @override
  State<_FullscreenReelVideoDialog> createState() => _FullscreenReelVideoDialogState();
}

class _FullscreenReelVideoDialogState extends State<_FullscreenReelVideoDialog> {
  VideoPlayerController? _controller;
  bool _hasError = false;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Future<void> _initController() async {
    try {
      final uri = Uri.tryParse(widget.videoUrl);
      final ctrl = (uri != null && (uri.scheme == 'http' || uri.scheme == 'https'))
          ? VideoPlayerController.networkUrl(uri)
          : VideoPlayerController.file(File(widget.videoUrl));
      _controller = ctrl;
      ctrl.addListener(_onTick);
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(1.0);
      await ctrl.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final totalSecs = d.inSeconds.clamp(0, 359999);
    final mins = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final initialized = ctrl != null && ctrl.value.isInitialized;
    final isPlaying = initialized && ctrl.value.isPlaying;
    final pos = initialized ? ctrl.value.position : Duration.zero;
    final dur = initialized ? ctrl.value.duration : Duration.zero;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_hasError)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline_rounded, color: Colors.white54, size: 48),
                    SizedBox(height: 10),
                    Text(
                      'تعذر تشغيل الفيديو بملء الشاشة',
                      style: TextStyle(color: Colors.white70, fontFamily: 'Dubai', fontSize: 15),
                    ),
                  ],
                ),
              )
            else if (!initialized)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFF00875A)),
              )
            else
              Center(
                child: AspectRatio(
                  aspectRatio: ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 9 / 16,
                  child: VideoPlayer(ctrl),
                ),
              ),

            // Close Button X (Top Left)
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                    ),
                  ),
                ),
              ),
            ),

            // Center Play/Pause Toggle
            if (initialized && (_showControls || !isPlaying))
              Center(
                child: GestureDetector(
                  onTap: () {
                    if (isPlaying) {
                      ctrl.pause();
                    } else {
                      ctrl.play();
                    }
                    setState(() {});
                  },
                  child: Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black54,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Center(
                      child: Icon(
                        isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                  ),
                ),
              ),

            // Bottom Real Timeline Scrubber
            if (initialized && _showControls)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 20,
                left: 18,
                right: 18,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Text(
                        _fmt(pos),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: VideoProgressIndicator(
                          ctrl,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          colors: const VideoProgressColors(
                            playedColor: Color(0xFF00875A),
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _fmt(dur),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
