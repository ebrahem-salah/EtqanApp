import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/store_billing_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';

/// شاشة «ادعم تطوير منصة إتقان» — مساهمة اختيارية عبر Google Play / Apple App Store فقط
/// (Consumable IAP / Tip Jar — متوافقة 100% مع سياسات متجر Google Play وApple App Store)
class SupportEtqanScreen extends StatefulWidget {
  const SupportEtqanScreen({super.key});

  @override
  State<SupportEtqanScreen> createState() => _SupportEtqanScreenState();
}

class _SupportEtqanScreenState extends State<SupportEtqanScreen> {
  final StoreBillingService _billing = StoreBillingService.instance;
  bool _isLoading = true;
  bool _isBusy = false;
  bool _androidReady = false;
  bool _iosReady = false;
  double _supportTotalUsd = 0.0;
  String _selectedProductId = 'support_tier_2'; // $10 default highlight
  List<StoreProductPlan> _supportPlans = [];
  Map<String, String> _localizedPrices = {};

  static const List<Map<String, dynamic>> _fallbackTiers = [
    {
      'id': 'support_tier_1',
      'price_usd': 5.0,
      'title': 'دعم بسيط',
      'subtitle': 'يساهم في تشغيل الخوادم والحلقات المجانية',
      'badge': '🌱',
    },
    {
      'id': 'support_tier_2',
      'price_usd': 10.0,
      'title': 'دعم مساهم',
      'subtitle': 'يدعم تطوير مميزات التحفيظ والمراجعة المباشرة',
      'badge': '💚',
    },
    {
      'id': 'support_tier_3',
      'price_usd': 25.0,
      'title': 'دعم كريم',
      'subtitle': 'يساهم في توسيع البث المباشر والمكتبة الإسلامية',
      'badge': '🌟',
    },
    {
      'id': 'support_tier_4',
      'price_usd': 50.0,
      'title': 'دعم راعٍ للحلقات',
      'subtitle': 'يدعم استضافة عشرات الحلقات القرآنية المباشرة',
      'badge': '🕌',
    },
    {
      'id': 'support_tier_5',
      'price_usd': 100.0,
      'title': 'دعم راعٍ ذهبي',
      'subtitle': 'مساهمة كبرى لاستمرار وتطوير منصة إتقان للجميع',
      'badge': '👑',
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _billing.fetchBillingOverview(),
        _billing.queryLocalizedPrices(),
      ]);
      final data = results[0];
      final localPrices = Map<String, String>.from(results[1]);
      final rawProducts = data['products'] is List ? data['products'] as List : [];
      final plans = rawProducts
          .whereType<Map>()
          .map((m) => StoreProductPlan.fromJson(Map<String, dynamic>.from(m)))
          .where((p) => p.planType == 'support_tip')
          .toList();

      if (mounted) {
        setState(() {
          _androidReady = data['android_ready'] == true;
          _iosReady = data['ios_ready'] == true;
          _supportTotalUsd = double.tryParse('${data['support_total_usd'] ?? 0}') ?? 0.0;
          _localizedPrices = localPrices;
          _supportPlans = plans;
        });
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'تحميل باقات الدعم', e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitSupport() async {
    if (_isBusy) return;
    final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (currentUser == null) {
      AppFeedback.showError(
        context,
        'تسجيل الدخول مطلوب',
        'يرجى تسجيل الدخول بحسابك أولاً لإتمام المساهمة عبر Google Play أو App Store.',
      );
      return;
    }

    setState(() => _isBusy = true);
    try {
      final res = await _billing.buyProduct(
        productId: _selectedProductId,
        isSubscription: false,
      );
      if (!mounted) return;
      if (res.success) {
        AppFeedback.showSuccess(context, res.message);
        await _loadData();
      } else {
        AppFeedback.showError(context, 'دعم منصة إتقان', res.message);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String _displayPriceFor(String id, double fallbackUsd) {
    final loc = _localizedPrices[id];
    if (loc != null && loc.isNotEmpty) return loc;
    final serverPlan = _supportPlans.where((p) => p.id == id).firstOrNull;
    final usd = serverPlan != null && serverPlan.priceUsd > 0 ? serverPlan.priceUsd : fallbackUsd;
    return '\$${usd.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final storeReady = _androidReady || _iosReady;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          title: const Text(
            'ادعم منصة إتقان 💚',
            style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Colors.white),
          ),
          centerTitle: true,
          backgroundColor: const Color(0xFF00875A),
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          elevation: 0,
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF064B2E), Color(0xFF00875A)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.volunteer_activism_rounded, color: Color(0xFFFFDF73), size: 46),
                          const SizedBox(height: 8),
                          const Text(
                            'ساهم في تطوير واستمرار منصة إتقان',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'مساهمتك الاختيارية تساعدنا على تشغيل البث المباشر، تطوير التطبيق، وإبقاء حلقات القرآن والسنة والعلوم الشرعية متاحة للجميع.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 12.5, color: Colors.white70, height: 1.5),
                          ),
                          if (_supportTotalUsd > 0) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFFFFDF73).withValues(alpha: 0.7)),
                              ),
                              child: Text(
                                '🌟 داعم لمنصة إتقان — إجمالي مساهماتك: \$${_supportTotalUsd.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFFDF73),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'اختر قيمة المساهمة (بعملة بلدك عبر Google Play أو App Store):',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF182921),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ..._fallbackTiers.map((tier) {
                      final String id = tier['id'] as String;
                      final double usd = tier['price_usd'] as double;
                      final bool isSelected = _selectedProductId == id;
                      final String priceLabel = _displayPriceFor(id, usd);

                      return GestureDetector(
                        onTap: () => setState(() => _selectedProductId = id),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFFE8F5E9) : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected ? const Color(0xFF00875A) : const Color(0xFFD6E4DA),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(tier['badge'] as String, style: const TextStyle(fontSize: 24)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tier['title'] as String,
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF182921),
                                      ),
                                    ),
                                    Text(
                                      tier['subtitle'] as String,
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 11.5,
                                        color: Color(0xFF53665C),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFF00875A) : const Color(0xFFF0F5F2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  priceLabel,
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? Colors.white : const Color(0xFF08623C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    if (!storeReady) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFFE082)),
                        ),
                        child: const Text(
                          '⏳ سيتاح إتمام الدعم الفوري عبر Google Play وApple App Store بمجرد تفعيل مفاتيح المتجرين بعد النشر.',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Color(0xFF6D4C41), height: 1.5),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00875A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _isBusy ? null : _submitSupport,
                        icon: _isBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.favorite_rounded),
                        label: Text(
                          'ادعم الآن (${_displayPriceFor(_selectedProductId, StoreBillingService.defaultSupportPricesUsd[_selectedProductId] ?? 10)}) عبر المتجر',
                          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'الدفع يتم بشكل آمن ومباشر عبر متجر Google Play أو Apple App Store بدون أي محافظ داخلية، ويمكن المساهمة في أي وقت.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
