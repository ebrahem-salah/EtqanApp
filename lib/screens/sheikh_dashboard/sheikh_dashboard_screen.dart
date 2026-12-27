import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../call/live_recitation_room.dart';
import '../notifications/notifications_screen.dart';
import '../sections/11_certificates/certificates_hub_screen.dart';
import 'sheikh_stream_channels_sheet.dart';

class SheikhDashboardScreen extends StatefulWidget {
  const SheikhDashboardScreen({super.key});

  @override
  State<SheikhDashboardScreen> createState() => _SheikhDashboardScreenState();
}

class _SheikhDashboardScreenState extends State<SheikhDashboardScreen> {
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = true;
  List<Map<String, dynamic>> _mySessions = [];
  Map<String, dynamic>? _earningsSummary;
  int _activeChannelsCount = 0;

  @override
  void initState() {
    super.initState();
    _loadSheikhSessions();
  }

  Future<void> _loadSheikhSessions() async {
    setState(() => _isLoading = true);
    try {
      final res = await _apiClient.getMyClasses();
      if (res.statusCode == 200 && res.data != null) {
        final List raw = res.data['data'] is List ? res.data['data'] : [];
        final parsed = raw.map<Map<String, dynamic>>((c) {
          final bool isFinished = c['is_finished'] == true || c['status'] == 'completed';
          final bool isLive = !isFinished && (c['is_ongoing'] == true || c['status'] == 'ongoing');
          return {
            'id': int.tryParse('${c['id'] ?? 0}') ?? 0,
            'title': (c['name'] ?? c['title'] ?? 'حلقة تلاوة').toString(),
            'time': (c['starts_at'] ?? '').toString(),
            'students_count': int.tryParse('${c['students_count'] ?? 0}') ?? 0,
            'capacity': int.tryParse('${c['capacity'] ?? 30}') ?? 30,
            'isLive': isLive,
            'isFinished': isFinished,
            'status': isFinished ? 'منتهية' : (isLive ? 'جارية الآن 🔴' : 'في الانتظار'),
          };
        }).toList();
        if (mounted) {
          setState(() => _mySessions = parsed);
        }
      }
      // جلب ملخص مستحقات الحلقات المدفوعة (للعرض فقط — التسوية عبر الإدارة) + عدد قنوات البث
      try {
        final earnRes = await _apiClient.getSheikhEarnings();
        if (earnRes.statusCode == 200 && earnRes.data?['data'] is Map && mounted) {
          setState(() => _earningsSummary = Map<String, dynamic>.from(earnRes.data['data'] as Map));
        }
      } catch (_) {}
      try {
        final chRes = await _apiClient.getSheikhStreamChannels();
        if (chRes.statusCode == 200 && chRes.data?['data'] is List && mounted) {
          final list = chRes.data['data'] as List;
          setState(() {
            _activeChannelsCount = list.where((e) => e is Map && e['is_enabled'] != false).length;
          });
        }
      } catch (_) {}
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'جلب حلقات الشيخ', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final sheikhName = user?.name.isNotEmpty == true ? user!.name : lang.tr('فضيلة الشيخ', 'Respected Sheikh');
    final int ongoingCount = _mySessions.where((s) => s['isFinished'] != true).length;
    final int finishedCount = _mySessions.where((s) => s['isFinished'] == true).length;
    final int totalStudents = _mySessions.fold<int>(0, (sum, s) => sum + ((s['students_count'] as int?) ?? 0));

    return Directionality(
      textDirection: lang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
      backgroundColor: const Color(0xFFFCFBE8),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        title: Text(
          lang.tr('لوحة تحكم الشيخ المقرئ', 'Sheikh Dashboard'),
          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_active_outlined),
            tooltip: lang.tr('الإشعارات', 'Notifications'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSheikhSessions,
        color: AppColors.primary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sheikh Profile Hero Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF00875A), Color(0xFF005F3F)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.gold, width: 2.5),
                      ),
                      child: const Center(
                        child: Icon(Icons.person, color: Color(0xFF00875A), size: 34),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sheikhName,
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            lang.tr('مشرف ومُقرئ معتمد في منصة إتقان', 'Certified Sheikh & Teacher on Etqan'),
                            style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Statistics Grid (حقيقية من حلقات الشيخ)
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard('$ongoingCount', lang.tr('حلقات جارية', 'Active Circles'), Icons.sensors_rounded, AppColors.primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricCard('$totalStudents', lang.tr('إجمالي المشتركين', 'Total Students'), Icons.people_alt, const Color(0xFF2B7A78)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard('$finishedCount', lang.tr('حلقات منتهية', 'Finished Circles'), Icons.check_circle_outline, const Color(0xFFB78103)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricCard('${_mySessions.length}', lang.tr('إجمالي الحلقات', 'Total Circles'), Icons.menu_book_rounded, const Color(0xFF1E5B42)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Read-only Sheikh Earnings Summary Card (Store-compliant; settled offline by Admin)
              if (_earningsSummary != null) ...[
                Container(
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
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              lang.tr('💰 مستحقات الحلقات المدفوعة (USD)', '💰 Paid Circles Earnings (USD)'),
                              style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF064B2E)),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              lang.tr(
                                'حصتك: ${(_earningsSummary!['sheikh_share_pct'] ?? 70)}% من الصافي',
                                'Your Share: ${(_earningsSummary!['sheikh_share_pct'] ?? 70)}% Net',
                              ),
                              style: const TextStyle(fontFamily: 'Dubai', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF8E1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    '\$${(double.tryParse('${_earningsSummary!['pending_usd'] ?? 0}') ?? 0).toStringAsFixed(2)}',
                                    style: TextStyle(fontFamily: 'Dubai', fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange.shade900),
                                  ),
                                  Text(lang.tr('قيد التسوية', 'Pending Settlement'), style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.black54)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F5E9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    '\$${(double.tryParse('${_earningsSummary!['settled_usd'] ?? 0}') ?? 0).toStringAsFixed(2)}',
                                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                                  ),
                                  Text(lang.tr('تم صرفه من الإدارة', 'Settled by Admin'), style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.black54)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        lang.tr(
                          'تُحتسب الحلقات الخاصة تلقائياً بعد عمولة المتجر (${_earningsSummary!['store_commission_pct'] ?? 15}%)، وتتم التسوية والصرف عبر إدارة المنصة.',
                          'Private circles are calculated automatically after the ${_earningsSummary!['store_commission_pct'] ?? 15}% store fee and settled by Platform Administration.',
                        ),
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 10.5, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD4AF37),
                          foregroundColor: const Color(0xFF191919),
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const CertificatesHubScreen()),
                          );
                        },
                        icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                        label: Text(
                          lang.tr('إصدار الشهادات 🎖️', 'Issue Certificates 🎖️'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00875A),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          SheikhStreamChannelsSheet.show(
                            context,
                            onChanged: _loadSheikhSessions,
                          );
                        },
                        icon: const Icon(Icons.cast_connected_rounded, size: 18),
                        label: Text(
                          _activeChannelsCount > 0
                              ? lang.tr('قنوات البث ($_activeChannelsCount) 📡', 'Stream Channels ($_activeChannelsCount) 📡')
                              : lang.tr('قنوات البث 📡', 'Stream Channels 📡'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    lang.tr('حلقاتي المسجلة على السيرفر:', 'My Registered Circles:'),
                    style: const TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF191919),
                    ),
                  ),
                  Text(lang.tr('${_mySessions.length} حلقة', '${_mySessions.length} circles'), style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 12),

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                )
              else if (_mySessions.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Text(
                    'لا توجد حلقات منشأة بعد — يمكنك إضافة حلقة من قائمة حلقاتي أو الأقسام',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 13, color: Colors.grey.shade600),
                  ),
                )
              else
                ..._mySessions.map((sess) {
                  final isLive = sess['isLive'] == true;
                  final int cid = sess['id'] as int? ?? 0;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isLive ? const Color(0xFFEEF7F1) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isLive ? AppColors.primary : const Color(0xFFE2E0C8),
                        width: isLive ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                sess['title'] as String,
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isLive ? AppColors.primary : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                sess['status'] as String,
                                style: TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isLive ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'المشتركون: ${sess['students_count']} / ${sess['capacity']} • ${sess['time']}',
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isLive ? AppColors.primary : const Color(0xFF191919),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.mic, color: Colors.white, size: 18),
                            label: const Text(
                              'دخول غرفة التسميع',
                              style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => LiveRecitationRoom(
                                    roomId: cid > 0 ? 'room_srv_$cid' : 'room_${sess['title'].hashCode}',
                                    circleTitle: sess['title'] as String,
                                    isSheikh: true,
                                    classRoomId: cid > 0 ? cid : null,
                                    sheikhName: sheikhName,
                                    subscribersCount: sess['students_count'] as int?,
                                    capacity: sess['capacity'] as int?,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildMetricCard(String val, String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E0C8)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  val,
                  style: TextStyle(fontFamily: 'Dubai', fontSize: 16, fontWeight: FontWeight.bold, color: color),
                ),
                Text(label, style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
