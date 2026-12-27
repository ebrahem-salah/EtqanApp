import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/category_mapping.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../call/live_recitation_room.dart';

enum ReviewDivisionMode { thirtyJuz, famiBishawq }

/// شاشة أجزاء المراجعة (30 جزء) وأحزاب "فمي بشوق" (7 أحزاب)
/// بتشغيل/دخول فوري بضغطة واحدة بدون الحاجة لكتابة اسم أو تعبئة نموذج.
class ReviewPartsScreen extends StatefulWidget {
  final ReviewDivisionMode mode;

  const ReviewPartsScreen({
    super.key,
    required this.mode,
  });

  @override
  State<ReviewPartsScreen> createState() => _ReviewPartsScreenState();
}

class _ReviewPartsScreenState extends State<ReviewPartsScreen> {
  final ApiClient _apiClient = ApiClient();
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  int? _launchingCategoryId;
  String _searchQuery = '';
  Map<int, List<Map<String, dynamic>>> _roomsByCategory = {};

  List<ReviewDivisionItem> get _parts => widget.mode == ReviewDivisionMode.thirtyJuz
      ? CategoryMapping.thirtyJuzParts
      : CategoryMapping.famiBishawqParts;

  String get _screenTitle => widget.mode == ReviewDivisionMode.thirtyJuz
      ? 'المراجعة — الثلاثون جزءاً'
      : 'المراجعة — فمي بشوق (7 أجزاء)';

  String get _bannerTitle => widget.mode == ReviewDivisionMode.thirtyJuz
      ? 'مراجعة القرآن الكريم كاملاً (30 جزءاً)'
      : 'تحزيب الصحابة السبعي (فمي بشوق)';

  String get _bannerSubtitle => widget.mode == ReviewDivisionMode.thirtyJuz
      ? 'اضغط على أي جزء للدخول الفوري أو فتح حلقة مراجعة مجانية للجميع (بدون تسجيل أو بث مباشر).'
      : 'قسمة السلف لختم القرآن في 7 أيام • حلقة مجانية للجميع (بدون تسجيل أو بث مباشر).';

