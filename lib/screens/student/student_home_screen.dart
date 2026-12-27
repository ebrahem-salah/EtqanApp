import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/secure_token_storage.dart';
import '../../core/constants/app_assets.dart';
import '../../core/constants/app_config.dart';
import '../../core/constants/country_codes.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../../models/user_model.dart';
import '../home/reels_home_screen.dart';
import '../chapters/chapters_screen.dart';
import '../sheikhs/sheikhs_screen.dart';
import '../my_chapters/my_chapters_screen.dart';
import '../chapters/add_chapter_dialog.dart';
import '../call/live_recitation_room.dart';
import '../competitions/competitions_screen.dart';
import '../library/library_screen.dart';
import '../radios/quran_radios_screen.dart';
import '../quran_tools/khatmah_azkar_screen.dart';
import '../quran_tools/quran_progress_map_screen.dart';
import '../quran_tools/quran_muhaffiz_screen.dart';
import '../sheikh_dashboard/sheikh_dashboard_screen.dart';
import 'my_videos_screen.dart';
import '../profile/edit_profile_screen.dart';
import '../auth/login_screen.dart';
import '../chat/chat_conversation_screen.dart';
import '../chat/direct_chats_list_screen.dart';
import '../supervisors/supervisors_screen.dart';
import '../volunteer/volunteer_screen.dart';
import '../appreciations/appreciations_screen.dart';
import '../billing/subscription_screen.dart';
import '../billing/support_etqan_screen.dart';
import '../support/support_screen.dart';
import 'student_record_screen.dart';
import '../parent/parent_children_screen.dart';
import '../institution/institution_dashboard_screen.dart';
import '../sections/11_certificates/certificates_hub_screen.dart';
import '../notifications/notifications_screen.dart';
import '../sections/sections_hub_screen.dart';
import '../sections/dialogs/create_section_session_dialog.dart';
import '../../core/services/reels_preload_manager.dart';
import '../../core/services/parent_children_service.dart';
import '../../core/services/student_rating_service.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';

