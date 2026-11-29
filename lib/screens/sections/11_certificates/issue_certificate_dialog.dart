import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/app_feedback.dart';

class IssueCertificateDialog extends StatefulWidget {
  final int? studentUserId;
  final String? studentName;
  final int? classId;

  const IssueCertificateDialog({
    super.key,
    this.studentUserId,
    this.studentName,
    this.classId,
  });

  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    int? studentUserId,
    String? studentName,
    int? classId,
  }) {
    return showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (_) => IssueCertificateDialog(
        studentUserId: studentUserId,
        studentName: studentName,
        classId: classId,
      ),
    );
  }

  @override
  State<IssueCertificateDialog> createState() => _IssueCertificateDialogState();
}

class _IssueCertificateDialogState extends State<IssueCertificateDialog> {
  final ApiClient _apiClient = ApiClient();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController(
    text: 'شهادة إتقان وإتمام حفظ مقرر القرآن الكريم',
  );
  final TextEditingController _riwayahCtrl = TextEditingController(
    text: 'برواية حفص عن عاصم — معتمدة من منصة إتقان',
  );
  final TextEditingController _notesCtrl = TextEditingController();
  final TextEditingController _scoreCtrl = TextEditingController(text: '98');

  final List<String> _categories = const [
    'إجازات القرآن',
    'شهادات القرآن',
    'شهادات السنة',
    'القاعدة النورانية',
    'الدورات',
  ];

  final List<String> _quickTitles = const [
    'شهادة إتمام حفظ القرآن الكريم كاملاً',
    'شهادة إتقان ومراجعة الأجزاء المقررة',
    'شهادة إجازة بالسند المتصل',
    'شهادة شكر وتفوق في الحلقة',
    'شهادة اجتياز القاعدة النورانية',
  ];

  final List<String> _grades = const [
    'ممتاز مع مرتبة الشرف',
    'ممتاز مرتفع',
    'ممتاز',
    'جيد جداً',
    'جيد',
  ];

  String _selectedCategory = 'شهادات القرآن';
  String _selectedGrade = 'ممتاز';
  bool _isLoadingStudents = true;
  bool _isSubmitting = false;
  List<Map<String, dynamic>> _students = [];
  int? _selectedStudentUserId;
  int? _selectedClassId;

