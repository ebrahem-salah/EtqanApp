import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/student_rating_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../sections/11_certificates/issue_certificate_dialog.dart';

enum JuzStatus { pending, reviewing, mastered }

class QuranProgressMapScreen extends StatefulWidget {
  final int? studentId;
  final String? studentName;

  const QuranProgressMapScreen({
    super.key,
    this.studentId,
    this.studentName,
  });

  @override
  State<QuranProgressMapScreen> createState() => _QuranProgressMapScreenState();
}

class _QuranProgressMapScreenState extends State<QuranProgressMapScreen> {
  static const String _prefsPrefix = 'etqan_juz_progress_v1_';

  final Map<int, JuzStatus> _juzMap = {
    for (int i = 1; i <= 30; i++) i: JuzStatus.pending,
  };
  StudentRatingSummary _rating = StudentRatingSummary.empty;
  bool _isLoading = true;
  int _targetUserId = 0;
  String _targetName = 'الطالب';

  static const List<String> _juzTitles = [
    'آلم (1)', 'سيقول (2)', 'تلك الرسل (3)', 'لن تنالوا (4)', 'والمحصنات (5)',
    'لا يحب الله (6)', 'وإذا سمعوا (7)', 'ولو أننا (8)', 'قال الملأ (9)', 'واعلموا (10)',
    'يعتذرون (11)', 'وما من دابة (12)', 'وما أبرئ (13)', 'ربما (14)', 'سبحان الذي (15)',
    'قال ألم (16)', 'اقترب للناس (17)', 'قد أفلح (18)', 'وقال الذين (19)', 'أمن خلق (20)',
    'اتل ما أوحي (21)', 'ومن يقنت (22)', 'وما لي (23)', 'فمن أظلم (24)', 'إليه يرد (25)',
    'حم (26)', 'قال فما خطبكم (27)', 'قد سمع الله (28)', 'تبارك الذي (29)', 'عمّ (30)',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      _targetUserId = widget.studentId ?? auth.currentUser?.id ?? 0;
      _targetName = widget.studentName ?? auth.currentUser?.name ?? 'الطالب';

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefsPrefix$_targetUserId');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        decoded.forEach((k, v) {
          final idx = int.tryParse(k);
          if (idx != null && idx >= 1 && idx <= 30) {
            if (v == 'mastered') {
              _juzMap[idx] = JuzStatus.mastered;
            } else if (v == 'reviewing') {
              _juzMap[idx] = JuzStatus.reviewing;
            } else {
              _juzMap[idx] = JuzStatus.pending;
            }
          }
        });
      }

      if (_targetUserId > 0) {
        _rating = await StudentRatingService.instance.fetchStudentRating(_targetUserId);
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _saveProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mapToSave = {
        for (final entry in _juzMap.entries) entry.key.toString(): entry.value.name,
      };
      await prefs.setString('$_prefsPrefix$_targetUserId', jsonEncode(mapToSave));
    } catch (_) {}
  }

  void _cycleJuzStatus(int juz) {
    final current = _juzMap[juz] ?? JuzStatus.pending;
    final next = current == JuzStatus.pending
        ? JuzStatus.reviewing
        : (current == JuzStatus.reviewing ? JuzStatus.mastered : JuzStatus.pending);
    setState(() => _juzMap[juz] = next);
    _saveProgress();
  }

  int get _masteredCount => _juzMap.values.where((s) => s == JuzStatus.mastered).length;
  int get _reviewingCount => _juzMap.values.where((s) => s == JuzStatus.reviewing).length;
  int get _pendingCount => 30 - _masteredCount - _reviewingCount;

  List<Map<String, dynamic>> _computeBadges() {
    return [
      {
        'title': 'البداية المباركة',
        'desc': 'إتمام حفظ أول جزء',
        'icon': Icons.auto_awesome_rounded,
        'unlocked': _masteredCount >= 1,
      },
      {
        'title': 'تسميع متقن',
        'desc': 'معدل تقييم 90% فأكثر',
        'icon': Icons.workspace_premium_rounded,
        'unlocked': _rating.evaluatedCount >= 1 && _rating.percentage >= 90,
      },
      {
        'title': 'المواظبة والالتزام',
        'desc': 'نسبة حضور 85%+ في 3 حلقات',
        'icon': Icons.verified_rounded,
        'unlocked': _rating.presentCount >= 3 && _rating.attendanceRate >= 85,
      },
      {
        'title': 'حافظ 5 أجزاء',
        'desc': 'إتقان 5 أجزاء كاملة',
        'icon': Icons.menu_book_rounded,
        'unlocked': _masteredCount >= 5,
      },
      {
        'title': 'نصف القرآن',
        'desc': 'إتقان 15 جزءاً',
        'icon': Icons.military_tech_rounded,
        'unlocked': _masteredCount >= 15,
      },
      {
        'title': 'خاتم القرآن',
        'desc': 'إتقان الـ 30 جزءاً',
        'icon': Icons.emoji_events_rounded,
        'unlocked': _masteredCount == 30,
      },
    ];
  }

  List<String> _smartRevisionSuggestions() {
    final List<String> suggestions = [];
    final reviewingJuz = _juzMap.entries
        .where((e) => e.value == JuzStatus.reviewing)
        .map((e) => 'الجزء ${e.key} (${_juzTitles[e.key - 1]})')
        .toList();
    if (reviewingJuz.isNotEmpty) {
      suggestions.add('أجزاء قيد المراجعة الآن: ${reviewingJuz.take(3).join(' • ')}');
    }

    for (final rec in _rating.records.take(5)) {
      final msg = (rec['message'] ?? '').toString();
      if (msg.contains('خطأ') || msg.contains('تلعثم') || msg.contains('المقرر القادم')) {
        suggestions.add(msg);
      }
    }

    if (suggestions.isEmpty && _masteredCount > 0) {
      final firstMastered = _juzMap.entries.firstWhere((e) => e.value == JuzStatus.mastered).key;
      suggestions.add('مقترح المراجعة الدورية: مراجعة الجزء $firstMastered (${_juzTitles[firstMastered - 1]}) لتثبيت القديم.');
    }
    return suggestions;
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final role = auth.currentUser?.role;
    final canIssueCertificate = role == UserRole.sheikh ||
        role == UserRole.supervisor ||
        role == UserRole.institution;

    final int progressPercent = ((_masteredCount / 30.0) * 100).round();
    final badges = _computeBadges();
    final suggestions = _smartRevisionSuggestions();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          backgroundColor: const Color(0xFF00875A),
          foregroundColor: Colors.white,
          title: Text(
            'خريطة الإنجاز والأوسمة — $_targetName',
            style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16),
          ),
          actions: [
            if (canIssueCertificate)
              IconButton(
                tooltip: 'إصدار شهادة بضغطة زر',
                icon: const Icon(Icons.workspace_premium_outlined),
                onPressed: () async {
                  final res = await IssueCertificateDialog.show(
                    context,
                    studentUserId: _targetUserId > 0 ? _targetUserId : null,
                    studentName: _targetName,
                  );
                  if (res != null && mounted) {
                    AppFeedback.showSuccess(context, 'تم إصدار الشهادة للطالب بنجاح');
                  }
                },
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: true,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
              : RefreshIndicator(
                onRefresh: _loadData,
                color: const Color(0xFF00875A),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // 1. Khatmah Progress Summary Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF08623C), Color(0xFF00875A)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'تقدّم الختمة (30 جزءاً)',
                                style: TextStyle(
                                  fontFamily: 'Dubai',
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$progressPercent% • $_masteredCount / 30',
                                  style: const TextStyle(
                                    fontFamily: 'Dubai',
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: _masteredCount / 30.0,
                              minHeight: 10,
                              backgroundColor: Colors.white24,
                              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFDE047)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _legendChip('متقن ($_masteredCount)', const Color(0xFF4ADE80)),
                              _legendChip('مراجعة ($_reviewingCount)', const Color(0xFFFBBF24)),
                              _legendChip('متبقي ($_pendingCount)', Colors.white70),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 2. 30 Juz Interactive Grid
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'خريطة الأجزاء (اضغط لتحديث الحالة)',
                          style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        Text(
                          'التقييم: ${_rating.percentage}%',
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF00875A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 30,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 5,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 0.95,
                      ),
                      itemBuilder: (context, idx) {
                        final juz = idx + 1;
                        final status = _juzMap[juz] ?? JuzStatus.pending;
                        final Color bg = status == JuzStatus.mastered
                            ? const Color(0xFF00875A)
                            : (status == JuzStatus.reviewing
                                ? const Color(0xFFF59E0B)
                                : Colors.white);
                        final Color fg = status == JuzStatus.pending ? Colors.black87 : Colors.white;
                        return InkWell(
                          onTap: () => _cycleJuzStatus(juz),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: status == JuzStatus.pending
                                    ? Colors.grey.shade300
                                    : Colors.transparent,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '$juz',
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: fg,
                                  ),
                                ),
                                Text(
                                  status == JuzStatus.mastered
                                      ? 'متقن'
                                      : (status == JuzStatus.reviewing ? 'مراجعة' : 'متبقي'),
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontSize: 10,
                                    color: fg.withOpacity(0.9),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 18),

                    // 3. Smart Revision & Error Alerts
                    if (suggestions.isNotEmpty) ...[
                      const Text(
                        'المراجعة الذكية وملاحظات التسميع',
                        style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 8),
                      ...suggestions.map(
                        (s) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.lightbulb_outline_rounded, color: Color(0xFFB45309)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  s,
                                  style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 4. Achievement Badges
                    const Text(
                      'الأوسمة ونقاط التحفيز',
                      style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 8),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: badges.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 2.1,
                      ),
                      itemBuilder: (_, idx) {
                        final b = badges[idx];
                        final bool unlocked = b['unlocked'] == true;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: unlocked ? const Color(0xFFECFDF5) : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: unlocked ? const Color(0xFF00875A) : Colors.grey.shade300,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                b['icon'] as IconData,
                                color: unlocked ? const Color(0xFF00875A) : Colors.grey.shade400,
                                size: 28,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      b['title'].toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Dubai',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5,
                                        color: unlocked ? const Color(0xFF065F46) : Colors.grey.shade600,
                                      ),
                                    ),
                                    Text(
                                      b['desc'].toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 10.5,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
        ),
      ),
    );
  }

  Widget _legendChip(String text, Color dotColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 12),
        ),
      ],
    );
  }
}