class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  int _selectedTabIndex = 0;
  int _tabRefreshTick = 0;
  int _unreadChatsCount = 0;
  Timer? _unreadTimer;

  bool _genderAgePromptShown = false;

  @override
  void initState() {
    super.initState();
    _loadUnreadChatsCount();
    _unreadTimer = Timer.periodic(const Duration(seconds: 25), (_) => _loadUnreadChatsCount());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkParentAlerts();
      _checkMandatoryGenderAndAge();
    });
  }

  @override
  void dispose() {
    _unreadTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadUnreadChatsCount() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isAuthenticated) return;
    try {
      final res = await ApiClient().getDirectChatThreads();
      if (res.statusCode == 200 && res.data?['data'] is List && mounted) {
        int total = 0;
        for (final t in (res.data['data'] as List)) {
          if (t is Map) {
            total += int.tryParse('${t['unread_count'] ?? 0}') ?? 0;
          }
        }
        setState(() => _unreadChatsCount = total);
      }
    } catch (_) {}
  }

  Future<void> _checkMandatoryGenderAndAge() async {
    if (!mounted || _genderAgePromptShown) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    if (user == null || user.role == UserRole.institution) return;
    if (user.hasGender && user.hasAge) return;

    _genderAgePromptShown = true;
    String? chosenGender = user.gender;
    final ageCtrl = TextEditingController(text: user.age != null ? '${user.age}' : '');
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: StatefulBuilder(
          builder: (ctx, setDlg) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text(
                'استكمال بيانات الحساب',
                textAlign: TextAlign.right,
                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'لضمان خصوصية حلقات النساء والتحقق من السن في المسابقات، يرجى تحديد البيانات التالية لمرة واحدة:',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 12.5, color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 14),
                    if (!user.hasGender) ...[
                      const Text(
                        'النوع * (يُقفل على الحساب ولا يتغير لاحقاً)',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => setDlg(() => chosenGender = 'male'),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: chosenGender == 'male' ? const Color(0xFFE8F5E9) : const Color(0xFFF8F9FA),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: chosenGender == 'male' ? const Color(0xFF00875A) : Colors.grey.shade300,
                                    width: chosenGender == 'male' ? 1.8 : 1,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.man_rounded, color: Color(0xFF00875A)),
                                    SizedBox(width: 4),
                                    Text('ذكر', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              onTap: () => setDlg(() => chosenGender = 'female'),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: chosenGender == 'female' ? const Color(0xFFF3E5F5) : const Color(0xFFF8F9FA),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: chosenGender == 'female' ? const Color(0xFF8E24AA) : Colors.grey.shade300,
                                    width: chosenGender == 'female' ? 1.8 : 1,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.woman_rounded, color: Color(0xFF8E24AA)),
                                    SizedBox(width: 4),
                                    Text('أنثى', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (!user.hasAge) ...[
                      const Text(
                        'السن (بالسنوات) * للمسابقات',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.right,
                        decoration: InputDecoration(
                          hintText: 'مثال: 18',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          isDense: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00875A),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                            if (!user.hasGender && chosenGender == null) {
                              AppFeedback.showError(context, 'البيانات المطلوبة', 'يرجى اختيار النوع (ذكر أو أنثى)');
                              return;
                            }
                            int? finalAge = user.age;
                            if (!user.hasAge) {
                              finalAge = int.tryParse(ageCtrl.text.trim());
                              if (finalAge == null || finalAge < 4 || finalAge > 100) {
                                AppFeedback.showError(context, 'البيانات المطلوبة', 'يرجى إدخال سن صحيح من 4 إلى 100 سنة');
                                return;
                              }
                            }
                            setDlg(() => saving = true);
                            final ok = await auth.completeRequiredGenderAndAge(
                              gender: user.hasGender ? null : chosenGender,
                              age: finalAge,
                            );
                            if (ok && ctx.mounted) {
                              Navigator.of(ctx).pop();
                            } else {
                              setDlg(() => saving = false);
                              if (mounted) {
                                AppFeedback.showError(context, 'حفظ البيانات', auth.errorMessage ?? 'تعذر الحفظ');
                              }
                            }
                          },
                    child: Text(
                      saving ? 'جاري الحفظ...' : 'حفظ وتأكيد 🔒',
                      style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    ageCtrl.dispose();
  }

  Future<void> _checkParentAlerts() async {
    if (!mounted) return;
    final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (user == null || user.role != UserRole.parent) return;
    try {
      final children = await ParentChildrenService.instance.getChildren(user.id);
      for (final child in children) {
        final summary = await StudentRatingService.instance.fetchStudentRating(child.studentId);
        await ParentChildrenService.instance.checkAndNotifyNewAlert(
          parentUserId: user.id,
          child: child,
          summary: summary,
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final lang = Provider.of<LanguageProvider>(context);
    final bool isParent = auth.currentUser?.role == UserRole.parent;
    final bool isInstitution = auth.currentUser?.role == UserRole.institution;
    final bool isChild = auth.currentUser?.isChild == true;
    final bool isPending = auth.currentUser?.isPendingApproval == true;
    final canCreateCircle = !isPending &&
        (auth.currentUser?.role == UserRole.sheikh ||
            auth.currentUser?.role == UserRole.supervisor ||
            isInstitution);

    final List<Widget> screens = [
      ReelsHomeScreen(isActive: _selectedTabIndex == 0),
      ChaptersScreen(refreshTick: _tabRefreshTick),
      if (!isChild) const DirectChatsListScreen(),
      isParent
          ? const ParentChildrenScreen()
          : (isInstitution
              ? const InstitutionDashboardScreen()
              : MyChaptersScreen(refreshTick: _tabRefreshTick)),
      const _MoreScreenPlaceholder(),
    ];

    final int safeIndex = _selectedTabIndex.clamp(0, screens.length - 1);

    return Scaffold(
      body: IndexedStack(
        index: safeIndex,
        children: screens,
      ),
      floatingActionButton: (canCreateCircle && safeIndex != 0)
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: Text(
                lang.tr('إضافة حلقة', 'Add Circle'),
                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
              ),
              onPressed: () async {
                await AddChapterDialog.show(context);
                if (mounted) {
                  setState(() => _tabRefreshTick++);
                }
              },
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIndex,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: Colors.grey.shade500,
        backgroundColor: Colors.white,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        unselectedLabelStyle: const TextStyle(fontSize: 11),
        onTap: (index) {
          if (index != 0) {
            ReelsPreloadManager.instance.pauseAll();
          }
          setState(() {
            _selectedTabIndex = index;
            if (index == 1 || index == 3) {
              _tabRefreshTick++;
            }
          });
        },
        items: [
          BottomNavigationBarItem(
            icon: SvgPicture.asset(AppAssets.home, width: 22, height: 22, colorFilter: ColorFilter.mode(Colors.grey.shade500, BlendMode.srcIn)),
            activeIcon: SvgPicture.asset(AppAssets.home, width: 22, height: 22, colorFilter: const ColorFilter.mode(AppColors.primary, BlendMode.srcIn)),
            label: lang.tr('الرئيسية', 'Home'),
          ),
          BottomNavigationBarItem(
            icon: SvgPicture.asset(AppAssets.chapters, width: 22, height: 22, colorFilter: ColorFilter.mode(Colors.grey.shade500, BlendMode.srcIn)),
            activeIcon: SvgPicture.asset(AppAssets.chapters, width: 22, height: 22, colorFilter: const ColorFilter.mode(AppColors.primary, BlendMode.srcIn)),
            label: isChild ? lang.tr('حلقات الأطفال', 'Kids Circles') : lang.tr('الأقسام والحلقات', 'Circles'),
          ),
          if (!isChild)
            BottomNavigationBarItem(
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(Icons.chat_bubble_outline_rounded, size: 22, color: Colors.grey.shade500),
                  if (_unreadChatsCount > 0)
                    Positioned(
                      top: -5,
                      left: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                        ),
                        child: Text(
                          _unreadChatsCount > 99 ? '99+' : '$_unreadChatsCount',
                          style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
              activeIcon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.chat_bubble_rounded, size: 22, color: AppColors.primary),
                  if (_unreadChatsCount > 0)
                    Positioned(
                      top: -5,
                      left: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                        ),
                        child: Text(
                          _unreadChatsCount > 99 ? '99+' : '$_unreadChatsCount',
                          style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
              label: lang.tr('المحادثات', 'Chats'),
            ),
          BottomNavigationBarItem(
            icon: SvgPicture.asset(AppAssets.myChapters, width: 22, height: 22, colorFilter: ColorFilter.mode(Colors.grey.shade500, BlendMode.srcIn)),
            activeIcon: SvgPicture.asset(AppAssets.myChapters, width: 22, height: 22, colorFilter: const ColorFilter.mode(AppColors.primary, BlendMode.srcIn)),
            label: isParent
                ? lang.tr('أبنائي', 'Children')
                : (isInstitution ? lang.tr('المؤسسة', 'Institution') : lang.tr('حلقاتي', 'My Circles')),
          ),
          BottomNavigationBarItem(
            icon: SvgPicture.asset(AppAssets.more, width: 22, height: 22, colorFilter: ColorFilter.mode(Colors.grey.shade500, BlendMode.srcIn)),
            activeIcon: SvgPicture.asset(AppAssets.more, width: 22, height: 22, colorFilter: const ColorFilter.mode(AppColors.primary, BlendMode.srcIn)),
            label: lang.tr('حسابي', 'Account'),
          ),
        ],
      ),
    );
  }
}

class _MoreScreenPlaceholder extends StatelessWidget {
  const _MoreScreenPlaceholder();

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final user = auth.currentUser;
    final bool userIsChild = user?.isChild == true;
    final lang = Provider.of<LanguageProvider>(context);
    final userName = (user != null && user.name.isNotEmpty) ? user.name : lang.tr('مستخدم إتقان', 'Etqan User');
    final userPhone = (user?.phone != null && user!.phone!.isNotEmpty)
        ? user.phone!
        : (user == null ? lang.tr('وضع التصفح كزائر', 'Guest mode') : '');

    return Directionality(
      textDirection: lang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
      backgroundColor: const Color(0xFFFCFBE8), // الخلفية الكريمية الرسمية من الصورة 4
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Top Bar: Notification Bell & "المزيد" Title
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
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
                    Text(
                      lang.tr('حسابي', 'My Account'),
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF191919),
                      ),
                    ),
                  ],
                ),
              ),

              // Return to Parent Mode banner (when parent switched to child account)
              FutureBuilder<String?>(
                future: SecureTokenStorage.getSecret('parent_backup_token'),
                builder: (ctx, snap) {
                  final backupToken = snap.data;
                  if (backupToken == null || backupToken.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        await SecureTokenStorage.saveToken(backupToken);
                        await SecureTokenStorage.deleteSecret('parent_backup_token');
                        if (!context.mounted) return;
                        await Provider.of<AuthProvider>(context, listen: false).loginWithBiometricToken(backupToken);
                        if (!context.mounted) return;
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const StudentHomeScreen()),
                          (route) => false,
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF103525),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.swap_horiz_rounded, color: Colors.white),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'العودة إلى حساب ولي الأمر 👨‍👧‍👦',
                                style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                              ),
                            ),
                            Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 15),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

              // Modern Profile Identity Card
              if (user?.isPendingApproval == true)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.amber.shade400),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.hourglass_top_rounded, color: Color(0xFFB45309)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          lang.tr(
                            'حسابك قيد المراجعة — يمكنك التصفح كزائر الآن، وستتفعّل صلاحيات العمل فور موافقة الإدارة.',
                            'Account pending approval — browsing in visitor mode until admin approval.',
                          ),
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF78350F)),
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFD6E4DA)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF103525).withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                            );
                          },
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 76,
                                height: 76,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE9F4ED),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: const Color(0xFF08623C), width: 2),
                                ),
                                child: ClipOval(
                                  child: (user?.avatar != null &&
                                          user!.avatar!.trim().isNotEmpty &&
                                          user.avatar!.startsWith('http'))
                                      ? Image.network(
                                          user.avatar!,
                                          width: 76,
                                          height: 76,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const Center(
                                            child: Icon(Icons.person, size: 42, color: Color(0xFF08623C)),
                                          ),
                                        )
                                      : const Center(
                                          child: Icon(Icons.person, size: 42, color: Color(0xFF08623C)),
                                        ),
                                ),
                              ),
                              Positioned(
                                bottom: -2,
                                left: -2,
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF08623C),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
                                  ),
                                  child: const Icon(Icons.camera_alt_rounded, size: 13, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF182921),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (user?.email != null && user!.email.isNotEmpty) ? user.email : userPhone,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 12.5,
                                  color: Color(0xFF53665C),
                                ),
                              ),
                              if (user != null && user.role != UserRole.institution && (user.hasGender || user.hasAge)) ...[
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    if (user.hasGender)
                                      lang.tr(user.genderLabel, user.isFemale ? 'Female' : 'Male'),
                                    if (user.hasAge) '${user.age} ${lang.tr('سنة', 'yrs')}',
                                  ].join(' • '),
                                  style: const TextStyle(
                                    fontFamily: 'Dubai',
                                    fontSize: 11.5,
                                    color: Color(0xFF53665C),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: Color(0xFFE7EFE9)),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE9F4ED),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            user?.role == UserRole.admin
                                ? lang.tr('أدمن / مدير المنصة', 'Admin')
                                : (user?.role == UserRole.parent
                                    ? lang.tr(user?.isFemale == true ? 'ولية أمر' : 'ولي أمر', 'Parent')
                                    : (user?.role == UserRole.institution
                                        ? lang.tr('حساب مؤسسة', 'Institution')
                                        : (user?.role == UserRole.sheikh
                                            ? lang.tr(user?.isFemale == true ? 'معلمة / محفّظة' : 'شيخ / محفّظ', 'Sheikh / Teacher')
                                            : (user?.role == UserRole.supervisor
                                                ? lang.tr('مشرف الحلقة', 'Supervisor')
                                                : lang.tr(user?.isFemale == true ? 'طالبة' : 'طالب', 'Student'))))),
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF08623C),
                            ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                            );
                          },
                          child: Text(
                            lang.tr('تعديل الملف الشخصي', 'Edit Profile'),
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF08623C),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // Official Store Subscription Entry (Google Play / App Store — no internal wallet)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFD6E4DA)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE9F4ED),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(Icons.workspace_premium_rounded, color: Color(0xFF08623C), size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                lang.tr('اشتراك إتقان بلس', 'Etqan Plus Subscription'),
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF182921),
                                ),
                              ),
                              Text(
                                lang.tr('عبر Google Play وApp Store فقط', 'Via Google Play & App Store only'),
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Color(0xFF53665C)),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF53665C), size: 20),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // Optional Store-Compliant Tip / Support Development Entry ($5 / $10 / $25 / $50 / $100)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SupportEtqanScreen()),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3FAF5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFB8DFC6)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF00875A),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(Icons.volunteer_activism_rounded, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                lang.tr('ادعم منصة إتقان 💚', 'Support Etqan Platform'),
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF064B2E),
                                ),
                              ),
                              Text(
                                lang.tr(
                                  'مساهمة اختيارية لتطوير المنصة (\$5 - \$100)',
                                  'Optional support via Google Play / App Store',
                                ),
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Color(0xFF3E6A55)),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF08623C), size: 20),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // Support Utility Card
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SupportScreen()),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3EA),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2DEC9)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(Icons.headset_mic_outlined, color: Color(0xFF08623C), size: 21),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                lang.tr('الدعم الفني والمساعدة', 'Technical Support & Help'),
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF182921),
                                ),
                              ),
                              Text(
                                lang.tr('طلبات الدعم، تواصل معنا، والأسئلة الشائعة', 'Support tickets, contact us & FAQs'),
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Color(0xFF53665C)),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF53665C), size: 20),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 18),

              // Group 1: أدوات الحساب
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 4, bottom: 8),
                      child: Text(
                        lang.tr('أدوات الحساب', 'Account Tools'),
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF53665C),
                        ),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFD6E4DA)),
                      ),
                      child: Column(
                        children: [
                          if (user?.role == UserRole.institution) ...[
                            _buildModernProfileRow(
                              title: lang.tr('لوحة إدارة المؤسسة', 'Institution Dashboard'),
                              subtitle: lang.tr('إدارة المشرفين والشيوخ والطلاب', 'Manage supervisors, sheikhs & students'),
                              icon: Icons.apartment_rounded,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const InstitutionDashboardScreen()),
                              ),
                            ),
                            const Divider(height: 1, color: Color(0xFFEBF1EC)),
                          ],
                          if (!userIsChild) ...[
                            _buildModernProfileRow(
                              title: lang.tr('محادثاتي', 'My Chats'),
                              subtitle: lang.tr('الرسائل المباشرة مع الشيوخ والطلاب', 'Direct messages with sheikhs & students'),
                              icon: Icons.chat_bubble_outline_rounded,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const DirectChatsListScreen()),
                              ),
                            ),
                            const Divider(height: 1, color: Color(0xFFEBF1EC)),
                          ],
                          _buildModernProfileRow(
                            title: (user?.role == UserRole.sheikh ||
                                    user?.role == UserRole.supervisor ||
                                    user?.role == UserRole.institution)
                                ? lang.tr('الشهادات والإجازات', 'Certificates & Ijazat')
                                : lang.tr('شهاداتي وإجازاتي', 'My Certificates'),
                            subtitle: lang.tr('إصدار واستعراض الشهادات المعتمدة', 'Issue and view verified certificates'),
                            icon: Icons.workspace_premium_outlined,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const CertificatesHubScreen()),
                            ),
                          ),
                          const Divider(height: 1, color: Color(0xFFEBF1EC)),
                          _buildModernProfileRow(
                            title: lang.tr('سجل الطالب وكود ولي الأمر', 'Student Record & Parent Code'),
                            subtitle: lang.tr('متابعة الحفظ والتقييمات السابقة', 'Track memorization & evaluations'),
                            icon: Icons.assignment_ind_outlined,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const StudentRecordScreen()),
                            ),
                          ),
                          const Divider(height: 1, color: Color(0xFFEBF1EC)),
                          _buildModernProfileRow(
                            title: lang.tr('خريطة الـ 30 جزءاً والأوسمة', '30 Juz Map & Badges'),
                            subtitle: lang.tr('متابعة التقدم نحو الختمة والمراجعة الذكية', 'Track Khatmah progress & smart review'),
                            icon: Icons.map_outlined,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const QuranProgressMapScreen()),
                            ),
                          ),
                          const Divider(height: 1, color: Color(0xFFEBF1EC)),
                          _buildModernProfileRow(
                            title: lang.tr('المُحفّظ بالتكرار (قبل الحلقة)', 'Offline Muhaffiz (Repeat)'),
                            subtitle: lang.tr('سماع وتكرار الآيات وملاحظات التسميع', 'Listen & repeat ayahs offline'),
                            icon: Icons.repeat_one_rounded,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const QuranMuhaffizScreen()),
                            ),
                          ),
                          if (user?.role == UserRole.parent) ...[
                            const Divider(height: 1, color: Color(0xFFEBF1EC)),
                            _buildModernProfileRow(
                              title: lang.tr('متابعة الأبناء والحضور', 'Children & Attendance'),
                              subtitle: lang.tr('عرض تقارير الأبناء وحضور الحلقات', 'View children reports & attendance'),
                              icon: Icons.family_restroom_rounded,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const ParentChildrenScreen()),
                              ),
                            ),
                          ],
                          if (!userIsChild &&
                              (user?.role == UserRole.sheikh ||
                                  user?.role == UserRole.supervisor ||
                                  user?.role == UserRole.institution ||
                                  user?.role == UserRole.admin)) ...[
                            const Divider(height: 1, color: Color(0xFFEBF1EC)),
                            _buildModernProfileRow(
                              title: lang.tr('فيديوهاتي', 'My Videos'),
                              subtitle: lang.tr('تسجيلاتك ومقاطعك المنشورة', 'Your published recordings & clips'),
                              icon: Icons.smart_display_outlined,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const MyVideosScreen()),
                              ),
                            ),
                          ],
                          if (!userIsChild) ...[
                            const Divider(height: 1, color: Color(0xFFEBF1EC)),
                            _buildModernProfileRow(
                              title: lang.tr('مواقيت الأذان والقبلة', 'Prayer Times & Qiblah'),
                              subtitle: lang.tr('مواقيت الصلاة والبوصلة الحية', 'Prayer schedule & live Qiblah compass'),
                              icon: Icons.explore_outlined,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const KhatmahAzkarScreen(initialTab: 2)),
                              ),
                            ),
                            const Divider(height: 1, color: Color(0xFFEBF1EC)),
                            _buildModernProfileRow(
                              title: lang.tr('التطوع والإذاعات', 'Volunteering & Radios'),
                              subtitle: lang.tr('بوابة المتطوعين وإذاعات القرآن', 'Volunteer portal & Quran radios'),
                              icon: Icons.volunteer_activism_outlined,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const VolunteerScreen()),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Group 2: الإعدادات
                    Padding(
                      padding: const EdgeInsets.only(right: 4, bottom: 8),
                      child: Text(
                        lang.tr('الإعدادات', 'Settings'),
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF53665C),
                        ),
                      ),
                    ),
                    _buildLanguageItem(context),
                    const SizedBox(height: 10),
                    _buildNotificationsToggle(context),
                    const SizedBox(height: 10),
                    _buildMenuItem(
                      title: lang.tr('الشروط والأحكام', 'Terms & Conditions'),
                      icon: Icons.verified_user_outlined,
                      onTap: () => _showTermsDialog(context),
                    ),
                    const SizedBox(height: 16),

                    // Sign out
                    _buildLogoutItem(context, auth),
                    const SizedBox(height: 20),

                    Center(
                      child: Text(
                        lang.tr('الإصدار v1.0.17', 'Version v1.0.17'),
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 12.5,
                          color: Colors.grey.shade500,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildModernProfileRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFE9F4ED),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: const Color(0xFF08623C), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF182921),
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 11.5,
                      color: Color(0xFF53665C),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF53665C), size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildCircularAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool hasNotificationDot = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Stack(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE8E8E8)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(icon, color: const Color(0xFF191919), size: 24),
                ),
              ),
              if (hasNotificationDot)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: const BoxDecoration(
                      color: Color(0xFF00875A),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Dubai',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF00875A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem({
    required String title,
    required IconData icon,
    String? leadingText,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEEEEEE), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF08623C), size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF191919),
                ),
              ),
            ),
            if (leadingText != null)
              Text(
                leadingText,
                style: const TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF00875A),
                ),
              ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF53665C), size: 20),
          ],
        ),
      ),
    );
  }

  // لغة التطبيق (AR / EN)
  Widget _buildLanguageItem(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context);
    final isAr = lang.isArabic;

    Widget buildLangOption(String code, String label, bool selected) {
      return InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => lang.setLanguage(code),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE9F4ED) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? const Color(0xFF00875A) : Colors.grey.shade300,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? const Color(0xFF00875A) : Colors.grey.shade400,
                    width: 2,
                  ),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF00875A),
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: selected ? const Color(0xFF08623C) : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.language_rounded, color: Color(0xFF08623C), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              lang.tr('لغة التطبيق', 'App Language'),
              style: const TextStyle(
                fontFamily: 'Dubai',
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Color(0xFF191919),
              ),
            ),
          ),
          buildLangOption('ar', 'AR', isAr),
          const SizedBox(width: 8),
          buildLangOption('en', 'EN', !isAr),
        ],
      ),
    );
  }

  // الاشعارات Switch
  Widget _buildNotificationsToggle(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context);
    return StatefulBuilder(
      builder: (context, setStateLocal) {
        bool isNotificationsOn = true;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFEEEEEE), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.notifications_active_outlined, color: Color(0xFF08623C), size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  lang.tr('الإشعارات', 'Notifications'),
                  style: const TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF191919),
                  ),
                ),
              ),
              Transform.scale(
                scale: 0.85,
                child: Switch(
                  value: isNotificationsOn,
                  activeColor: const Color(0xFF00875A),
                  activeTrackColor: const Color(0xFFC8E6C9),
                  onChanged: (val) {
                    setStateLocal(() {
                      isNotificationsOn = val;
                    });
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // تسجيل الخروج باللون الأحمر من الصورة 1
  Widget _buildLogoutItem(BuildContext context, AuthProvider auth) {
    return GestureDetector(
      onTap: () {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text('تسجيل الخروج', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold), textAlign: TextAlign.right),
            content: const Text('هل أنت متأكد من رغبتك في تسجيل الخروج من تطبيق إتقان؟', style: TextStyle(fontFamily: 'Dubai'), textAlign: TextAlign.right),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await auth.logout();
                  if (!context.mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (_) => const LoginScreen(skipAutoBiometric: true),
                    ),
                    (route) => false,
                  );
                },
                child: const Text('تأكيد الخروج', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
              ),
            ],
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEEEEEE), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.logout_rounded, color: Colors.redAccent, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                Provider.of<LanguageProvider>(context).tr('تسجيل الخروج', 'Sign Out'),
                style: const TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.redAccent,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.redAccent, size: 20),
          ],
        ),
      ),
    );
  }

  String? _detectCountryLabelFromPhone(String? phone) {
    if (phone == null || phone.trim().isEmpty) return null;
    final clean = phone.trim();
    for (final c in CountryCodes.all) {
      if (clean.startsWith(c.dialCode)) {
        return '${c.flag} ${c.nameAr}';
      }
    }
    return null;
  }

  void _showTermsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('الشروط والأحكام وسياسة الخصوصية', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold), textAlign: TextAlign.right),
        content: SingleChildScrollView(
          child: Text(
            'تطبيق إتقان هو منصة إلكترونية لتعليم القرآن الكريم والسنة النبوية.\n\n'
            '1. يلتزم المستخدم بالآداب الإسلامية والأخلاق الفاضلة داخل الحلقات.\n'
            '2. المحتوى الصوتي والمرئي خاضع لرقابة المشرفين المعتمدين لضمان الجودة والإتقان.\n'
            '3. جميع المقارئ والمناهج معتمدة رسمياً وموثقة وفق الروايات المتواترة.\n\n'
            'يمكنك قراءة النسخة الكاملة على: ${AppConfig.host}/privacy.html',
            style: const TextStyle(fontFamily: 'Dubai', fontSize: 13, height: 1.6),
            textAlign: TextAlign.right,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق', style: TextStyle(fontFamily: 'Dubai', color: Color(0xFF00875A))),
          ),
        ],
      ),
    );
  }
}
