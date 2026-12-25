import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/services/share_service.dart';
import '../../core/services/store_billing_service.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../billing/subscription_screen.dart';
import 'widgets/competition_exam_sheet.dart';

class CompetitionsScreen extends StatefulWidget {
  const CompetitionsScreen({super.key});

  @override
  State<CompetitionsScreen> createState() => _CompetitionsScreenState();
}

class _CompetitionsScreenState extends State<CompetitionsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = false;
  bool _onlyMyAgeStage = false;
  Map<String, String> _localizedPrices = {};

  final List<Map<String, dynamic>> _competitions = [];

  @override
  void initState() {
    super.initState();
    // 3 Tabs: المنتهية (0) | الجارية (1) | في الانتظار (2)
    _tabController = TabController(length: 3, vsync: this, initialIndex: 1);
    _loadCompetitions();
  }

  Future<void> _loadCompetitions() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _apiClient.getCompetitions(),
        StoreBillingService.instance.queryLocalizedPrices(),
      ]);
      final res = results[0] as Response;
      final storePrices = results[1] as Map<String, String>;
      if (res.statusCode == 200 && res.data != null) {
        final List raw = res.data['data'] is List ? res.data['data'] : [];
        final parsed = raw.map<Map<String, dynamic>>((c) {
          final rawStatus = (c['status'] ?? '').toString().toLowerCase();
          final String mappedStatus;
          if (c['is_finished'] == true ||
              rawStatus == 'finished' ||
              rawStatus == 'completed' ||
              rawStatus == 'ended') {
            mappedStatus = 'finished';
          } else if (c['is_ongoing'] == true || rawStatus == 'ongoing' || rawStatus == 'active') {
            mappedStatus = 'ongoing';
          } else {
            mappedStatus = 'waiting';
          }

          final parsedPrice = double.tryParse('${c['price'] ?? 0}') ?? 0.0;
          final bool isPaid = c['is_paid'] == true || parsedPrice > 0;
          final rawAccess = (c['access_type'] ?? '').toString().trim();
          final String accessType;
          if (const ['free', 'subscribers_only', 'paid_ticket', 'subscribers_or_ticket'].contains(rawAccess)) {
            accessType = (rawAccess == 'free' && isPaid)
                ? (parsedPrice > 0 ? 'paid_ticket' : 'subscribers_only')
                : rawAccess;
          } else {
            accessType = isPaid ? (parsedPrice > 0 ? 'paid_ticket' : 'subscribers_only') : 'free';
          }

          final sheikhObj = c['sheikh'] ?? c['creator']?['user'] ?? c['creator'];
          return {
            'id': int.tryParse('${c['id'] ?? 0}') ?? 0,
            'title': (c['name'] ?? c['title'] ?? 'مسابقة قرآنية').toString(),
            'date': (c['starts_at'] ?? c['date'] ?? c['created_at'] ?? '').toString(),
            'duration': (c['duration_formatted'] ?? c['duration'] ?? '00:15:00').toString(),
            'subscribers_count': int.tryParse('${c['participants_count'] ?? c['students_count'] ?? c['subscribers_count'] ?? 0}') ?? 0,
            'max_subscribers': int.tryParse('${c['max_participants'] ?? c['capacity'] ?? c['max_subscribers'] ?? c['max_students'] ?? 30}') ?? 30,
            'status': mappedStatus,
            'is_joined': c['is_enrolled'] == true || c['is_joined'] == true,
            'is_owner': c['is_owner'] == true,
            'is_paid': isPaid,
            'price': parsedPrice,
            'access_type': accessType,
            'store_tier_id': (c['store_tier_id'] ?? '').toString(),
            'has_paid_ticket': c['has_paid_ticket'] == true,
            'user_is_subscribed': c['user_is_subscribed'] == true,
            'sheikh_name': (sheikhObj?['name'] ?? c['sheikh_name'] ?? 'مشرف المسابقة').toString(),
            'sheikh_avatar': (sheikhObj?['avatar_url'] ?? '').toString(),
            'institution_name': (c['institution']?['name'] ?? c['creator']?['institution']?['name'] ?? c['institution_name'] ?? 'مؤسسة إتقان').toString(),
            'gender': c['gender']?.toString() ?? 'all',
            'age_stage_name': (c['age_stage_name'] ?? c['age_group'] ?? '').toString(),
            'age_range_label': (c['age_range_label'] ?? c['age_stage_label'] ?? '').toString(),
            'min_age': c['min_age'],
            'max_age': c['max_age'],
          };
        }).toList();

        if (mounted) {
          setState(() {
            _localizedPrices = storePrices;
            _competitions
              ..clear()
              ..addAll(parsed);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'جلب المسابقات من السيرفر', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _shareCompetition(Map<String, dynamic> comp) {
    ShareService.shareText(
      title: comp['title'].toString(),
      text: 'شارك الآن في "${comp['title']}" على تطبيق إتقان: ${AppConfig.host}/competitions/${comp['id']}',
    );
  }

  String _tierIdForComp(Map<String, dynamic> comp) {
    final explicit = (comp['store_tier_id'] ?? '').toString().trim();
    if (explicit.isNotEmpty) return explicit;
    final price = (comp['price'] as double? ?? 0) > 0 ? (comp['price'] as double) : 35.0;
    return StoreBillingService.instance.resolveTierForPrice(price);
  }

  String _priceLabelForComp(Map<String, dynamic> comp) {
    final tierId = _tierIdForComp(comp);
    if (_localizedPrices.containsKey(tierId)) {
      return _localizedPrices[tierId]!;
    }
    final price = (comp['price'] as double? ?? 0) > 0 ? (comp['price'] as double) : 35.0;
    return '${price.toStringAsFixed(0)} ر.س';
  }

  Future<void> _joinCompetition(Map<String, dynamic> comp) async {
    final int compId = comp['id'] as int? ?? 0;
    if (compId <= 0) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.currentUser == null) {
      AppFeedback.showError(context, 'الانضمام للمسابقة', 'يرجى تسجيل الدخول أولاً');
      return;
    }
    final elig = AgeStageHelper.checkCompetitionEligibility(comp, auth.currentUser);
    if (!elig.eligible) {
      if (mounted) {
        AppFeedback.showError(context, 'شروط المسابقة', elig.reason ?? 'لا تنطبق الشروط');
      }
      return;
    }
    final int currentCount = comp['subscribers_count'] as int? ?? 0;
    final int maxCount = comp['max_subscribers'] as int? ?? 30;
    if (maxCount > 0 && currentCount >= maxCount) {
      if (mounted) {
        AppFeedback.showError(context, 'الانضمام للمسابقة', 'اكتمل العدد الأقصى للمشتركين في هذه المسابقة');
      }
      return;
    }

    final accessType = (comp['access_type'] ?? 'free').toString();
    final isSubscribed = comp['user_is_subscribed'] == true;
    final hasPaidTicket = comp['has_paid_ticket'] == true;

    if (accessType == 'subscribers_only' && !isSubscribed) {
      await _showSubscriptionRequiredDialog(comp);
      return;
    }
    if (accessType == 'paid_ticket' && !hasPaidTicket) {
      await _showTicketRequiredDialog(comp, allowSubscriptionOption: false);
      return;
    }
    if (accessType == 'subscribers_or_ticket' && !isSubscribed && !hasPaidTicket) {
      await _showTicketRequiredDialog(comp, allowSubscriptionOption: true);
      return;
    }

    await _executeJoinApi(comp);
  }

  Future<void> _executeJoinApi(Map<String, dynamic> comp) async {
    final int compId = comp['id'] as int? ?? 0;
    try {
      await _apiClient.joinCompetition(compId);
      if (mounted) {
        AppFeedback.showSuccess(context, 'تم تسجيل انضمامك في "${comp['title']}" بنجاح');
        await _loadCompetitions();
      }
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 402) {
        final code = (e.response?.data is Map) ? (e.response?.data['code'] ?? '').toString() : '';
        if (code == 'subscription_required') {
          await _showSubscriptionRequiredDialog(comp);
          return;
        } else if (code == 'ticket_required') {
          await _showTicketRequiredDialog(comp, allowSubscriptionOption: false);
          return;
        } else if (code == 'subscription_or_ticket_required') {
          await _showTicketRequiredDialog(comp, allowSubscriptionOption: true);
          return;
        }
      }
      if (mounted) {
        AppFeedback.showError(context, 'الانضمام للمسابقة', e);
      }
    }
  }

  Future<void> _showSubscriptionRequiredDialog(Map<String, dynamic> comp) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.workspace_premium_rounded, color: Color(0xFFD4AF37)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'مسابقة لمشتركي إتقان بلس',
                  style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 17),
                ),
              ),
            ],
          ),
          content: Text(
            'المشاركة في "${comp['title']}" متاحة حصرياً ضمن مزايا مشتركي باقة «إتقان بلس» التعليمية الشهرية عبر Google Play أو App Store.',
            style: const TextStyle(fontFamily: 'Dubai', height: 1.6, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai')),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00875A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
                );
                if (mounted) await _loadCompetitions();
              },
              icon: const Icon(Icons.verified_rounded, size: 18),
              label: const Text(
                'اشترك في إتقان بلس',
                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTicketRequiredDialog(
    Map<String, dynamic> comp, {
    required bool allowSubscriptionOption,
  }) async {
    if (!mounted) return;
    final int compId = comp['id'] as int? ?? 0;
    final tierId = _tierIdForComp(comp);
    final priceLabel = _priceLabelForComp(comp);
    bool buying = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.confirmation_number_outlined, color: Color(0xFF00875A)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'رسوم الاختبار والتقييم والشهادة',
                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
            content: Text(
              allowSubscriptionOption
                  ? 'المشاركة في "${comp['title']}" متاحة مجاناً لمشتركي باقة «إتقان بلس»، أو بسداد رسوم دخول الاختبار وتقييم لجنة التحكيم وإصدار الشهادة ($priceLabel) عبر Google Play أو App Store.'
                  : 'يتطلب التسجيل في "${comp['title']}" سداد رسوم دخول الاختبار وتقييم لجنة التحكيم وإصدار شهادة إتقان ($priceLabel) مباشرة عبر Google Play أو App Store.',
              style: const TextStyle(fontFamily: 'Dubai', height: 1.6, fontSize: 13.5),
            ),
            actions: [
              TextButton(
                onPressed: buying ? null : () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai')),
              ),
              if (allowSubscriptionOption)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF00875A)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: buying
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
                          );
                          if (mounted) await _loadCompetitions();
                        },
                  child: const Text(
                    'اشتراك إتقان بلس',
                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                  ),
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00875A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: buying
                    ? null
                    : () async {
                        setDlg(() => buying = true);
                        final outcome = await StoreBillingService.instance.buyProduct(
                          productId: tierId,
                          isSubscription: false,
                          classId: compId,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;
                        if (outcome.success) {
                          AppFeedback.showSuccess(context, outcome.message);
                          await _executeJoinApi(comp);
                        } else {
                          AppFeedback.showError(context, 'رسوم اختبار المسابقة', outcome.message);
                        }
                      },
                icon: buying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_open_rounded, size: 17),
                label: Text(
                  'سداد الرسوم ($priceLabel)',
                  style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAccessControlDialog(Map<String, dynamic> comp) async {
    final int compId = comp['id'] as int? ?? 0;
    if (compId <= 0) return;
    String selectedMode = (comp['access_type'] ?? 'free').toString();
    if (!const ['free', 'subscribers_only', 'paid_ticket', 'subscribers_or_ticket'].contains(selectedMode)) {
      selectedMode = 'free';
    }
    double selectedPrice = (comp['price'] as double? ?? 0) > 0 ? (comp['price'] as double) : 35.0;
    if (!const [25.0, 35.0, 50.0, 100.0].contains(selectedPrice)) {
      selectedPrice = 35.0;
    }
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final needsPrice = selectedMode == 'paid_ticket' || selectedMode == 'subscribers_or_ticket';
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: Text(
                'التحكم في دخول: ${comp['title']}',
                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'حدد من يمكنه التسجيل في هذه المسابقة:',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: selectedMode,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نظام الدخول والاشتراك',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'free', child: Text('🟢 مجانية للجميع')),
                        DropdownMenuItem(value: 'subscribers_only', child: Text('⭐ لمشتركي إتقان بلس فقط')),
                        DropdownMenuItem(value: 'paid_ticket', child: Text('🎟️ للي يدفع رسوم المسابقة فقط')),
                        DropdownMenuItem(value: 'subscribers_or_ticket', child: Text('🔓 للمشتركين أو برسوم تذكرة')),
                      ],
                      onChanged: (v) => setDlg(() => selectedMode = v ?? 'free'),
                    ),
                    if (needsPrice) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<double>(
                        value: selectedPrice,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'فئة رسوم الاختبار والتقييم في المتجر',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 25.0, child: Text('الفئة 1 — 25 ر.س (session_tier_1)')),
                          DropdownMenuItem(value: 35.0, child: Text('الفئة 2 — 35 ر.س (session_tier_2)')),
                          DropdownMenuItem(value: 50.0, child: Text('الفئة 3 — 50 ر.س (session_tier_3)')),
                          DropdownMenuItem(value: 100.0, child: Text('الفئة 4 — 100 ر.س (session_tier_4)')),
                        ],
                        onChanged: (v) => setDlg(() => selectedPrice = v ?? 35.0),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai')),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00875A),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          setDlg(() => saving = true);
                          try {
                            await _apiClient.updateCompetitionAccess(
                              competitionId: compId,
                              accessType: selectedMode,
                              price: needsPrice ? selectedPrice : 0,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              AppFeedback.showSuccess(context, 'تم تحديث إعدادات الدخول للمسابقة بنجاح');
                              await _loadCompetitions();
                            }
                          } catch (e) {
                            setDlg(() => saving = false);
                            if (mounted) AppFeedback.showError(context, 'تحديث إعدادات المسابقة', e);
                          }
                        },
                  child: Text(
                    saving ? 'جاري الحفظ...' : 'حفظ الإعداد',
                    style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCreateCompetitionDialog() async {
    final titleCtrl = TextEditingController();
    final maxPartCtrl = TextEditingController(text: '30');
    final durationCtrl = TextEditingController(text: '45');
    final minAgeCtrl = TextEditingController();
    final maxAgeCtrl = TextEditingController();
    String accessType = 'free';
    double selectedPrice = 35.0;
    String gender = 'all';
    bool startImmediately = true;
    int? selectedSheikhId;
    List<Map<String, dynamic>> sheikhs = [];
    bool loadingSheikhs = true;
    bool sheikhsRequested = false;
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          if (loadingSheikhs && !sheikhsRequested) {
            sheikhsRequested = true;
            _apiClient.getSheikhs().then((res) {
              final List raw = res.data?['data'] is List ? res.data['data'] : [];
              sheikhs = raw
                  .whereType<Map>()
                  .map((s) {
                    final u = s['user'] is Map ? s['user'] : s;
                    return {
                      'user_id': int.tryParse('${u['id'] ?? s['user_id'] ?? s['id'] ?? ''}'),
                      'name': (u['name'] ?? s['name'] ?? 'شيخ').toString(),
                    };
                  })
                  .where((s) => s['user_id'] != null)
                  .toList();
              if (sheikhs.isNotEmpty) {
                selectedSheikhId ??= sheikhs.first['user_id'] as int?;
              }
              if (ctx.mounted) setDlg(() => loadingSheikhs = false);
            }).catchError((_) {
              if (ctx.mounted) setDlg(() => loadingSheikhs = false);
            });
          }

          final needsPrice = accessType == 'paid_ticket' || accessType == 'subscribers_or_ticket';

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Text(
                'إنشاء مسابقة جديدة',
                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'عنوان المسابقة *',
                        hintText: 'مثال: مسابقة إتقان لحفظ جزء عم',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: accessType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نظام الدخول والاشتراك *',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'free', child: Text('🟢 مجانية للجميع')),
                        DropdownMenuItem(value: 'subscribers_only', child: Text('⭐ لمشتركي إتقان بلس فقط')),
                        DropdownMenuItem(value: 'paid_ticket', child: Text('🎟️ للي يدفع رسوم المسابقة فقط')),
                        DropdownMenuItem(value: 'subscribers_or_ticket', child: Text('🔓 للمشتركين أو برسوم تذكرة')),
                      ],
                      onChanged: (v) => setDlg(() => accessType = v ?? 'free'),
                    ),
                    if (needsPrice) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<double>(
                        value: selectedPrice,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'فئة رسوم الاختبار والتقييم (المتجر)',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 25.0, child: Text('25 ر.س (الفئة 1)')),
                          DropdownMenuItem(value: 35.0, child: Text('35 ر.س (الفئة 2)')),
                          DropdownMenuItem(value: 50.0, child: Text('50 ر.س (الفئة 3)')),
                          DropdownMenuItem(value: 100.0, child: Text('100 ر.س (الفئة 4)')),
                        ],
                        onChanged: (v) => setDlg(() => selectedPrice = v ?? 35.0),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (!loadingSheikhs && sheikhs.isNotEmpty) ...[
                      DropdownButtonFormField<int?>(
                        value: selectedSheikhId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'الشيخ المحكّم المسؤول',
                          border: OutlineInputBorder(),
                        ),
                        items: sheikhs
                            .map((s) => DropdownMenuItem<int?>(
                                  value: s['user_id'] as int?,
                                  child: Text(s['name'].toString()),
                                ))
                            .toList(),
                        onChanged: (v) => setDlg(() => selectedSheikhId = v),
                      ),
                      const SizedBox(height: 10),
                    ],
                    DropdownButtonFormField<String>(
                      value: gender,
                      decoration: const InputDecoration(
                        labelText: 'الفئة المسموحة',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('متاحة للجميع')),
                        DropdownMenuItem(value: 'male', child: Text('للرجال فقط')),
                        DropdownMenuItem(value: 'female', child: Text('للنساء فقط')),
                      ],
                      onChanged: (v) => setDlg(() => gender = v ?? 'all'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: minAgeCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'أقل سن (اختياري)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: maxAgeCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'أكبر سن (اختياري)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: maxPartCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'العدد الأقصى',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: durationCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'المدة (دقيقة)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFF00875A),
                      title: const Text(
                        'بدء المسابقة وفتح التسجيل فوراً',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      value: startImmediately,
                      onChanged: (v) => setDlg(() => startImmediately = v),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting ? null : () => Navigator.pop(ctx),
                  child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai')),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00875A),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: submitting
                      ? null
                      : () async {
                          if (titleCtrl.text.trim().isEmpty) {
                            AppFeedback.showError(context, 'إنشاء مسابقة', 'يرجى كتابة عنوان المسابقة');
                            return;
                          }
                          setDlg(() => submitting = true);
                          try {
                            final now = DateTime.now();
                            final startsAt = startImmediately
                                ? now.toIso8601String()
                                : now.add(const Duration(days: 2)).toIso8601String();
                            final minAge = int.tryParse(minAgeCtrl.text.trim());
                            final maxAge = int.tryParse(maxAgeCtrl.text.trim());
                            await _apiClient.createCompetition({
                              'name': titleCtrl.text.trim(),
                              'competition_type': 'quran_memorization',
                              'access_type': accessType,
                              'price': needsPrice ? selectedPrice : 0,
                              if (selectedSheikhId != null) 'sheikh_id': selectedSheikhId,
                              'gender': gender,
                              if (minAge != null) 'min_age': minAge,
                              if (maxAge != null) 'max_age': maxAge,
                              'max_participants': int.tryParse(maxPartCtrl.text.trim()) ?? 30,
                              'duration_minutes': int.tryParse(durationCtrl.text.trim()) ?? 45,
                              'final_score': 100,
                              'question_score': 20,
                              'error_deduction_value': 1.0,
                              'learning_calculation_value': 0.5,
                              'start_immediately': startImmediately,
                              'starts_at': startsAt,
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              AppFeedback.showSuccess(context, 'تم إنشاء المسابقة بنجاح');
                              _tabController.animateTo(startImmediately ? 1 : 2);
                              await _loadCompetitions();
                            }
                          } catch (e) {
                            setDlg(() => submitting = false);
                            if (mounted) AppFeedback.showError(context, 'إنشاء مسابقة', e);
                          }
                        },
                  child: Text(
                    submitting ? 'جاري الإنشاء...' : 'إنشاء المسابقة',
                    style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openCompetitionParticipants(Map<String, dynamic> comp) async {
    final int compId = comp['id'] as int? ?? 0;
    if (compId <= 0) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final bool canJudge = (auth.currentUser?.role ?? UserRole.student) != UserRole.student;

    List<Map<String, dynamic>> participants = [];
    bool loading = true;
    bool fetchInFlight = false;
    String? errorMsg;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            if (loading && !fetchInFlight) {
              fetchInFlight = true;
              _apiClient.getCompetitionParticipants(compId).then((res) {
                final List raw = res.data?['data'] is List ? res.data['data'] : [];
                participants = raw.map<Map<String, dynamic>>((p) {
                  final u = p['student']?['user'] ?? p['user'] ?? p['student'] ?? p;
                  return {
                    'student_id': int.tryParse('${p['student_id'] ?? p['id'] ?? u['id'] ?? 0}') ?? 0,
                    'name': (u['name'] ?? p['name'] ?? 'متسابق').toString(),
                    'score': p['competition_score'] ??
                        p['total_questions_score'] ??
                        p['total_score'] ??
                        p['score'] ??
                        p['rating'] ??
                        0,
                    'rank': p['ranking'] ?? p['rank'],
                  };
                }).toList();
                fetchInFlight = false;
                if (ctx.mounted) setSheetState(() => loading = false);
              }).catchError((e) {
                fetchInFlight = false;
                if (ctx.mounted) {
                  setSheetState(() {
                    loading = false;
                    errorMsg = AppFeedback.formatError(e);
                  });
                }
              });
            }

            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (canJudge)
                        Wrap(
                          spacing: 4,
                          children: [
                            TextButton.icon(
                              onPressed: () async {
                                try {
                                  await _apiClient.calculateCompetitionRankings(compId);
                                  if (ctx.mounted) {
                                    AppFeedback.showSuccess(ctx, 'تم حساب الترتيب والنتائج النهائية');
                                    setSheetState(() => loading = true);
                                  }
                                } catch (e) {
                                  if (ctx.mounted) AppFeedback.showError(ctx, 'حساب الترتيب', e);
                                }
                              },
                              icon: const Icon(Icons.leaderboard_rounded, size: 18, color: Color(0xFF00875A)),
                              label: const Text('الترتيب', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                            if (comp['status'] != 'finished')
                              TextButton.icon(
                                onPressed: () async {
                                  final confirmed = await showDialog<bool>(
                                    context: ctx,
                                    builder: (dCtx) => AlertDialog(
                                      title: const Text('إنهاء المسابقة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                                      content: Text('هل تريد إنهاء "${comp['title']}" واعتماد الترتيب النهائي؟', style: const TextStyle(fontFamily: 'Dubai')),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('إلغاء')),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                          onPressed: () => Navigator.pop(dCtx, true),
                                          child: const Text('إنهاء', style: TextStyle(color: Colors.white)),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true) return;
                                  try {
                                    await _apiClient.endCompetition(compId);
                                    if (bCtx.mounted) Navigator.pop(bCtx);
                                    if (mounted) {
                                      AppFeedback.showSuccess(context, 'تم إنهاء المسابقة وحساب الترتيب النهائي');
                                      await _loadCompetitions();
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) AppFeedback.showError(ctx, 'إنهاء المسابقة', e);
                                  }
                                },
                                icon: const Icon(Icons.stop_circle_outlined, size: 18, color: Colors.red),
                                label: const Text('إنهاء', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.red)),
                              ),
                          ],
                        )
                      else
                        const SizedBox(width: 40),
                      Expanded(
                        child: Text(
                          'المشاركون — ${comp['title']}',
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: CircularProgressIndicator(color: Color(0xFF00875A)),
                    )
                  else if (errorMsg != null)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(errorMsg!, style: const TextStyle(fontFamily: 'Dubai', color: Colors.red)),
                    )
                  else if (participants.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'لا يوجد متسابقون مسجلون في هذه المسابقة بعد',
                        style: TextStyle(fontFamily: 'Dubai', color: Colors.grey.shade600),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: participants.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final p = participants[idx];
                          final int sid = p['student_id'] as int? ?? 0;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAFAFA),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Row(
                              children: [
                                if (canJudge && sid > 0)
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF00875A),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      minimumSize: Size.zero,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    onPressed: () {
                                      Navigator.pop(bCtx);
                                      CompetitionExamSheet.show(
                                        context,
                                        competitionId: compId,
                                        studentId: sid,
                                        studentName: p['name'] ?? 'متسابق',
                                        onEvaluationSubmitted: _loadCompetitions,
                                      );
                                    },
                                    child: const Text('تقييم', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold)),
                                  ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        p['name'] ?? 'متسابق',
                                        style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14),
                                      ),
                                      Text(
                                        'الدرجة: ${p['score']}${p['rank'] != null ? ' • المركز #${p['rank']}' : ''}',
                                        style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = Provider.of<AuthProvider>(context).currentUser?.role;
    final canCreateCompetition = role == UserRole.admin || role == UserRole.institution;

    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8), // الخلفية الكريمية الرسمية من الصورة 16
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        actions: [
          if (canCreateCompetition)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00875A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _showCreateCompetitionDialog,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'مسابقة جديدة',
                  style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
        leading: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF191919)),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: const Text(
          'المسابقات',
          style: TextStyle(
            fontFamily: 'Dubai',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Color(0xFF191919),
          ),
        ),
      ),
      body: Column(
        children: [
          const SizedBox(height: 10),

          // 3 Tabs matching Screenshot 16: [المنتهية] [الجارية] [في الانتظار]
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: const Color(0xFF00875A), // اللون الأخضر التفاعلي من الصورة 16
                borderRadius: BorderRadius.circular(12),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.black87,
              labelStyle: const TextStyle(
                fontFamily: 'Dubai',
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
              unselectedLabelStyle: const TextStyle(
                fontFamily: 'Dubai',
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
              tabs: const [
                Tab(text: 'المنتهية'),
                Tab(text: 'الجارية'),
                Tab(text: 'في الانتظار'),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // شريط السن والفلتر حسب عمر المتسابق
          Builder(builder: (context) {
            final user = Provider.of<AuthProvider>(context).currentUser;
            final ageText = user != null && user.hasAge
                ? '${user.age} سنة'
                : 'لم يُحدد بعد';
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFC8E6C9)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.cake_outlined, size: 15, color: Color(0xFF00875A)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'سنك المسجل: $ageText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF00695C),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text(
                      'المناسب لسني',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    selected: _onlyMyAgeStage,
                    selectedColor: const Color(0xFF00875A).withOpacity(0.18),
                    checkmarkColor: const Color(0xFF00875A),
                    onSelected: (v) => setState(() => _onlyMyAgeStage = v),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 12),

          // محتوى التابات
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildCompetitionsList('finished'),
                _buildCompetitionsList('ongoing'),
                _buildCompetitionsList('waiting'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompetitionsList(String filterStatus) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)));
    }
    final currentUser = Provider.of<AuthProvider>(context).currentUser;
    final list = _competitions.where((c) {
      if (c['status'] != filterStatus) return false;
      final elig = AgeStageHelper.checkCompetitionEligibility(c, currentUser);
      if (elig.isWomenOnly && currentUser?.isFemale != true) return false;
      if (_onlyMyAgeStage && !elig.eligible) return false;
      return true;
    }).toList();

    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadCompetitions,
        color: const Color(0xFF00875A),
        child: ListView(
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.22),
            Icon(Icons.emoji_events_outlined, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Center(
              child: Text(
                'لا توجد مسابقات في هذا القسم حالياً',
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 15,
                  color: Colors.grey.shade600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadCompetitions,
      color: const Color(0xFF00875A),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final comp = list[index];
          return _buildCompetitionCard(comp);
        },
      ),
    );
  }

  Widget _buildAccessBadge(Map<String, dynamic> comp) {
    final mode = (comp['access_type'] ?? 'free').toString();
    final priceLabel = _priceLabelForComp(comp);
    final hasPaid = comp['has_paid_ticket'] == true;
    final isSub = comp['user_is_subscribed'] == true;

    Color bg;
    Color border;
    Color fg;
    String label;

    if (mode == 'subscribers_only') {
      bg = const Color(0xFFFFF8E1);
      border = const Color(0xFFFFD54F);
      fg = const Color(0xFF8D6E00);
      label = isSub ? '⭐ لمشتركي إتقان بلس (مفعّل ✓)' : '⭐ لمشتركي إتقان بلس فقط';
    } else if (mode == 'paid_ticket') {
      bg = const Color(0xFFFFF3E0);
      border = const Color(0xFFFFB74D);
      fg = const Color(0xFFE65100);
      label = hasPaid ? '🎟️ مدفوعة التذكرة ✓' : '🎟️ رسوم الاختبار: $priceLabel';
    } else if (mode == 'subscribers_or_ticket') {
      bg = const Color(0xFFE0F2F1);
      border = const Color(0xFF80CBC4);
      fg = const Color(0xFF00695C);
      label = (isSub || hasPaid)
          ? '🔓 متاحة لك (مشترك/تذكرة ✓)'
          : '🔓 للمشتركين أو تذكرة ($priceLabel)';
    } else {
      bg = const Color(0xFFE8F5E9);
      border = const Color(0xFFA5D6A7);
      fg = const Color(0xFF1B5E20);
      label = '🟢 مجانية للجميع';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Dubai',
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  String _joinButtonLabel(Map<String, dynamic> comp) {
    if (comp['is_joined'] == true) return 'منضم ✓';
    final mode = (comp['access_type'] ?? 'free').toString();
    final isSub = comp['user_is_subscribed'] == true;
    final hasPaid = comp['has_paid_ticket'] == true;
    if (mode == 'subscribers_only' && !isSub) {
      return 'اشترك للانضمام';
    }
    if (mode == 'paid_ticket' && !hasPaid) {
      return 'سداد الرسوم (${_priceLabelForComp(comp)})';
    }
    if (mode == 'subscribers_or_ticket' && !isSub && !hasPaid) {
      return 'انضمام (مشترك / تذكرة)';
    }
    return 'انضمام للمسابقة';
  }

  // بطاقة المسابقة المتطابقة بكسل ببكسل مع الصورة 16 (Screenshot 16)
  Widget _buildCompetitionCard(Map<String, dynamic> comp) {
    final isFinished = comp['status'] == 'finished';
    final isOngoing = comp['status'] == 'ongoing';
    final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final elig = AgeStageHelper.checkCompetitionEligibility(comp, currentUser);
    final canManageAccess = currentUser?.role == UserRole.admin ||
        (currentUser?.role == UserRole.institution && comp['is_owner'] == true);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Top Row: Share Button (left) & Date/Time (right)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Share Button (دائرة بمحيط رمادي وأيقونة خضراء)
              GestureDetector(
                onTap: () => _shareCompetition(comp),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.grey.shade300),
                    color: Colors.white,
                  ),
                  child: const Center(
                    child: Icon(Icons.share_outlined, color: Color(0xFF00875A), size: 18),
                  ),
                ),
              ),

              // Date & Time
              Text(
                comp['date'],
                style: TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          // 2. Competition Title
          Text(
            comp['title'],
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontFamily: 'Dubai',
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Color(0xFF191919),
            ),
          ),

          const SizedBox(height: 6),

          // 3. Duration Row: الساعة + مدة المسابقة
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'مدة المسابقة: ${comp['duration']}',
                style: const TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF191919),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.access_time_rounded, size: 18, color: Color(0xFF191919)),
            ],
          ),

          const SizedBox(height: 8),

          // شارة نوع الاشتراك والمرحلة العمرية وخصوصية النساء للمسابقة
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (canManageAccess && !isFinished)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showAccessControlDialog(comp),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECEFF1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFB0BEC5)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.tune_rounded, size: 13, color: Color(0xFF37474F)),
                        SizedBox(width: 4),
                        Text(
                          'تعديل الدخول',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF37474F),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              _buildAccessBadge(comp),
              if (elig.isWomenOnly)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E5F5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFCE93D8)),
                  ),
                  child: const Text(
                    '🌸 للنساء فقط',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF8E24AA),
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: elig.eligible ? const Color(0xFFE3F2FD) : const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: elig.eligible ? const Color(0xFF90CAF9) : const Color(0xFFEF9A9A),
                  ),
                ),
                child: Text(
                  '🎯 السن المطلوب: ${elig.rangeLabel}',
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: elig.eligible ? const Color(0xFF1565C0) : const Color(0xFFC62828),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // 4. Badges Row: [انتهت] (left) & [المشتركين 1 / 5] (right)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                decoration: BoxDecoration(
                  color: isFinished
                      ? const Color(0xFFEEEEEE)
                      : (isOngoing ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0)),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  isFinished ? 'انتهت' : (isOngoing ? 'جارية الان' : 'في الانتظار'),
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isFinished
                        ? Colors.grey.shade600
                        : (isOngoing ? const Color(0xFF00875A) : Colors.orange.shade800),
                  ),
                ),
              ),

              // Subscribers Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F8F5),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFC8E6C9)),
                ),
                child: Row(
                  children: [
                    Text(
                      'المشتركين ${comp['subscribers_count']} / ${comp['max_subscribers']}',
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF00875A),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.person_outline, size: 16, color: Color(0xFF00875A)),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // 5. Bottom Row: [مؤسسة التعاون] (left) & Sheikh Name + Avatar (right)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Institution Pill (left)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF81C784)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.business_rounded, size: 15, color: Color(0xFF00875A)),
                    const SizedBox(width: 6),
                    Text(
                      comp['institution_name'],
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF00875A),
                      ),
                    ),
                  ],
                ),
              ),

              // Sheikh Info (right)
              GestureDetector(
                onTap: () => _openCompetitionParticipants(comp),
                child: Row(
                  children: [
                    Text(
                      comp['sheikh_name'],
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF191919),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.grey.shade200,
                      ),
                      child: const Center(
                        child: Icon(Icons.person, color: Colors.grey, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF00875A)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _openCompetitionParticipants(comp),
                  icon: const Icon(Icons.groups_rounded, size: 17, color: Color(0xFF00875A)),
                  label: const Text(
                    'المتسابقون والترتيب',
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                  ),
                ),
              ),
              if (!isFinished) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: comp['is_joined'] == true ? Colors.grey.shade400 : const Color(0xFF00875A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: comp['is_joined'] == true ? null : () => _joinCompetition(comp),
                    icon: const Icon(Icons.emoji_events_outlined, size: 17, color: Colors.white),
                    label: Text(
                      _joinButtonLabel(comp),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
