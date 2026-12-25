import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../network/api_client.dart';

class StoreProductPlan {
  final String id;
  final String planType; // 'subscription' | 'circle_ticket'
  final String titleAr;
  final String descriptionAr;
  final double priceSar;

  const StoreProductPlan({
    required this.id,
    required this.planType,
    required this.titleAr,
    required this.descriptionAr,
    required this.priceSar,
  });

  factory StoreProductPlan.fromJson(Map<String, dynamic> json) {
    return StoreProductPlan(
      id: (json['id'] ?? '').toString(),
      planType: (json['plan_type'] ?? 'subscription').toString(),
      titleAr: (json['title_ar'] ?? '').toString(),
      descriptionAr: (json['description_ar'] ?? '').toString(),
      priceSar: double.tryParse('${json['price_sar'] ?? 0}') ?? 0.0,
    );
  }
}

class StoreBillingOutcome {
  final bool success;
  final String message;
  final bool isPending;

  const StoreBillingOutcome({
    required this.success,
    required this.message,
    this.isPending = false,
  });
}

/// Official Google Play Billing & Apple In-App Purchase service (no internal wallets).
/// Safely degrades on Web or before Store console products/keys are configured.
class StoreBillingService {
  StoreBillingService._();
  static final StoreBillingService instance = StoreBillingService._();

  static const String monthlyPlanId = 'etqan_plus_monthly';
  static const List<String> circleTierIds = [
    'session_tier_1',
    'session_tier_2',
    'session_tier_3',
    'session_tier_4',
  ];

  final ApiClient _apiClient = ApiClient();
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  int? _pendingClassId;
  Completer<StoreBillingOutcome>? _activeCompleter;

  bool get isNativeStoreSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String get currentPlatformName =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  /// Picks the closest fixed Store product tier for a given circle/competition price.
  String resolveTierForPrice(double priceSar) {
    if (priceSar <= 25) return 'session_tier_1';
    if (priceSar <= 35) return 'session_tier_2';
    if (priceSar <= 50) return 'session_tier_3';
    return 'session_tier_4';
  }

  /// Queries localized Store prices (e.g. EGP / SAR / USD) on Android & iOS when products are live.
  Future<Map<String, String>> queryLocalizedPrices() async {
    if (!isNativeStoreSupported) return {};
    try {
      final available = await InAppPurchase.instance.isAvailable();
      if (!available) return {};
      final ids = <String>{monthlyPlanId, ...circleTierIds};
      final response = await InAppPurchase.instance.queryProductDetails(ids);
      return {
        for (final p in response.productDetails)
          if (p.price.trim().isNotEmpty) p.id: p.price.trim(),
      };
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, dynamic>> fetchBillingOverview() async {
    final res = await _apiClient.getBillingProducts();
    if (res.statusCode == 200 && res.data?['data'] is Map) {
      return Map<String, dynamic>.from(res.data['data'] as Map);
    }
    return {};
  }

  void ensureListenerAttached() {
    if (!isNativeStoreSupported || _subscription != null) return;
    _subscription = InAppPurchase.instance.purchaseStream.listen(
      _handlePurchaseUpdates,
      onError: (Object error) {
        _completeActive(
          StoreBillingOutcome(
            success: false,
            message: 'حدث خطأ في متجر التطبيقات: $error',
          ),
        );
      },
    );
  }

  Future<StoreBillingOutcome> buyProduct({
    required String productId,
    required bool isSubscription,
    int? classId,
  }) async {
    if (!isNativeStoreSupported) {
      return const StoreBillingOutcome(
        success: false,
        message: 'يتم الدفع والاشتراك عبر تطبيق إتقان على Google Play أو App Store فقط، وبعدها يُفتح حسابك تلقائياً على الويب.',
      );
    }

    ensureListenerAttached();
    final available = await InAppPurchase.instance.isAvailable();
    if (!available) {
      return const StoreBillingOutcome(
        success: false,
        message: 'متجر Google Play / App Store غير متاح حالياً على هذا الجهاز.',
      );
    }

    final response = await InAppPurchase.instance.queryProductDetails({productId});
    if (response.productDetails.isEmpty) {
      return const StoreBillingOutcome(
        success: false,
        message: 'الباقة غير مفعّلة بعد في متجر التطبيقات. سيتم تفعيلها فور ربط حساب المتجر.',
      );
    }

    _pendingClassId = classId;
    _activeCompleter = Completer<StoreBillingOutcome>();

    final param = PurchaseParam(productDetails: response.productDetails.first);
    try {
      if (isSubscription) {
        await InAppPurchase.instance.buyNonConsumable(purchaseParam: param);
      } else {
        await InAppPurchase.instance.buyConsumable(purchaseParam: param, autoConsume: true);
      }
    } catch (e) {
      _completeActive(StoreBillingOutcome(success: false, message: 'تعذّر بدء عملية الدفع: $e'));
    }

    return _activeCompleter!.future.timeout(
      const Duration(minutes: 2),
      onTimeout: () => const StoreBillingOutcome(
        success: false,
        message: 'انتهت مهلة انتظار تأكيد المتجر.',
      ),
    );
  }

  Future<void> restorePurchases() async {
    if (!isNativeStoreSupported) return;
    ensureListenerAttached();
    await InAppPurchase.instance.restorePurchases();
  }

  Future<void> _handlePurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.status == PurchaseStatus.pending) {
        continue;
      }
      if (purchase.status == PurchaseStatus.error) {
        _completeActive(
          StoreBillingOutcome(
            success: false,
            message: purchase.error?.message ?? 'لم تكتمل عملية الشراء في المتجر.',
          ),
        );
      } else if (purchase.status == PurchaseStatus.canceled) {
        _completeActive(
          const StoreBillingOutcome(success: false, message: 'تم إلغاء عملية الشراء.'),
        );
      } else if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        try {
          final token = purchase.verificationData.serverVerificationData;
          final res = await _apiClient.verifyStorePurchase(
            platform: currentPlatformName,
            productId: purchase.productID,
            purchaseToken: token,
            transactionId: purchase.purchaseID ?? '',
            classId: _pendingClassId,
          );
          final ok = res.statusCode == 200 && res.data?['success'] == true;
          final msg = (res.data?['message'] ?? (ok ? 'تم تفعيل الاشتراك بنجاح!' : 'تعذّر التحقق من الإيصال.')).toString();
          _completeActive(StoreBillingOutcome(success: ok, message: msg));
        } catch (e) {
          _completeActive(
            StoreBillingOutcome(
              success: false,
              message: 'تم الدفع لكن تعذّر التحقق من السيرفر حالياً. يمكنك استخدام "استعادة المشتريات" لاحقاً.',
              isPending: true,
            ),
          );
        }
      }

      if (purchase.pendingCompletePurchase) {
        try {
          await InAppPurchase.instance.completePurchase(purchase);
        } catch (_) {}
      }
    }
  }

  void _completeActive(StoreBillingOutcome outcome) {
    final c = _activeCompleter;
    _activeCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete(outcome);
    }
  }

  void dispose() {
    _subscription?.cancel();
    _subscription = null;
  }
}