  @override
  void initState() {
    super.initState();
    _loadActiveRooms();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadActiveRooms() async {
    setState(() => _isLoading = true);
    final Map<int, List<Map<String, dynamic>>> grouped = {};
    final targetIds = _parts.map((p) => p.categoryId).toSet();

    try {
      final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
      final res = await _apiClient.getClasses(perPage: 100);
      if (res.statusCode == 200 && res.data != null) {
        final List items = res.data['data'] ?? [];
        for (final raw in items) {
          final map = Map<String, dynamic>.from(raw);
          if (map['status'] == 'finished') continue;
          if (!AgeStageHelper.canUserViewClass(map, currentUser)) continue;
          final catId = int.tryParse('${map['category_id'] ?? map['category']?['id'] ?? ''}');
          if (catId != null && targetIds.contains(catId)) {
            grouped.putIfAbsent(catId, () => []).add(map);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل حلقات المراجعة', e);
      }
    }

    if (mounted) {
      setState(() {
        _roomsByCategory = grouped;
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> _sortRooms(List<Map<String, dynamic>> rooms) {
    final isFemale = Provider.of<AuthProvider>(context, listen: false).currentUser?.isFemale == true;
    final copy = List<Map<String, dynamic>>.from(rooms);
    copy.sort((a, b) {
      if (isFemale) {
        final aW = AgeStageHelper.isWomenOnlyClass(a);
        final bW = AgeStageHelper.isWomenOnlyClass(b);
        if (aW != bW) return aW ? -1 : 1;
      }
      final aLive = a['status'] == 'ongoing' || a['is_ongoing'] == true;
      final bLive = b['status'] == 'ongoing' || b['is_ongoing'] == true;
      if (aLive != bLive) return aLive ? -1 : 1;
      return 0;
    });
    return copy;
  }

  Future<List<Map<String, dynamic>>> _fetchPartRoomsLive(int categoryId) async {
    try {
      final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
      final res = await _apiClient.getClasses(categoryId: categoryId, perPage: 30);
      if (res.statusCode == 200 && res.data != null) {
        final List items = res.data['data'] ?? [];
        final list = items
            .map((e) => Map<String, dynamic>.from(e))
            .where((c) => c['status'] != 'finished' && AgeStageHelper.canUserViewClass(c, currentUser))
            .toList();
        return _sortRooms(list);
      }
    } catch (_) {}
    return _sortRooms(_roomsByCategory[categoryId] ?? []);
  }

  bool _ensureSignedIn() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.currentUser != null) return true;
    AppFeedback.showError(context, 'التشغيل الفوري', 'يرجى تسجيل الدخول أولاً للدخول أو بدء الحلقة');
    return false;
  }

  Future<void> _onTapPartInstant(ReviewDivisionItem part) async {
    if (_launchingCategoryId != null || !_ensureSignedIn()) return;
    setState(() => _launchingCategoryId = part.categoryId);

    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final isFemale = auth.currentUser?.isFemale == true;
      final activeRooms = await _fetchPartRoomsLive(part.categoryId);
      if (!mounted) return;

      if (isFemale) {
        // للنساء: أولوية الدخول لغرفة نساء نشطة، وإلا تُنشأ غرفة للنساء فقط تلقائياً
        final womenRooms = activeRooms.where(AgeStageHelper.isWomenOnlyClass).toList();
        if (womenRooms.isNotEmpty) {
          await _enterExistingRoom(part, womenRooms.first);
        } else {
          await _createAndEnterInstantRoom(part, existingCount: activeRooms.length);
        }
      } else {
        final openRooms = activeRooms.where((c) => !AgeStageHelper.isWomenOnlyClass(c)).toList();
        if (openRooms.isNotEmpty) {
          await _enterExistingRoom(part, openRooms.first);
        } else {
          await _createAndEnterInstantRoom(part, existingCount: 0);
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'فتح ${part.title}', e);
      }
    } finally {
      if (mounted) {
        setState(() => _launchingCategoryId = null);
      }
    }
  }

  Future<void> _enterExistingRoom(ReviewDivisionItem part, Map<String, dynamic> cls) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final userRole = user?.role ?? UserRole.student;

    final int? classId = cls['id'] is int ? cls['id'] as int : int.tryParse('${cls['id']}');
    final bool isOwner = cls['is_owner'] == true ||
        (user != null && cls['creator_id']?.toString() == '${user.id}');
    final bool isStaffOrSheikh =
        userRole == UserRole.sheikh ||
        userRole == UserRole.supervisor ||
        userRole == UserRole.institution ||
        userRole == UserRole.admin;

    if (userRole == UserRole.student &&
        !isOwner &&
        classId != null &&
        cls['is_enrolled'] != true) {
      try {
        final joinRes = await _apiClient.joinClass(classId);
        final resData = joinRes.data is Map ? joinRes.data as Map : {};
        if (joinRes.statusCode == 202 || resData['pending_approval'] == true) {
          if (mounted) {
            AppFeedback.showSuccess(
              context,
              (resData['message'] ?? '⏳ تم إرسال طلب الانضمام — في انتظار موافقة المشرف.').toString(),
            );
            _loadActiveRooms();
          }
          return;
        }
      } catch (e) {
        final msg = AppFeedback.formatError(e);
        if (msg.contains('رفض') ||
            msg.contains('rejected') ||
            msg.contains('pending_approval') ||
            msg.contains('موافقة')) {
          if (mounted) {
            AppFeedback.showError(context, 'دخول الحلقة', e);
          }
          return;
        }
        if (!msg.contains('منضم') && !msg.contains('مسجل') && !msg.contains('already')) {
          rethrow;
        }
      }
    }

    if (!mounted) return;
    final sheikhObj = cls['sheikh'] ?? cls['creator']?['user'] ?? cls['creator'];
    final rawSheikhName = sheikhObj?['name']?.toString() ?? '';
    final sheikhName = (rawSheikhName.isNotEmpty && !rawSheikhName.contains('???'))
        ? rawSheikhName
        : 'مشارك في المراجعة';

    final int studentsCount = int.tryParse('${cls['students_count'] ?? 1}') ?? 1;
    final int capacity = int.tryParse('${cls['capacity'] ?? cls['max_students'] ?? 50}') ?? 50;
    final String title = cls['name']?.toString() ?? part.autoCircleTitle;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveRecitationRoom(
          roomId: classId != null ? 'room_srv_$classId' : 'room_cat_${part.categoryId}',
          circleTitle: title,
          isSheikh: isStaffOrSheikh,
          isPeerOrganizer: isOwner,
          autoStartCall: true,
          isRecorded: false,
          classRoomId: classId,
          sheikhName: sheikhName,
          subscribersCount: studentsCount,
          capacity: capacity,
        ),
      ),
    );
    if (mounted) _loadActiveRooms();
  }

  Future<void> _createAndEnterInstantRoom(
    ReviewDivisionItem part, {
    required int existingCount,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final userRole = user?.role ?? UserRole.student;
    final bool isStaffOrSheikh =
        userRole == UserRole.sheikh ||
        userRole == UserRole.supervisor ||
        userRole == UserRole.institution ||
        userRole == UserRole.admin;
    final String userName = (user != null && user.name.trim().isNotEmpty)
        ? user.name.trim()
        : 'مقرئ إتقان';

    final String roomTitle = existingCount == 0
        ? part.autoCircleTitle
        : '${part.autoCircleTitle} • غرفة ${existingCount + 1}';

    final res = await _apiClient.createClass(
      name: roomTitle,
      categoryId: part.categoryId,
      startTime: DateTime.now().subtract(const Duration(seconds: 15)).toIso8601String(),
      status: 'ongoing',
      maxStudents: 50,
      type: 'free',
      price: 0.0,
      isPrivate: false,
      allowRecording: false,
      gender: user?.isFemale == true ? 'women' : 'men',
    );

    final data = res.data?['data'];
    final int? createdClassId = data is Map && data['id'] != null
        ? (data['id'] is int ? data['id'] as int : int.tryParse('${data['id']}'))
        : null;

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveRecitationRoom(
          roomId: createdClassId != null
              ? 'room_srv_$createdClassId'
              : 'room_cat_${part.categoryId}_${DateTime.now().millisecondsSinceEpoch}',
          circleTitle: roomTitle,
          isSheikh: isStaffOrSheikh,
          isPeerOrganizer: true,
          autoStartCall: true,
          isRecorded: false,
          classRoomId: createdClassId,
          sheikhName: userName,
          subscribersCount: 1,
          capacity: 50,
        ),
      ),
    );
    if (mounted) _loadActiveRooms();
  }