  @override
  void initState() {
    super.initState();
    _selectedStudentUserId = widget.studentUserId;
    _selectedClassId = widget.classId;
    if (widget.studentUserId == null) {
      _loadStudents();
    } else {
      _isLoadingStudents = false;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _riwayahCtrl.dispose();
    _notesCtrl.dispose();
    _scoreCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStudents({String? query}) async {
    setState(() => _isLoadingStudents = true);
    try {
      final res = await _apiClient.getEligibleCertificateStudents(query: query);
      if (res.statusCode == 200 && res.data != null) {
        final List items = res.data['data'] ?? [];
        if (!mounted) return;
        setState(() {
          _students = items.map((e) => Map<String, dynamic>.from(e)).toList();
          if (_selectedStudentUserId == null && _students.isNotEmpty) {
            _selectedStudentUserId = int.tryParse('${_students.first['id']}');
            _selectedClassId ??= int.tryParse('${_students.first['class_id'] ?? ''}');
          }
        });
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل قائمة الطلاب', e);
      }
    } finally {
      if (mounted) setState(() => _isLoadingStudents = false);
    }
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      AppFeedback.showError(context, 'إصدار الشهادة', 'يرجى كتابة عنوان الشهادة');
      return;
    }
    if (_selectedStudentUserId == null && _searchCtrl.text.trim().isEmpty) {
      AppFeedback.showError(context, 'إصدار الشهادة', 'يرجى اختيار الطالب أو إدخال كود الطالب (ETQ-...)');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final double? parsedScore = double.tryParse(_scoreCtrl.text.trim());
      final res = await _apiClient.issueCertificate({
        if (_selectedStudentUserId != null) 'student_user_id': _selectedStudentUserId,
        if (_selectedStudentUserId == null && _searchCtrl.text.trim().isNotEmpty)
          'follow_code': _searchCtrl.text.trim(),
        if (_selectedClassId != null) 'class_id': _selectedClassId,
        'category_type': _selectedCategory,
        'title': title,
        'riwayah': _riwayahCtrl.text.trim(),
        if (_notesCtrl.text.trim().isNotEmpty) 'description': _notesCtrl.text.trim(),
        'grade': _selectedGrade,
        if (parsedScore != null) 'score': parsedScore,
      });

      final created = res.data?['data'];
      if (mounted) {
        AppFeedback.showSuccess(context, 'تم إصدار الشهادة وتوثيقها وإرسالها للطالب بنجاح');
        Navigator.of(context).pop(
          created is Map ? Map<String, dynamic>.from(created) : <String, dynamic>{},
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        AppFeedback.showError(context, 'إصدار الشهادة', e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        padding: const EdgeInsets.all(18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.workspace_premium_rounded, color: Color(0xFFD4AF37), size: 26),
                      SizedBox(width: 8),
                      Text(
                        'منح وإصدار شهادة لطالب',
                        style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ],
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const Divider(),

              // 1. Target Student
              if (widget.studentUserId != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF00875A).withOpacity(0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.school_outlined, color: Color(0xFF00875A)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'الطالب: ${widget.studentName ?? 'طالب #${widget.studentUserId}'} (ETQ-${widget.studentUserId})',
                          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          labelText: 'بحث باسم الطالب أو كود ETQ-... أو رقم الجوال',
                          labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          isDense: true,
                        ),
                        onSubmitted: (v) => _loadStudents(query: v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      style: IconButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white),
                      icon: const Icon(Icons.search_rounded),
                      onPressed: () => _loadStudents(query: _searchCtrl.text),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_isLoadingStudents)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator(color: Color(0xFF00875A))),
                  )
                else if (_students.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: _students.any((s) => int.tryParse('${s['id']}') == _selectedStudentUserId)
                        ? _selectedStudentUserId
                        : int.tryParse('${_students.first['id']}'),
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'اختر الطالب المستحق للشهادة',
                      labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: _students.map((s) {
                      final uid = int.tryParse('${s['id']}') ?? 0;
                      final cls = s['class_name']?.toString();
                      return DropdownMenuItem<int>(
                        value: uid,
                        child: Text(
                          '${s['name']} (${s['follow_code'] ?? 'ETQ-$uid'})${cls != null ? ' • $cls' : ''}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      setState(() {
                        _selectedStudentUserId = val;
                        final match = _students.where((s) => int.tryParse('${s['id']}') == val).firstOrNull;
                        _selectedClassId = int.tryParse('${match?['class_id'] ?? ''}');
                      });
                    },
                  )
                else
                  const Text(
                    'لم يُعثر على طلاب بالبحث؛ يمكنك إدخال كود الطالب مثل ETQ-146 أو الإيميل في خانة البحث أعلاه.',
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.orange),
                  ),
              ],
              const SizedBox(height: 12),

              // 2. Category
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                decoration: InputDecoration(
                  labelText: 'تصنيف الشهادة / الإجازة',
                  labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: _categories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontFamily: 'Dubai'))))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedCategory = v);
                },
              ),
              const SizedBox(height: 10),

              // Quick templates
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _quickTitles.map((t) {
                  return ActionChip(
                    label: Text(t, style: const TextStyle(fontFamily: 'Dubai', fontSize: 10.5)),
                    backgroundColor: const Color(0xFFF2FAF5),
                    onPressed: () => setState(() => _titleCtrl.text = t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),

              // 3. Title
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: 'عنوان الشهادة *',
                  labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 10),

              // 4. Riwayah / Course details
              TextField(
                controller: _riwayahCtrl,
                decoration: InputDecoration(
                  labelText: 'الرواية / المنهج المعتمد',
                  labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 10),

              // 5. Grade & Score
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      value: _selectedGrade,
                      decoration: InputDecoration(
                        labelText: 'التقدير',
                        labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: _grades
                          .map((g) => DropdownMenuItem(value: g, child: Text(g, style: const TextStyle(fontFamily: 'Dubai', fontSize: 12))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedGrade = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _scoreCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'النسبة %',
                        labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'ملاحظات أو توصية من الشيخ/المشرف (اختياري)',
                  labelStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 16),

              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00875A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isSubmitting ? null : _submit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.verified_rounded),
                  label: Text(
                    _isSubmitting ? 'جاري التوثيق والإصدار...' : 'اعتماد وإصدار الشهادة الآن',
                    style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
