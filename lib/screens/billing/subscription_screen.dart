import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/store_billing_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final StoreBillingService _billing = StoreBillingService.instance;
  bool _isLoading = true;
  bool _isBusy = false;
  bool _isSubscribed = false;
  String? _expiresAt;
  bool _androidReady = false;
  bool _iosReady = false;
  List<StoreProductPlan> _products = [];
  Map<String, String> _localizedPrices = {};

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _billing.fetchBillingOverview(),
        _billing.queryLocalizedPrices(),
      ]);
      final data = results[0];
      final localPrices = Map<String, String>.from(results[1]);
      final rawProducts = data['products'] is List ? data['products'] as List : [];
      if (mounted) {
        setState(() {
          _isSubscribed = data['is_subscribed'] == true;
          _expiresAt = data['active_subscription']?['expires_at']?.toString();
          _androidReady = data['android_ready'] == true;
          _iosReady = data['ios_ready'] == true;
          _localizedPrices = localPrices;
          _products = rawProducts
              .whereType<Map>()
              .map((m) => StoreProductPlan.fromJson(Map<String, dynamic>.from(m)))
              .toList();
        });
      }
    } catch (e) {
      if (mounted) {
        final lang = Provider.of<LanguageProvider>(context, listen: false);
        AppFeedback.showError(context, lang.tr('جلب بيانات الاشتراك', 'Loading Subscription'), e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _subscribeMonthly() async {
    if (_isBusy) return;
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (currentUser == null) {
      AppFeedback.showError(
        context,
        lang.tr('تسجيل الدخول مطلوب', 'Sign In Required'),
        lang.tr(
          'يرجى تسجيل الدخول بحسابك أولاً لإتمام الاشتراك عبر Google Play أو App Store.',
          'Please sign in to your account first to subscribe via Google Play or App Store.',
        ),
      );
      return;
    }
    setState(() => _isBusy = true);
    try {
      final res = await _billing.buyProduct(
        productId: StoreBillingService.monthlyPlanId,
        isSubscription: true,
      );
      if (!mounted) return;
      if (res.success) {
        AppFeedback.showSuccess(context, res.message);
        await _loadOverview();
      } else {
        AppFeedback.showError(context, lang.tr('الاشتراك عبر المتجر', 'Store Subscription'), res.message);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final isAr = lang.isArabic;
    final monthly = _products.where((p) => p.id == StoreBillingService.monthlyPlanId).firstOrNull;
    final storeReady = _androidReady || _iosReady;

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          title: Text(
            lang.tr('اشتراك إتقان بلس', 'Etqan Plus Subscription'),
            style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Colors.white),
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
                          colors: [Color(0xFF08623C), Color(0xFF00875A)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.workspace_premium_rounded, color: Color(0xFFFFD700), size: 46),
                          const SizedBox(height: 8),
                          Text(
                            _isSubscribed
                                ? lang.tr('اشتراكك مفعّل ✓', 'Your Subscription is Active ✓')
                                : lang.tr(
                                    monthly?.titleAr ?? 'إتقان بلس — اشتراك شهري',
                                    'Etqan Plus — Monthly Plan',
                                  ),
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isSubscribed && _expiresAt != null
                                ? lang.tr(
                                    'صالح حتى: ${_expiresAt!.split('T').first}',
                                    'Valid until: ${_expiresAt!.split('T').first}',
                                  )
                                : lang.tr(
                                    '${_localizedPrices[StoreBillingService.monthlyPlanId] ?? '\$${(monthly?.priceUsd ?? 5).toStringAsFixed(0)}'} / شهرياً — بعملة بلدك عبر Google Play أو App Store',
                                    '${_localizedPrices[StoreBillingService.monthlyPlanId] ?? '\$${(monthly?.priceUsd ?? 5).toStringAsFixed(0)}'} / month — billed in local currency via Google Play or App Store',
                                  ),
                            style: const TextStyle(fontFamily: 'Dubai', fontSize: 13.5, color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFD6E4DA)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lang.tr('ماذا يشمل الاشتراك؟', 'What is included?'),
                            style: const TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 10),
                          _BenefitRow(lang.tr(
                            'دخول جميع حلقات الحفظ الجماعية المدفوعة',
                            'Access to all paid group Quran memorization circles',
                          )),
                          _BenefitRow(lang.tr(
                            'الوصول إلى الدورات العلمية والمحتوى المتقدم',
                            'Access to Islamic courses and advanced lessons',
                          )),
                          _BenefitRow(lang.tr(
                            'يعمل بنفس الحساب على الأندرويد والآيفون والويب',
                            'Synced across Android, iOS, and Web with one account',
                          )),
                          _BenefitRow(lang.tr(
                            'دفع آمن بعملة بلدك عبر Google Play / App Store بدون محافظ',
                            'Secure local-currency checkout via Google Play / App Store',
                          )),
                        ],
                      ),
                    ),
                    if (!storeReady) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFFE082)),
                        ),
                        child: Text(
                          lang.tr(
                            '⏳ جاري استكمال ربط حسابات Google Play وApple App Store الرسمية. سيتاح الدفع الفوري فور إضافة مفاتيح المتجرين على السيرفر.',
                            '⏳ Finalizing official Google Play & Apple App Store billing keys. Instant checkout activates right after publishing.',
                          ),
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Color(0xFF6D4C41), height: 1.5),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00875A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _isBusy || _isSubscribed ? null : _subscribeMonthly,
                        icon: _isBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.verified_rounded),
                        label: Text(
                          _isSubscribed
                              ? lang.tr('أنت مشترك حالياً', 'Already Subscribed')
                              : lang.tr('اشترك عبر Google Play / App Store', 'Subscribe via Google Play / App Store'),
                          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () async {
                        await _billing.restorePurchases();
                        await _loadOverview();
                      },
                      icon: const Icon(Icons.restore_rounded, color: Color(0xFF00875A)),
                      label: Text(
                        lang.tr('استعادة المشتريات السابقة', 'Restore Previous Purchases'),
                        style: const TextStyle(fontFamily: 'Dubai', color: Color(0xFF00875A), fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  final String text;
  const _BenefitRow(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: Color(0xFF00875A), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontFamily: 'Dubai', fontSize: 13, color: Color(0xFF1E2822)),
            ),
          ),
        ],
      ),
    );
  }
}