  Future<void> _showPartRoomsSheet(ReviewDivisionItem part) async {
    if (!_ensureSignedIn()) return;
    final rooms = await _fetchPartRoomsLive(part.categoryId);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFF00875A).withOpacity(0.12),
                    child: Text(
                      part.badge,
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF00875A),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          part.title,
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Color(0xFF191919),
                          ),
                        ),
                        Text(
                          part.subtitle,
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
              const SizedBox(height: 14),
              if (rooms.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'لا توجد غرف مفتوحة حالياً في ${part.title}. يمكنك تشغيل غرفة الآن بضغطة واحدة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: rooms.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final r = rooms[idx];
                      final creatorObj = r['sheikh'] ?? r['creator']?['user'] ?? r['creator'];
                      final creatorName = creatorObj?['name']?.toString() ?? 'مشارك';
                      final studentsCount = r['students_count'] ?? 1;
                      final capacity = r['capacity'] ?? 50;
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: Color(0xFFD6E6DC)),
                        ),
                        tileColor: const Color(0xFFE5EFE9),
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFF00875A),
                          child: Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 18),
                        ),
                        title: Text(
                          r['name']?.toString() ?? part.autoCircleTitle,
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          '${AgeStageHelper.isWomenOnlyClass(r) ? "🌸 للنساء فقط • " : ""}$creatorName • المشاركون $studentsCount / $capacity',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 11.5,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        trailing: const Text(
                          'دخول',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF00875A),
                          ),
                        ),
                        onTap: () async {
                          Navigator.pop(ctx);
                          setState(() => _launchingCategoryId = part.categoryId);
                          try {
                            await _enterExistingRoom(part, r);
                          } catch (e) {
                            if (mounted) AppFeedback.showError(context, 'دخول الغرفة', e);
                          } finally {
                            if (mounted) setState(() => _launchingCategoryId = null);
                          }
                        },
                      );
                    },
                  ),
                ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00875A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    setState(() => _launchingCategoryId = part.categoryId);
                    try {
                      await _createAndEnterInstantRoom(part, existingCount: rooms.length);
                    } catch (e) {
                      if (mounted) AppFeedback.showError(context, 'فتح غرفة جديدة', e);
                    } finally {
                      if (mounted) setState(() => _launchingCategoryId = null);
                    }
                  },
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: const Text(
                    'فتح غرفة جديدة منفصلة وتشغيلها الآن',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredParts = _parts.where((p) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return p.title.toLowerCase().contains(q) ||
          p.subtitle.toLowerCase().contains(q) ||
          p.badge.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFFBFBF4),
      body: Column(
        children: [
          // Top Cream Header matching Chapters / SectionCirclesScreen style
          Container(
            color: const Color(0xFFFAF7DF),
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 10,
              bottom: 14,
              left: 16,
              right: 16,
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Color(0xFF00875A),
                      size: 18,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    _screenTitle,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF191919),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _loadActiveRooms,
                  icon: const Icon(Icons.refresh_rounded, color: Color(0xFF00875A)),
                  tooltip: 'تحديث الغرف النشطة',
                ),
              ],
            ),
          ),

          // Instant Launch Info Banner
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFA5D6A7)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Color(0xFF00875A),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.flash_on_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _bannerTitle,
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: Color(0xFF00695C),
                        ),
                      ),
                      Text(
                        _bannerSubtitle,
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 11.5,
                          color: Colors.grey.shade800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (widget.mode == ReviewDivisionMode.thirtyJuz)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                decoration: InputDecoration(
                  hintText: 'ابحث برقم الجزء أو اسم السورة (مثال: الثلاثون، عم، البقرة)...',
                  hintStyle: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey.shade500),
                  prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF00875A)),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE0E0CE)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE0E0CE)),
                  ),
                ),
              ),
            ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
                : RefreshIndicator(
                    color: const Color(0xFF00875A),
                    onRefresh: _loadActiveRooms,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                      itemCount: filteredParts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => _buildPartCard(filteredParts[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPartCard(ReviewDivisionItem part) {
    final rooms = _roomsByCategory[part.categoryId] ?? [];
    final bool hasLive = rooms.isNotEmpty;
    final bool isLaunching = _launchingCategoryId == part.categoryId;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasLive ? const Color(0xFF00875A) : const Color(0xFFE4E4D4),
          width: hasLive ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isLaunching ? null : () => _onTapPartInstant(part),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: hasLive
                        ? const Color(0xFF00875A)
                        : const Color(0xFF00875A).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: isLaunching
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: hasLive ? Colors.white : const Color(0xFF00875A),
                            ),
                          )
                        : Text(
                            part.badge,
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: hasLive ? Colors.white : const Color(0xFF00875A),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              part.title,
                              style: const TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF191919),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: hasLive
                                  ? const Color(0xFFE53935).withOpacity(0.12)
                                  : const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              isLaunching
                                  ? 'جاري التشغيل...'
                                  : (hasLive ? '🔴 شغالة (${rooms.length})' : 'تشغيل فوري'),
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: hasLive
                                    ? const Color(0xFFC62828)
                                    : const Color(0xFF00875A),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        part.subtitle,
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  icon: Icon(
                    hasLive ? Icons.meeting_room_outlined : Icons.add_circle_outline_rounded,
                    color: const Color(0xFF00875A),
                  ),
                  tooltip: hasLive ? 'عرض الغرف أو فتح غرفة مستقلة' : 'فتح غرفة مستقلة',
                  onPressed: isLaunching ? null : () => _showPartRoomsSheet(part),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
