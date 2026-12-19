import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../core/constants/category_mapping.dart';
import '../../core/network/api_client.dart';
import '../../core/services/live_streams_service.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../../models/user_model.dart';
import '../call/live_recitation_room.dart';
import 'widgets/web_youtube_embed.dart';

class LiveBroadcastsScreen extends StatefulWidget {
  const LiveBroadcastsScreen({super.key});

  @override
  State<LiveBroadcastsScreen> createState() => _LiveBroadcastsScreenState();
}

class _LiveBroadcastsScreenState extends State<LiveBroadcastsScreen> {
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = true;
  List<Map<String, dynamic>> _tvChannels = [];
  List<Map<String, dynamic>> _liveCircles = [];

  @override
  void initState() {
    super.initState();
    _loadAllLive();
  }

  Future<void> _loadAllLive() async {
    setState(() => _isLoading = true);
    final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;

    // 1. القنوات الرسمية (قناة القرآن الكريم والسنة النبوية)
    final List<Map<String, dynamic>> tvList = [];
    try {
      final tvRes = await _apiClient.getLiveTvChannels();
      if (tvRes.statusCode == 200 && tvRes.data != null && tvRes.data['data'] is List) {
        for (final raw in tvRes.data['data']) {
          final ch = Map<String, dynamic>.from(raw as Map);
          if (ch['enabled'] == false) continue;
          String ytId = (ch['youtube_id'] ?? '').toString().trim();
          final handle = (ch['channel_handle'] ?? '').toString().trim();
          if (ytId.isEmpty && handle.isNotEmpty) {
            ytId = await _apiClient.resolveYouTubeLiveIdFromHandle(handle) ?? '';
          }
          if (ytId.isEmpty && handle.isEmpty) continue;
          tvList.add({
            'name': ch['name']?.toString() ?? 'بث الحرمين المباشر',
            'subtitle': ch['subtitle']?.toString() ?? 'بث مباشر 24 ساعة',
            'caption': ch['caption']?.toString() ?? 'البث المباشر الرسمي من المملكة العربية السعودية',
            'youtubeId': ytId,
            'handle': handle,
            'thumbnail': ytId.isNotEmpty ? 'https://img.youtube.com/vi/$ytId/hqdefault.jpg' : '',
          });
        }
      }
    } catch (_) {}

    if (tvList.isEmpty) {
      final defaults = [
        {
          'handle': '@SaudiQuranTv',
          'name': 'قناة القرآن الكريم السعودية 🕋',
          'subtitle': 'بث مباشر 24/7 • المسجد الحرام',
          'caption': 'البث المباشر الرسمي لقناة القرآن الكريم من المسجد الحرام بمكة المكرمة',
        },
        {
          'handle': '@SaudiSunnahTv',
          'name': 'قناة السنة النبوية السعودية 🕌',
          'subtitle': 'بث مباشر 24/7 • المسجد النبوي',
          'caption': 'البث المباشر الرسمي لقناة السنة النبوية من المسجد النبوي بالمدينة المنورة',
        },
      ];
      for (final d in defaults) {
        final ytId = await _apiClient.resolveYouTubeLiveIdFromHandle(d['handle']!) ?? '';
        tvList.add({
          'name': d['name'],
          'subtitle': d['subtitle'],
          'caption': d['caption'],
          'youtubeId': ytId,
          'handle': d['handle'],
          'thumbnail': ytId.isNotEmpty ? 'https://img.youtube.com/vi/$ytId/hqdefault.jpg' : '',
        });
      }
    }

    // 2. الحلقات المباشرة الجارية الآن من السيرفر ومن الجلسات النشطة
    final List<Map<String, dynamic>> circles = [];
    final Set<String> seenRooms = {};

    for (final stream in LiveStreamsService.instance.activeStreams) {
      if (stream.gender == 'women' && currentUser?.isFemale != true) continue;
      seenRooms.add(stream.roomId);
      circles.add({
        'roomId': stream.roomId,
        'title': stream.title,
        'sheikhName': stream.sheikhName,
        'category': '${stream.sectionName} (${stream.subSectionName})',
        'viewers': stream.viewerCount,
        'isWomenOnly': stream.gender == 'women',
      });
    }

    try {
      final reviewCatIds = <int>{
        ...CategoryMapping.thirtyJuzParts.map((e) => e.categoryId),
        ...CategoryMapping.famiBishawqParts.map((e) => e.categoryId),
      };
      final clsRes = await _apiClient.getClasses();
      if (clsRes.statusCode == 200 && clsRes.data != null) {
        final List items = clsRes.data['data'] ?? [];
        for (final cls in items) {
          final clsMap = Map<String, dynamic>.from(cls as Map);
          final isOngoing = clsMap['is_ongoing'] == true || clsMap['status'] == 'ongoing';
          final isPrivate = clsMap['is_private'] == true;
          final catId = int.tryParse('${clsMap['category_id'] ?? clsMap['category']?['id'] ?? ''}');
          if (!isOngoing || isPrivate) continue;
          if (catId != null && reviewCatIds.contains(catId)) continue;
          if (!AgeStageHelper.canUserViewClass(clsMap, currentUser)) continue;
          final classId = clsMap['id'] is int ? clsMap['id'] as int : int.tryParse('${clsMap['id']}');
          if (classId == null) continue;
          final rId = 'room_srv_$classId';
          if (seenRooms.contains(rId)) continue;
          seenRooms.add(rId);

          final sheikhObj = clsMap['sheikh'] ?? clsMap['creator']?['user'] ?? clsMap['creator'];
          final rawName = sheikhObj?['name']?.toString() ?? '';
          final sheikhName = (rawName.isNotEmpty && !rawName.contains('???')) ? rawName : 'الشيخ المقرئ';
          final catName = clsMap['category']?['name']?.toString() ?? 'حلقة قرآنية';
          final studentsCount = int.tryParse('${clsMap['students_count'] ?? 1}') ?? 1;
          circles.add({
            'classRoomId': classId,
            'roomId': rId,
            'title': clsMap['name']?.toString() ?? 'حلقة قرآنية مباشرة',
            'sheikhName': sheikhName,
            'category': catName,
            'viewers': studentsCount,
            'isWomenOnly': AgeStageHelper.isWomenOnlyClass(clsMap),
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تعذر جلب الحلقات المباشرة', e);
      }
    }

    if (mounted) {
      setState(() {
        _tvChannels = tvList;
        _liveCircles = circles;
        _isLoading = false;
      });
    }
  }

  Future<void> _openTvPlayer(Map<String, dynamic> channel) async {
    final ytId = channel['youtubeId']?.toString() ?? '';
    if (ytId.isEmpty) {
      final handle = channel['handle']?.toString() ?? '';
      if (handle.isEmpty) return;
      final uri = Uri.parse('https://www.youtube.com/$handle/live');
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenLiveTvPlayer(
          title: channel['name']?.toString() ?? 'بث مباشر',
          youtubeId: ytId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF00875A),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.live_tv_rounded, color: Colors.white, size: 22),
            SizedBox(width: 8),
            Text(
              'البث المباشر',
              style: TextStyle(
                fontFamily: 'Dubai',
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: Colors.white,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadAllLive,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
          : RefreshIndicator(
              color: const Color(0xFF00875A),
              onRefresh: _loadAllLive,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  const Text(
                    'القنوات السعودية الرسمية (بث حي 24 ساعة)',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E2822),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_tvChannels.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'تعذر تحميل بث القنوات السعودية حالياً — اسحب للتحديث.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'Dubai', color: Colors.grey),
                      ),
                    )
                  else
                    ..._tvChannels.map((ch) => Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                                    child: Image.network(
                                      ch['thumbnail']?.toString() ?? '',
                                      height: 160,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        height: 160,
                                        width: double.infinity,
                                        color: const Color(0xFF00875A).withValues(alpha: 0.12),
                                        child: const Icon(Icons.tv_rounded, size: 48, color: Color(0xFF00875A)),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 10,
                                    right: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        'مباشر 24/7',
                                        style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ch['name']?.toString() ?? '',
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        color: Color(0xFF1E2822),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ch['subtitle']?.toString() ?? '',
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 12.5,
                                        color: Color(0xFF00875A),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.redAccent,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          padding: const EdgeInsets.symmetric(vertical: 10),
                                        ),
                                        onPressed: () => _openTvPlayer(ch),
                                        icon: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                                        label: const Text(
                                          'مشاهدة البث المباشر',
                                          style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )),

                  const SizedBox(height: 18),
                  const Text(
                    'الحلقات المباشرة الجارية الآن 🔴',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E2822),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_liveCircles.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.podcasts_rounded, size: 40, color: Colors.grey),
                          SizedBox(height: 8),
                          Text(
                            'لا توجد حلقات تبث مباشرة في هذه اللحظة.',
                            style: TextStyle(fontFamily: 'Dubai', color: Colors.black54, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  else
                    ..._liveCircles.map((c) => Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF00875A).withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.sensors_rounded, color: Colors.redAccent),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c['title']?.toString() ?? '',
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    Text(
                                      '${c['sheikhName']} • ${c['category']}',
                                      style: TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 12,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                    Text(
                                      '${c['viewers']} مشترك الآن',
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 11,
                                        color: Color(0xFF00875A),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00875A),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () {
                                  final authUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
                                  final canLead = authUser != null &&
                                      (authUser.role == UserRole.sheikh ||
                                          authUser.role == UserRole.supervisor ||
                                          authUser.role == UserRole.institution);
                                  final cid = c['classRoomId'] is int
                                      ? c['classRoomId'] as int
                                      : int.tryParse('${c['classRoomId'] ?? ''}');
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => LiveRecitationRoom(
                                        roomId: (c['roomId'] ?? 'room_live').toString(),
                                        circleTitle: (c['title'] ?? 'حلقة قرآنية مباشرة').toString(),
                                        sheikhName: (c['sheikhName'] ?? 'الشيخ المقرئ').toString(),
                                        isSheikh: canLead,
                                        classRoomId: cid,
                                      ),
                                    ),
                                  );
                                },
                                child: const Text(
                                  'دخول البث',
                                  style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
      ),
    );
  }
}

class _FullScreenLiveTvPlayer extends StatefulWidget {
  final String title;
  final String youtubeId;

  const _FullScreenLiveTvPlayer({required this.title, required this.youtubeId});

  @override
  State<_FullScreenLiveTvPlayer> createState() => _FullScreenLiveTvPlayerState();
}

class _FullScreenLiveTvPlayerState extends State<_FullScreenLiveTvPlayer> {
  YoutubePlayerController? _controller;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _controller = YoutubePlayerController(
        initialVideoId: widget.youtubeId,
        flags: const YoutubePlayerFlags(
          autoPlay: true,
          isLive: true,
          mute: false,
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: const Color(0xFF08623C),
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(
            widget.title,
            style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        body: kIsWeb
            ? WebYouTubeEmbed(videoId: widget.youtubeId)
            : Center(
                child: YoutubePlayer(
                  controller: _controller!,
                  showVideoProgressIndicator: false,
                ),
              ),
      ),
    );
  }
}
