import '../network/api_client.dart';

/// طرق الدفع المتاحة في منظومة إتقان
enum PaymentMethod {
  mada,
  applePay,
  visaMaster,
  stcPay,
  bankTransfer,
  walletPoints,
}

/// نتيجة عملية الدفع
class PaymentResult {
  final bool success;
  final bool isPendingReview;
  final String transactionId;
  final String message;
  final double amount;
  final double balanceAdded;

  PaymentResult({
    required this.success,
    this.isPendingReview = false,
    required this.transactionId,
    required this.message,
    required this.amount,
    this.balanceAdded = 0.0,
  });
}

/// خدمة معالجة المدفوعات الرسمية عبر سيرفر لارافيل (تقرأ الإعدادات من السيرفر ولا تحتوي أي مفاتيح اختبارية)
class PaymentService {
  static final PaymentService _instance = PaymentService._internal();
  factory PaymentService() => _instance;
  PaymentService._internal();

  final ApiClient _apiClient = ApiClient();

  Future<Map<String, dynamic>> fetchGatewayConfig() async {
    final res = await _apiClient.getPaymentConfig();
    if (res.statusCode == 200 && res.data != null && res.data['data'] is Map) {
      return Map<String, dynamic>.from(res.data['data'] as Map);
    }
    return {};
  }

  Future<PaymentResult> submitRecharge({
    required double amountInSAR,
    required PaymentMethod method,
    String? referenceNo,
    String? gatewayPaymentId,
    String? proofNote,
  }) async {
    final methodStr = _mapMethodToString(method);
    final res = await _apiClient.submitRechargeRequest({
      'amount': amountInSAR,
      'method': methodStr,
      if (referenceNo != null && referenceNo.trim().isNotEmpty) 'reference_no': referenceNo.trim(),
      if (gatewayPaymentId != null && gatewayPaymentId.trim().isNotEmpty) 'gateway_payment_id': gatewayPaymentId.trim(),
      if (proofNote != null && proofNote.trim().isNotEmpty) 'proof_note': proofNote.trim(),
    });

    final status = (res.data?['status'] ?? 'pending').toString();
    final msg = (res.data?['message'] ?? 'تم إرسال طلب الشحن بنجاح').toString();
    final isApproved = status == 'approved';

    return PaymentResult(
      success: res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300,
      isPendingReview: !isApproved,
      transactionId: gatewayPaymentId ?? referenceNo ?? 'REQ_${DateTime.now().millisecondsSinceEpoch}',
      message: msg,
      amount: amountInSAR,
      balanceAdded: isApproved ? amountInSAR : 0.0,
    );
  }

  Future<PaymentResult> payForSessionFromWallet({
    required int userId,
    required String circleTitle,
    required double sessionFeeSAR,
  }) async {
    final res = await _apiClient.deductWalletBalance(
      userId: userId,
      amount: sessionFeeSAR,
      description: 'حجز جلسة تسميع: $circleTitle',
    );
    return PaymentResult(
      success: res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300,
      transactionId: 'WLT_${DateTime.now().millisecondsSinceEpoch}',
      message: (res.data?['message'] ?? 'تم خصم رسوم الجلسة من المحفظة بنجاح').toString(),
      amount: sessionFeeSAR,
    );
  }

  String _mapMethodToString(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.mada:
        return 'mada';
      case PaymentMethod.applePay:
        return 'apple_pay';
      case PaymentMethod.visaMaster:
        return 'visa_master';
      case PaymentMethod.stcPay:
        return 'stc_pay';
      case PaymentMethod.bankTransfer:
        return 'bank_transfer';
      case PaymentMethod.walletPoints:
        return 'wallet_points';
    }
  }
}
