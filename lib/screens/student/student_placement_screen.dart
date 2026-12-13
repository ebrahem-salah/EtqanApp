import 'package:flutter/material.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/app_feedback.dart';

class StudentPlacementScreen extends StatefulWidget {
  const StudentPlacementScreen({super.key});

  @override
  State<StudentPlacementScreen> createState() => _StudentPlacementScreenState();
}

class _StudentPlacementScreenState extends State<StudentPlacementScreen> {
  final ApiClient _apiClient = ApiClient();

  int _step = 0; // 0: أسئلة المستوى, 1: قائمة الشيوخ المرشحين
  String _memorizedJuz = 'beginner';
  String _learningGoal = 'memorize';
  String _preferredTime = 'evening';
  int? _selectedInstitutionId;

  bool _isLoading = false;
  bool _isSaving = false;
  List<Map<String, dynamic>> _institutions = [];
  List<Map<String, dynamic>> _matchedSheikhs = [];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    try {
      final res = await _apiClient.getStudentPlacementStatus();
      if (res.statusCode == 200 && res.data?['data'] is Map) {
        final d = res.data['data'] as Map;
        final instList = (d['institutions'] as List?) ?? [];
        if (mounted) {
          setState(() {
            _institutions = instList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
            if (d['memorized_juz'] != null) _memorizedJuz = d['memorized_juz'].toString();
            if (d['learning_goal'] != null) _learningGoal = d['learning_goal'].toString();
            if (d['preferred_time'] != null) _preferredTime = d['preferred_time'].toString();
            if (d['institution'] is Map && d['institution']['id'] != null) {
              _selectedInstitutionId = int.tryParse('${d['institution']['id']}');
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _findMatchingSheikhs() async {
    setState(() => _isLoading = true);
    try {
      final res = await _apiClient.matchSheikhsForStudent(
        memorizedJuz: _memorizedJuz,
        institutionId: _selectedInstitutionId,
      );
      final List raw = (res.data?['data'] as List?) ?? [];
      if (mounted) {
        setState(() {
          _matchedSheikhs = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          _step = 1;
        });
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'ترشيح الشيوخ المناسبين', e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _confirmSheikh(int? sheikhId) async {
    setState(() => _isSaving = true);
    try {
      await _apiClient.selectPrimarySheikh(
        memorizedJuz: _memorizedJuz,
        learningGoal: _learningGoal,
        preferredTime: _preferredTime,
        institutionId: _selectedInstitutionId,
        primarySheikhId: sheikhId,
      );
      if (!mounted) return;
      AppFeedback.showSuccess(context, 'تم تحديد مستواك وتعيين شيخك الأساسي بنجاح');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'حفظ الشيخ الأساسي', e);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF08623C);
    const deepGreen = Color(0xFF103525);
    const warmPaper = Color(0xFFFBFAF5);
    const mintBg = Color(0xFFE9F4ED);
    const inkColor = Color(0xFF182921);
    const mutedColor = Color(0xFF53665C);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: warmPaper,
        appBar: AppBar(
          backgroundColor: deepGreen,
          foregroundColor: Colors.white,
          title: Text(
            _step == 0 ? 'تحديد المستوى والمسار' : 'الشيوخ المناسبون لمستواك',
            style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 17, color: Colors.white),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () {
              if (_step == 1) {
                setState(() => _step = 0);
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
        ),
        body: _step == 0
            ? ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: mintBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFC2D7C9)),
                    ),
                    child: const Text(
                      'أجب عن هذه الأسئلة السريعة لنرشح لك الشيخ والمؤسسة الأنسب لمستواك، فتبدأ مع شيخ ثابت يتابع حفظك بانتظام.',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 13, color: inkColor, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 18),

                  const Text('1. كم تحفظ من القرآن الكريم حالياً؟',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 14.5, fontWeight: FontWeight.bold, color: inkColor)),
                  const SizedBox(height: 8),
                  _buildOptionTile(
                    value: 'beginner',
                    groupValue: _memorizedJuz,
                    title: 'مبتدئ (القاعدة النورانية وتصحيح الحروف)',
                    subtitle: 'لم أبدأ الحفظ بعد أو أحتاج تأسيس القراءة',
                    onTap: () => setState(() => _memorizedJuz = 'beginner'),
                  ),
                  _buildOptionTile(
                    value: '1_5',
                    groupValue: _memorizedJuz,
                    title: 'حافظ من 1 إلى 5 أجزاء',
                    subtitle: 'بداية الحفظ (جزء عمّ وما بعده)',
                    onTap: () => setState(() => _memorizedJuz = '1_5'),
                  ),
                  _buildOptionTile(
                    value: '6_15',
                    groupValue: _memorizedJuz,
                    title: 'حافظ من 6 إلى 15 جزءاً',
                    subtitle: 'مستوى متوسط في الحفظ والمراجعة',
                    onTap: () => setState(() => _memorizedJuz = '6_15'),
                  ),
                  _buildOptionTile(
                    value: '16_plus',
                    groupValue: _memorizedJuz,
                    title: 'أكثر من 15 جزءاً أو خاتم للقرآن',
                    subtitle: 'التثبيت والإتقان والإجازة بالسند',
                    onTap: () => setState(() => _memorizedJuz = '16_plus'),
                  ),
                  const SizedBox(height: 16),

                  const Text('2. ما هدفك الأساسي؟',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 14.5, fontWeight: FontWeight.bold, color: inkColor)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip('memorize', 'حفظ جديد', _learningGoal, (v) => setState(() => _learningGoal = v)),
                      _buildChip('review', 'مراجعة وتثبيت', _learningGoal, (v) => setState(() => _learningGoal = v)),
                      _buildChip('tajweed', 'تصحيح تلاوة وتجويد', _learningGoal, (v) => setState(() => _learningGoal = v)),
                      _buildChip('ijazah', 'إجازة بالسند', _learningGoal, (v) => setState(() => _learningGoal = v)),
                    ],
                  ),
                  const SizedBox(height: 16),

                  const Text('3. الفترة المناسبة لك:',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 14.5, fontWeight: FontWeight.bold, color: inkColor)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip('morning', 'صباحي', _preferredTime, (v) => setState(() => _preferredTime = v)),
                      _buildChip('afternoon', 'بعد العصر', _preferredTime, (v) => setState(() => _preferredTime = v)),
                      _buildChip('evening', 'مسائي', _preferredTime, (v) => setState(() => _preferredTime = v)),
                      _buildChip('flexible', 'مرن (أي وقت)', _preferredTime, (v) => setState(() => _preferredTime = v)),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (_institutions.isNotEmpty) ...[
                    const Text('4. المؤسسة (اختياري):',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 14.5, fontWeight: FontWeight.bold, color: inkColor)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFCCD9D0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int?>(
                          isExpanded: true,
                          value: _selectedInstitutionId,
                          hint: const Text('جميع المؤسسات المعتمدة', style: TextStyle(fontFamily: 'Dubai', fontSize: 13)),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('جميع المؤسسات (الأفضل لمستواك)', style: TextStyle(fontFamily: 'Dubai', fontSize: 13)),
                            ),
                            ..._institutions.map((inst) => DropdownMenuItem<int?>(
                                  value: int.tryParse('${inst['id']}'),
                                  child: Text(inst['name']?.toString() ?? '', style: const TextStyle(fontFamily: 'Dubai', fontSize: 13)),
                                )),
                          ],
                          onChanged: (v) => setState(() => _selectedInstitutionId = v),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                  ],

                  SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryGreen,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _isLoading ? null : _findMatchingSheikhs,
                      child: _isLoading
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Text(
                              'عرض الشيوخ المناسبين لمستواك',
                              style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                    ),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  // Auto assign card
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: mintBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: primaryGreen),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'ترشيح تلقائي سريع',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: deepGreen),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'إذا لم ترد الاختيار بنفسك، سيقوم النظام بتعيين أفضل شيخ متاح لمستواك فوراً.',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: mutedColor),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryGreen,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: _isSaving ? null : () => _confirmSheikh(null),
                          icon: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 18),
                          label: const Text(
                            'رشّح لي تلقائياً وابدأ',
                            style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    'الشيوخ المرشحون (${_matchedSheikhs.length})',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 14.5, fontWeight: FontWeight.bold, color: inkColor),
                  ),
                  const SizedBox(height: 10),

                  if (_matchedSheikhs.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFD6E4DA)),
                      ),
                      child: const Text(
                        'اضغط "رشّح لي تلقائياً وابدأ" ليتم إسنادك لأقرب شيخ متاح عبر مشرف المؤسسة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'Dubai', color: mutedColor),
                      ),
                    )
                  else
                    ..._matchedSheikhs.map((sh) {
                      final shId = int.tryParse('${sh['id']}');
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFD6E4DA)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 26,
                                  backgroundColor: mintBg,
                                  child: const Icon(Icons.person_rounded, color: primaryGreen, size: 28),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sh['name']?.toString() ?? 'الشيخ المقرئ',
                                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold, color: inkColor),
                                      ),
                                      Text(
                                        sh['institution_name']?.toString() ?? 'مؤسسة إتقان الرئيسية',
                                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: primaryGreen),
                                      ),
                                      Text(
                                        sh['specialization']?.toString() ?? '',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: mutedColor),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryGreen,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _isSaving ? null : () => _confirmSheikh(shId),
                              child: const Text(
                                'اختيار هذا الشيخ والبدء',
                                style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }

  Widget _buildOptionTile({
    required String value,
    required String groupValue,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final selected = value == groupValue;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE9F4ED) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFF08623C) : const Color(0xFFCCD9D0),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? const Color(0xFF08623C) : const Color(0xFF53665C),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontFamily: 'Dubai', fontSize: 13.5, fontWeight: FontWeight.bold)),
                  Text(subtitle, style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Color(0xFF53665C))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(String val, String label, String current, ValueChanged<String> onSelected) {
    final selected = val == current;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: selected ? Colors.white : const Color(0xFF182921))),
      selected: selected,
      selectedColor: const Color(0xFF08623C),
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? const Color(0xFF08623C) : const Color(0xFFCCD9D0)),
      onSelected: (_) => onSelected(val),
    );
  }
}
