import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../call/live_recitation_room.dart';
import '../chapters/add_chapter_dialog.dart';
import '../sections/11_certificates/issue_certificate_dialog.dart';
import '../wallet/withdrawals_screen.dart';

class InstitutionDashboardScreen extends StatefulWidget {
  const InstitutionDashboardScreen({super.key});

  @override
  State<InstitutionDashboardScreen> createState() => _InstitutionDashboardScreenState();
}

class _InstitutionDashboardScreenState extends State<InstitutionDashboardScreen>
    with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = ApiClient();
  late final TabController _tabController;

  bool _isLoading = true;
  Map<String, dynamic> _institution = {};
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _supervisors = [];
  List<Map<String, dynamic>> _sheikhs = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _classes = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadDashboard();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    setState(() => _isLoading = true);
    try {
      final res = await _apiClient.getInstitutionDashboard();
      if (res.statusCode == 200 && res.data != null) {
        final data = Map<String, dynamic>.from(res.data['data'] ?? {});
        if (!mounted) return;
        setState(() {
          _institution = Map<String, dynamic>.from(data['institution'] ?? {});
          _stats = Map<String, dynamic>.from(data['stats'] ?? {});
          _supervisors = List<Map<String, dynamic>>.from(
            (data['supervisors'] as List? ?? []).map((e) => Map<String, dynamic>.from(e)),
          );
          _sheikhs = List<Map<String, dynamic>>.from(
            (data['sheikhs'] as List? ?? []).map((e) => Map<String, dynamic>.from(e)),
          );
          _students = List<Map<String, dynamic>>.from(
            (data['students'] as List? ?? []).map((e) => Map<String, dynamic>.from(e)),
          );
          _classes = List<Map<String, dynamic>>.from(
            (data['classes'] as List? ?? []).map((e) => Map<String, dynamic>.from(e)),
          );
        });
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل لوحة المؤسسة', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showCreateSupervisorDialog() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final titleCtrl = TextEditingController(text: 'مشرف الحلقات');
    final passCtrl = TextEditingController(text: 'Etqan@2026');
    final ageCtrl = TextEditingController(text: '32');
    String gender = 'male';
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('إضافة مشرف / مشرفة للمؤسسة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'الاسم *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: gender,
                        decoration: const InputDecoration(labelText: 'النوع *', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'male', child: Text('ذكر')),
                          DropdownMenuItem(value: 'female', child: Text('أنثى')),
                        ],
                        onChanged: (v) => setDlg(() => gender = v ?? 'male'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'السن *', border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'البريد الإلكتروني *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'رقم الجوال (بدون كود الدولة) *', hintText: '0551000020', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'المسمى الوظيفي', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(labelText: 'كلمة المرور *', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white),
              onPressed: submitting
                  ? null
                  : () async {
                      final parsedAge = int.tryParse(ageCtrl.text.trim()) ?? 30;
                      if (nameCtrl.text.trim().isEmpty || emailCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                        AppFeedback.showError(context, 'إضافة مشرف', 'يرجى استكمال الحقول المطلوبة');
                        return;
                      }
                      setDlg(() => submitting = true);
                      try {
                        await _apiClient.createSupervisor({
                          'name': nameCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'country_code': '+966',
                          'gender': gender,
                          'age': parsedAge,
                          'title': titleCtrl.text.trim(),
                          'password': passCtrl.text,
                          'password_confirmation': passCtrl.text,
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          AppFeedback.showSuccess(context, 'تم إضافة المشرف بنجاح');
                          _loadDashboard();
                        }
                      } catch (e) {
                        setDlg(() => submitting = false);
                        if (mounted) AppFeedback.showError(context, 'إضافة مشرف', e);
                      }
                    },
              child: Text(submitting ? 'جاري الحفظ...' : 'حفظ المشرف', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCreateSheikhDialog() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final specCtrl = TextEditingController(text: 'تحفيظ وإقراء القرآن الكريم');
    final passCtrl = TextEditingController(text: 'Etqan@2026');
    final ageCtrl = TextEditingController(text: '30');
    String gender = 'male';
    int? selectedSupId = _supervisors.isNotEmpty
        ? int.tryParse('${_supervisors.first['user_id'] ?? _supervisors.first['id']}')
        : null;
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('إضافة شيخ / معلمة للمؤسسة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'الاسم *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: gender,
                        decoration: const InputDecoration(labelText: 'النوع *', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'male', child: Text('ذكر (شيخ)')),
                          DropdownMenuItem(value: 'female', child: Text('أنثى (معلمة)')),
                        ],
                        onChanged: (v) => setDlg(() => gender = v ?? 'male'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'السن *', border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'البريد الإلكتروني *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'رقم الجوال *', hintText: '0551000021', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                if (_supervisors.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    value: selectedSupId,
                    decoration: const InputDecoration(labelText: 'المشرف المسؤول', border: OutlineInputBorder()),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('بدون تعيين مشرف')),
                      ..._supervisors.map((s) {
                        final id = int.tryParse('${s['user_id'] ?? s['id']}');
                        final name = s['user']?['name']?.toString() ?? 'مشرف #$id';
                        return DropdownMenuItem<int?>(value: id, child: Text(name));
                      }),
                    ],
                    onChanged: (v) => setDlg(() => selectedSupId = v),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: specCtrl,
                  decoration: const InputDecoration(labelText: 'التخصص', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(labelText: 'كلمة المرور *', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white),
              onPressed: submitting
                  ? null
                  : () async {
                      final parsedAge = int.tryParse(ageCtrl.text.trim()) ?? 30;
                      if (nameCtrl.text.trim().isEmpty || emailCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                        AppFeedback.showError(context, 'إضافة شيخ', 'يرجى استكمال الحقول المطلوبة');
                        return;
                      }
                      setDlg(() => submitting = true);
                      try {
                        await _apiClient.createInstitutionSheikh({
                          'name': nameCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'country_code': '+966',
                          'gender': gender,
                          'age': parsedAge,
                          'specialization': specCtrl.text.trim(),
                          'password': passCtrl.text,
                          if (selectedSupId != null) 'supervisor_id': selectedSupId,
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          AppFeedback.showSuccess(context, 'تم إضافة الشيخ وتفعيله بنجاح');
                          _loadDashboard();
                        }
                      } catch (e) {
                        setDlg(() => submitting = false);
                        if (mounted) AppFeedback.showError(context, 'إضافة شيخ', e);
                      }
                    },
              child: Text(submitting ? 'جاري الحفظ...' : 'حفظ الشيخ', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCreateStudentDialog() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passCtrl = TextEditingController(text: 'Etqan@2026');
    final ageCtrl = TextEditingController(text: '16');
    String gender = 'male';
    int? selectedClassId = _classes.isNotEmpty ? int.tryParse('${_classes.first['id']}') : null;
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('إضافة طالب / طالبة للمؤسسة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'الاسم *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: gender,
                        decoration: const InputDecoration(labelText: 'النوع *', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'male', child: Text('ذكر (طالب)')),
                          DropdownMenuItem(value: 'female', child: Text('أنثى (طالبة)')),
                        ],
                        onChanged: (v) => setDlg(() => gender = v ?? 'male'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'السن *', border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'البريد الإلكتروني *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'رقم الجوال *', hintText: '0551000022', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                if (_classes.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    value: selectedClassId,
                    decoration: const InputDecoration(labelText: 'إلحاق بحلقة المؤسسة', border: OutlineInputBorder()),
                    items: _classes.map((c) {
                      final id = int.tryParse('${c['id']}');
                      return DropdownMenuItem<int?>(
                        value: id,
                        child: Text(c['name']?.toString() ?? 'حلقة #$id', overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (v) => setDlg(() => selectedClassId = v),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(labelText: 'كلمة المرور *', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white),
              onPressed: submitting
                  ? null
                  : () async {
                      final parsedAge = int.tryParse(ageCtrl.text.trim()) ?? 16;
                      if (nameCtrl.text.trim().isEmpty || emailCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                        AppFeedback.showError(context, 'إضافة طالب', 'يرجى استكمال الحقول المطلوبة');
                        return;
                      }
                      setDlg(() => submitting = true);
                      try {
                        await _apiClient.createInstitutionStudent({
                          'name': nameCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'country_code': '+966',
                          'gender': gender,
                          'age': parsedAge,
                          'password': passCtrl.text,
                          if (selectedClassId != null) 'class_id': selectedClassId,
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          AppFeedback.showSuccess(context, 'تم إضافة الطالب وإلحاقه بالحلقة بنجاح');
                          _loadDashboard();
                        }
                      } catch (e) {
                        setDlg(() => submitting = false);
                        if (mounted) AppFeedback.showError(context, 'إضافة طالب', e);
                      }
                    },
              child: Text(submitting ? 'جاري الحفظ...' : 'حفظ الطالب', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _assignSupervisorDialog(Map<String, dynamic> sheikh) async {
    if (_supervisors.isEmpty) {
      AppFeedback.showError(context, 'ربط مشرف', 'يرجى إضافة مشرف أولاً');
      return;
    }
    int selectedSupId = int.tryParse('${sheikh['supervisor_id'] ?? ''}') ??
        int.tryParse('${_supervisors.first['user_id'] ?? _supervisors.first['id']}') ??
        0;
    final sheikhUserId = int.tryParse('${sheikh['id']}') ?? 0;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text('تعيين مشرف للشيخ ${sheikh['name']}', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15)),
          content: DropdownButtonFormField<int>(
            value: selectedSupId,
            decoration: const InputDecoration(labelText: 'اختر المشرف', border: OutlineInputBorder()),
            items: _supervisors.map((s) {
              final id = int.tryParse('${s['user_id'] ?? s['id']}') ?? 0;
              return DropdownMenuItem<int>(value: id, child: Text(s['user']?['name']?.toString() ?? 'مشرف #$id'));
            }).toList(),
            onChanged: (v) {
              if (v != null) setDlg(() => selectedSupId = v);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  await _apiClient.assignSheikhToSupervisor(supervisorId: selectedSupId, sheikhId: sheikhUserId);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    AppFeedback.showSuccess(context, 'تم تعيين المشرف بنجاح');
                    _loadDashboard();
                  }
                } catch (e) {
                  if (mounted) AppFeedback.showError(context, 'تعيين المشرف', e);
                }
              },
              child: const Text('حفظ التعيين', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<AuthProvider>(context).currentUser;
    final instName = (_institution['name']?.toString().isNotEmpty == true)
        ? _institution['name'].toString()
        : (user?.name ?? 'إدارة المؤسسة');

    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF00875A),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          instName,
          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 17),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            tooltip: 'سحب الأرباح',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const WithdrawalsScreen()),
              );
            },
          ),
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadDashboard),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12.5),
          tabs: [
            Tab(text: 'المشرفون (${_supervisors.length})'),
            Tab(text: 'الشيوخ (${_sheikhs.length})'),
            Tab(text: 'الطلاب (${_students.length})'),
            Tab(text: 'الحلقات (${_classes.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
          : Column(
              children: [
                // Quick KPI Bar
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      _statBox('المشرفون', '${_stats['supervisors_count'] ?? _supervisors.length}', Icons.admin_panel_settings_outlined),
                      _statBox('الشيوخ', '${_stats['sheikhs_count'] ?? _sheikhs.length}', Icons.record_voice_over_outlined),
                      _statBox('الطلاب', '${_stats['students_count'] ?? _students.length}', Icons.school_outlined),
                      _statBox('الحلقات', '${_stats['classes_count'] ?? _classes.length}', Icons.menu_book_rounded),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildSupervisorsTab(),
                      _buildSheikhsTab(),
                      _buildStudentsTab(),
                      _buildClassesTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _statBox(String label, String val, IconData icon) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF2FAF5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD6E6DC)),
        ),
        child: Column(
          children: [
            Icon(icon, color: const Color(0xFF00875A), size: 18),
            const SizedBox(height: 2),
            Text(val, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF191919))),
            Text(label, style: TextStyle(fontFamily: 'Dubai', fontSize: 10.5, color: Colors.grey.shade700)),
          ],
        ),
      ),
    );
  }

  Widget _buildSupervisorsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _showCreateSupervisorDialog,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('إضافة مشرف جديد تحت المؤسسة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ),
        ),
        Expanded(
          child: _supervisors.isEmpty
              ? const Center(child: Text('لا يوجد مشرفون مسجلون حالياً', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)))
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _supervisors.length,
                    itemBuilder: (_, idx) {
                      final sup = _supervisors[idx];
                      final u = sup['user'] ?? {};
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const CircleAvatar(backgroundColor: Color(0xFFE8F5E9), child: Icon(Icons.supervisor_account_rounded, color: Color(0xFF00875A))),
                          title: Text(u['name']?.toString() ?? 'مشرف', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '${u['email'] ?? ''}\n${u['country_code'] ?? ''} ${u['phone'] ?? ''} • الشيوخ: ${sup['sheikhs_count'] ?? 0}',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.grey.shade700),
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildSheikhsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _showCreateSheikhDialog,
              icon: const Icon(Icons.person_add_rounded),
              label: const Text('إضافة شيخ جديد وتعيينه لمشرف', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ),
        ),
        Expanded(
          child: _sheikhs.isEmpty
              ? const Center(child: Text('لا يوجد شيوخ مسجلون حالياً', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)))
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _sheikhs.length,
                    itemBuilder: (_, idx) {
                      final sh = _sheikhs[idx];
                      final supName = sh['supervisor_name']?.toString();
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const CircleAvatar(backgroundColor: Color(0xFFE8F5E9), child: Icon(Icons.menu_book_rounded, color: Color(0xFF00875A))),
                          title: Text(sh['name']?.toString() ?? 'شيخ', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '${sh['email'] ?? ''}\n${sh['country_code'] ?? ''} ${sh['phone'] ?? ''} • المشرف: ${supName ?? 'غير معين'}',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.grey.shade700),
                          ),
                          isThreeLine: true,
                          trailing: TextButton(
                            onPressed: () => _assignSupervisorDialog(sh),
                            child: const Text('تعيين مشرف', style: TextStyle(fontFamily: 'Dubai', color: Color(0xFF00875A), fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildStudentsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _showCreateStudentDialog,
              icon: const Icon(Icons.school_outlined),
              label: const Text('إضافة طالب جديد للمؤسسة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ),
        ),
        Expanded(
          child: _students.isEmpty
              ? const Center(child: Text('لا يوجد طلاب منضمون لحلقات المؤسسة حالياً', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)))
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _students.length,
                    itemBuilder: (_, idx) {
                      final st = _students[idx];
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const CircleAvatar(backgroundColor: Color(0xFFF9ECC9), child: Icon(Icons.person_outline, color: Color(0xFF191919))),
                          title: Text(st['name']?.toString() ?? 'طالب', style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '${st['email'] ?? ''}\n${st['country_code'] ?? ''} ${st['phone'] ?? ''} • كود ولي الأمر: ${st['follow_code'] ?? ''}',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.grey.shade700),
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(Icons.workspace_premium_rounded, color: Color(0xFFD4AF37)),
                            tooltip: 'منح شهادة للطالب',
                            onPressed: () {
                              final suid = int.tryParse('${st['id'] ?? ''}');
                              if (suid != null) {
                                IssueCertificateDialog.show(
                                  context,
                                  studentUserId: suid,
                                  studentName: st['name']?.toString(),
                                );
                              }
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildClassesTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () async {
                await AddChapterDialog.show(context);
                _loadDashboard();
              },
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text('إنشاء حلقة جديدة للمؤسسة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ),
        ),
        Expanded(
          child: _classes.isEmpty
              ? const Center(child: Text('لا توجد حلقات تابعة للمؤسسة حالياً', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)))
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _classes.length,
                    itemBuilder: (_, idx) {
                      final c = _classes[idx];
                      final int cid = int.tryParse('${c['id']}') ?? 0;
                      final title = c['name']?.toString() ?? 'حلقة';
                      final shName = c['sheikh']?['name']?.toString() ?? c['creator']?['name']?.toString() ?? 'الشيخ';
                      final stuCount = int.tryParse('${c['students_count'] ?? 0}') ?? 0;
                      final cap = int.tryParse('${c['capacity'] ?? 30}') ?? 30;
                      final bool ongoing = c['status'] == 'ongoing' || c['is_ongoing'] == true;
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: ongoing ? const Color(0xFF00875A) : Colors.grey.shade300,
                            child: const Icon(Icons.live_tv_rounded, color: Colors.white, size: 18),
                          ),
                          title: Text(title, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '$shName • الطلاب: $stuCount / $cap • ${ongoing ? 'جارية الآن' : c['status']}',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.grey.shade700),
                          ),
                          trailing: ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 10)),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => LiveRecitationRoom(
                                    roomId: 'room_srv_$cid',
                                    circleTitle: title,
                                    isSheikh: true,
                                    classRoomId: cid,
                                    sheikhName: shName,
                                    subscribersCount: stuCount,
                                    capacity: cap,
                                  ),
                                ),
                              );
                            },
                            child: const Text('دخول', style: TextStyle(fontFamily: 'Dubai', fontSize: 12)),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
