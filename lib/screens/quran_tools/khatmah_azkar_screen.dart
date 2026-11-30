import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/app_feedback.dart';

class KhatmahAzkarScreen extends StatefulWidget {
  final int initialTab;
  const KhatmahAzkarScreen({super.key, this.initialTab = 0});

  @override
  State<KhatmahAzkarScreen> createState() => _KhatmahAzkarScreenState();
}

class _KhatmahAzkarScreenState extends State<KhatmahAzkarScreen> with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = ApiClient();
  late TabController _tabController;

  // Server-backed Daily Memorization Plan & Khatmah State
  bool _isLoadingPlan = true;
  bool _isSavingWird = false;
  String _planTitle = 'خطة حفظ ومراجعة القرآن الكريم';
  int _dailyNewPages = 2;
  int _dailyReviewPages = 5;
  int _currentKhatmahPage = 1;
  int _totalPages = 604;
  int _streakDays = 0;
  int _completedDaysTotal = 0;
  bool _isTodayWirdCompleted = false;
  List<Map<String, dynamic>> _recentLogs = [];

  // Tasbeeh State
  int _tasbeehCount = 33;
  int _tasbeehTotal = 132;
  String _selectedZikr = 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ';

  final List<String> _zikrOptions = [
    'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
    'أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ',
    'لاَ إِلَهَ إِلاَّ اللَّهُ وَحْدَهُ لاَ شَرِيكَ لَهُ',
    'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
    'سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلاَ إِلَهَ إِلاَّ اللَّهُ',
  ];

  // Azkar List
  final List<Map<String, dynamic>> _azkar = [
    {
      'title': 'آية الكرسي',
      'text': 'اللَّهُ لاَ إِلَهَ إِلاَّ هُوَ الْحَيُّ الْقَيُّومُ لاَ تَأْخُذُهُ سِنَةٌ وَلاَ نَوْمٌ...',
      'virtue': 'من قرأها حين يصبح أجير من الجن حتى يمسي',
      'targetCount': 1,
      'currentCount': 1,
    },
    {
      'title': 'سيد الاستغفار',
      'text': 'اللَّهُمَّ أَنْتَ رَبِّي لاَ إِلَهَ إِلاَّ أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ...',
      'virtue': 'من قالها موقناً بها حين يمسي ومات من ليلته دخل الجنة',
      'targetCount': 1,
      'currentCount': 1,
    },
    {
      'title': 'التسبيح والتحميد',
      'text': 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ: عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ',
      'virtue': 'تعدل أجوراً عظيمة من العبادة والذكر',
      'targetCount': 3,
      'currentCount': 3,
    },
    {
      'title': 'الصلاة الإبراهيمية',
      'text': 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ...',
      'virtue': 'من صلى عليَّ صلاة صلى الله عليه بها عشراً',
      'targetCount': 10,
      'currentCount': 7,
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _loadStudyPlan();
  }

  Future<void> _loadStudyPlan() async {
    setState(() => _isLoadingPlan = true);
    try {
      final res = await _apiClient.getMyStudyPlan();
      if (res.statusCode == 200 && res.data?['data'] is Map) {
        _applyPlanPayload(Map<String, dynamic>.from(res.data['data'] as Map));
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoadingPlan = false);
  }

  void _applyPlanPayload(Map<String, dynamic> d) {
    _planTitle = (d['title'] ?? _planTitle).toString();
    _dailyNewPages = int.tryParse('${d['daily_new_pages'] ?? _dailyNewPages}') ?? _dailyNewPages;
    _dailyReviewPages = int.tryParse('${d['daily_review_pages'] ?? _dailyReviewPages}') ?? _dailyReviewPages;
    _currentKhatmahPage = int.tryParse('${d['current_page'] ?? _currentKhatmahPage}') ?? _currentKhatmahPage;
    _totalPages = int.tryParse('${d['total_pages'] ?? 604}') ?? 604;
    _streakDays = int.tryParse('${d['streak_days'] ?? 0}') ?? 0;
    _completedDaysTotal = int.tryParse('${d['completed_days_total'] ?? 0}') ?? 0;
    _isTodayWirdCompleted = d['is_today_completed'] == true;
    final List logs = d['recent_logs'] is List ? d['recent_logs'] : [];
    _recentLogs = logs.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _openEditPlanDialog() async {
    final titleCtrl = TextEditingController(text: _planTitle);
    final newCtrl = TextEditingController(text: '$_dailyNewPages');
    final revCtrl = TextEditingController(text: '$_dailyReviewPages');
    final pageCtrl = TextEditingController(text: '$_currentKhatmahPage');
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('تخصيص خطة الحفظ والمراجعة 📖', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'اسم الخطة', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: newCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد صفحات الحفظ اليومي', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: revCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد صفحات المراجعة اليومية', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: pageCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الصفحة الحالية في المصحف (1 - 604)', border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: saving
                  ? null
                  : () async {
                      setDlg(() => saving = true);
                      try {
                        final res = await _apiClient.saveStudyPlan({
                          'title': titleCtrl.text.trim(),
                          'daily_new_pages': int.tryParse(newCtrl.text.trim()) ?? _dailyNewPages,
                          'daily_review_pages': int.tryParse(revCtrl.text.trim()) ?? _dailyReviewPages,
                          'current_page': int.tryParse(pageCtrl.text.trim()) ?? _currentKhatmahPage,
                        });
                        if (res.statusCode == 200 && res.data?['data'] is Map && mounted) {
                          setState(() => _applyPlanPayload(Map<String, dynamic>.from(res.data['data'] as Map)));
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) AppFeedback.showSuccess(context, 'تم تحديث خطتك وحفظها على السيرفر ✅');
                      } catch (e) {
                        setDlg(() => saving = false);
                        if (mounted) AppFeedback.showError(context, 'حفظ الخطة', e);
                      }
                    },
              child: Text(saving ? 'جاري الحفظ...' : 'حفظ الخطة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _completeTodayWird() async {
    if (_isSavingWird) return;
    setState(() => _isSavingWird = true);
    try {
      final res = await _apiClient.logDailyWird({
        'pages_memorized': _dailyNewPages,
        'pages_reviewed': _dailyReviewPages,
      });
      if (res.statusCode == 200 && res.data?['data'] is Map && mounted) {
        setState(() => _applyPlanPayload(Map<String, dynamic>.from(res.data['data'] as Map)));
        AppFeedback.showSuccess(context, '🎉 هنيئاً لك! تم توثيق إنجاز ورد اليوم وإشعار ولي الأمر.');
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'تسجيل ورد اليوم', e);
    } finally {
      if (mounted) setState(() => _isSavingWird = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        title: const Text(
          'الورد اليومي والأذكار والقبلة',
          style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.gold,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.menu_book, size: 20), text: 'ختمة القرآن'),
            Tab(icon: Icon(Icons.fingerprint, size: 20), text: 'الأذكار والسبحة'),
            Tab(icon: Icon(Icons.explore, size: 20), text: 'الصلاة والقبلة'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildKhatmahTab(),
          _buildTasbeehTab(),
          _buildPrayerQiblaTab(),
        ],
      ),
    );
  }

  // 1. TAB: الورد والختمة وخطة الحفظ اليومية (متزامنة مع السيرفر)
  Widget _buildKhatmahTab() {
    final progress = (_currentKhatmahPage / _totalPages).clamp(0.0, 1.0);
    final currentJuz = (_currentKhatmahPage / 20).ceil().clamp(1, 30);
    final endPage = (_currentKhatmahPage + _dailyNewPages - 1).clamp(1, 604);

    if (_isLoadingPlan) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    return RefreshIndicator(
      onRefresh: _loadStudyPlan,
      color: AppColors.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Streaks Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFB78103), Color(0xFFD4AF37)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFB78103).withOpacity(0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 36)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'سلسلة التزام متصلة: $_streakDays يوماً! (الإجمالي: $_completedDaysTotal يوم)',
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF191919),
                          ),
                        ),
                        const Text(
                          'أحب الأعمال إلى الله أدومها وإن قل. واصل وردك اليومي.',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Color(0xFF2C2C2C)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Khatmah Progress Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E0C8)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _planTitle,
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF191919),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _openEditPlanDialog,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('تعديل الخطة', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                      Text(
                        '${(progress * 100).toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 10,
                      backgroundColor: const Color(0xFFE5E5D5),
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'أنت في الجزء $currentJuz من 30',
                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey),
                      ),
                      Text(
                        'صفحة $_currentKhatmahPage من $_totalPages',
                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Today's Wird Target Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _isTodayWirdCompleted ? const Color(0xFFEEF7F1) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _isTodayWirdCompleted ? AppColors.primary : const Color(0xFFE2E0C8),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.today, color: AppColors.primary, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'ورد اليوم المحدد:',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: _isTodayWirdCompleted ? AppColors.primary : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _isTodayWirdCompleted ? 'مكتمل ✓' : 'قيد الإنجاز',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _isTodayWirdCompleted ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'الحفظ الجديد: $_dailyNewPages صفحات (من ص $_currentKhatmahPage إلى ص $endPage)',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
                  ),
                  Text(
                    'ورد المراجعة اليومي: $_dailyReviewPages صفحات من المحفوظ السابق',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isTodayWirdCompleted ? Colors.teal : AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: Icon(_isTodayWirdCompleted ? Icons.check_circle : Icons.done_all, color: Colors.white),
                    label: Text(
                      _isSavingWird
                          ? 'جاري التوثيق...'
                          : (_isTodayWirdCompleted ? 'تم توثيق ورد اليوم بنجاح ✓' : 'تأكيد إتمام ورد اليوم والحفظ'),
                      style: const TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    onPressed: _isSavingWird ? null : _completeTodayWird,
                  ),
                ],
              ),
            ),

            if (_recentLogs.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('آخر أيام الإنجاز المسجلة:', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              ..._recentLogs.take(5).map((log) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.check_circle_rounded, color: AppColors.primary),
                      title: Text(
                        'التاريخ: ${log['log_date']}',
                        style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      subtitle: Text(
                        'حفظ ${log['pages_memorized']} ص • مراجعة ${log['pages_reviewed']} ص',
                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                      ),
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  // 2. TAB: الأذكار والسبحة
  Widget _buildTasbeehTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Smart Tasbeeh Dial
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF00875A), Color(0xFF005F3F)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(color: AppColors.primary.withOpacity(0.3), blurRadius: 14, offset: const Offset(0, 6)),
              ],
            ),
            child: Column(
              children: [
                // Dropdown of Zikr
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedZikr,
                      dropdownColor: const Color(0xFF005F3F),
                      icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.gold),
                      isExpanded: true,
                      style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                      items: _zikrOptions.map((z) {
                        return DropdownMenuItem(value: z, child: Text(z, textAlign: TextAlign.right));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedZikr = val;
                            _tasbeehCount = 0;
                          });
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Tasbeeh Counter Circle Button
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _tasbeehCount++;
                      _tasbeehTotal++;
                    });
                  },
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                      border: Border.all(color: AppColors.gold, width: 4),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$_tasbeehCount',
                            style: const TextStyle(
                              fontSize: 44,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                          const Text(
                            'المس للتسبيح',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Reset & Total Info
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'إجمالي تسبيحات اليوم: $_tasbeehTotal',
                      style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 13),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: AppColors.gold),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('تصفير', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                      onPressed: () {
                        setState(() {
                          _tasbeehCount = 0;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Azkar List Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                'أذكار الصباح والمساء المأثورة:',
                style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
              ),
              Text('4 أذكار', style: TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),

          // Azkar Cards
          ..._azkar.map((zk) {
            final isDone = zk['currentCount'] >= zk['targetCount'];
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: isDone ? AppColors.primary : const Color(0xFFE2E0C8)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        zk['title'] as String,
                        style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primary),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDone ? AppColors.primary : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${zk['currentCount']} / ${zk['targetCount']}',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: isDone ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    zk['text'] as String,
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 13, height: 1.7, color: Color(0xFF333333)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '✨ الفضل: ${zk['virtue']}',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Color(0xFFB78103)),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // 3. TAB: الصلاة والقبلة
  Widget _buildPrayerQiblaTab() {
    final prayers = [
      {'name': 'الفجر', 'time': '04:52 AM', 'passed': true},
      {'name': 'الشروق', 'time': '06:18 AM', 'passed': true},
      {'name': 'الظهر', 'time': '11:45 AM', 'passed': true},
      {'name': 'العصر', 'time': '02:48 PM', 'passed': false, 'next': true},
      {'name': 'المغرب', 'time': '05:04 PM', 'passed': false},
      {'name': 'العشاء', 'time': '06:34 PM', 'passed': false},
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Next Prayer Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF00875A), Color(0xFF004D33)],
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(color: AppColors.primary.withOpacity(0.3), blurRadius: 12),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('الصلاة القادمة:', style: TextStyle(fontFamily: 'Dubai', color: Colors.white70, fontSize: 12)),
                    SizedBox(height: 2),
                    Text('صلاة العصر (02:48 PM)', style: TextStyle(fontFamily: 'Dubai', fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                    SizedBox(height: 4),
                    Text('متبقي: 01 ساعة و24 دقيقة', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: AppColors.gold, fontWeight: FontWeight.bold)),
                  ],
                ),
                const Icon(Icons.mosque, color: Colors.white, size: 48),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Prayer Times Grid
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E0C8)),
            ),
            child: Column(
              children: prayers.map((p) {
                final isNext = p['next'] == true;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: isNext ? const Color(0xFFEEF6F1) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isNext ? Icons.notifications_active : Icons.access_time,
                            size: 18,
                            color: isNext ? AppColors.primary : Colors.grey,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            p['name'] as String,
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontWeight: isNext ? FontWeight.bold : FontWeight.w500,
                              fontSize: 14,
                              color: isNext ? AppColors.primary : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        p['time'] as String,
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: isNext ? AppColors.primary : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),

          // Qibla Compass Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E0C8)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('بوصلة اتجاه القبلة:', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15)),
                    Text('136° جنوب شرق (مكة المكرمة)', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 20),

                // Compass Visual
                Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.gold, width: 3),
                    color: const Color(0xFFFAF9EE),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: const [
                      Positioned(top: 8, child: Text('ش', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey))),
                      Positioned(bottom: 8, child: Text('ج', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey))),
                      Positioned(left: 8, child: Text('غ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey))),
                      Positioned(right: 8, child: Text('ق', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey))),
                      // Kaaba Icon Indicator
                      Positioned(
                        bottom: 24,
                        right: 28,
                        child: Text('🕋', style: TextStyle(fontSize: 28)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'وجه هاتفك باتجاه الكعبة المشرفة بدقة متناهية وفق حساس البوصلة',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
