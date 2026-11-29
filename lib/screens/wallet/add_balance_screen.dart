import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/payment_service.dart';
import '../../core/utils/app_feedback.dart';

class AddBalanceScreen extends StatefulWidget {
  const AddBalanceScreen({super.key});

  @override
  State<AddBalanceScreen> createState() => _AddBalanceScreenState();
}

class _AddBalanceScreenState extends State<AddBalanceScreen> {
  final TextEditingController _amountController = TextEditingController(text: '100');
  final TextEditingController _referenceController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  int _selectedPaymentMethod = 0; // 0: تحويل بنكي, 1: STC Pay, 2: بطاقة / مدى (بوابة إلكترونية)
  bool _isLoading = false;
  bool _isConfigLoading = true;
  Map<String, dynamic> _gatewayConfig = {};

  final List<int> _quickAmounts = [50, 100, 200, 500];

  @override
  void initState() {
    super.initState();
    _loadGatewayConfig();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadGatewayConfig() async {
    try {
      final cfg = await PaymentService().fetchGatewayConfig();
      if (mounted) {
        setState(() {
          _gatewayConfig = cfg;
          _isConfigLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isConfigLoading = false);
    }
  }

  Future<void> _submitPayment() async {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount < 5) {
      AppFeedback.showError(context, 'شحن المحفظة', 'يرجى إدخال مبلغ صحيح لا يقل عن 5 ر.س');
      return;
    }

    if (_selectedPaymentMethod == 2 && _gatewayConfig['moyasar_enabled'] != true) {
      AppFeedback.showError(
        context,
        'الدفع بالبطاقة',
        'الدفع الإلكتروني بالبطاقة قيد التفعيل في لوحة الإدارة. يرجى استخدام التحويل البنكي أو STC Pay وإرفاق رقم المرجع.',
      );
      return;
    }

    if ((_selectedPaymentMethod == 0 || _selectedPaymentMethod == 1) &&
        _referenceController.text.trim().isEmpty) {
      AppFeedback.showError(context, 'رقم المرجع', 'يرجى إدخال رقم مرجع الحوالة أو الإيصال للمراجعة');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final method = _selectedPaymentMethod == 0
          ? PaymentMethod.bankTransfer
          : (_selectedPaymentMethod == 1 ? PaymentMethod.stcPay : PaymentMethod.mada);

      final result = await PaymentService().submitRecharge(
        amountInSAR: amount,
        method: method,
        referenceNo: _referenceController.text.trim(),
        proofNote: _noteController.text.trim(),
      );

      await NotificationService().showInstantNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: result.isPendingReview ? 'تم استلام طلب الشحن 📄' : 'تم شحن المحفظة بنجاح 💳',
        body: result.message,
        payload: 'wallet_recharge',
      );

      if (mounted) {
        AppFeedback.showSuccess(context, result.message);
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'طلب شحن المحفظة', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bankName = (_gatewayConfig['bank_name'] ?? 'مصرف الراجحي').toString();
    final bankAccount = (_gatewayConfig['bank_account_name'] ?? 'منصة إتقان لتعليم القرآن').toString();
    final bankIban = (_gatewayConfig['bank_iban'] ?? '').toString();
    final stcNumber = (_gatewayConfig['stc_pay_number'] ?? '').toString();
    final moyasarActive = _gatewayConfig['moyasar_enabled'] == true;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'شحن رصيد المحفظة 💳',
            style: TextStyle(fontFamily: 'Dubai', fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
          ),
        ),
        body: _isConfigLoading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
            : SingleChildScrollView(
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(22),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'المبلغ المراد شحنه (ر.س)',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'مثال: 100',
                          suffixText: 'ر.س',
                          filled: true,
                          fillColor: const Color(0xFFF9FAF8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: _quickAmounts.map((amt) {
                          final selected = _amountController.text == '$amt';
                          return Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _amountController.text = '$amt'),
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: selected ? const Color(0xFF0F5B46) : const Color(0xFFF1F5F2),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$amt ر.س',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: selected ? Colors.white : const Color(0xFF191919),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),

                      const Text(
                        'اختر وسيلة الدفع:',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      _buildOption(0, 'تحويل بنكي مباشر (IBAN)', 'إرسال رقم المرجع لاعتماد الرصيد من الإدارة', Icons.account_balance_rounded),
                      const SizedBox(height: 8),
                      _buildOption(1, 'STC Pay', 'التحويل عبر STC Pay وإرفاق رقم المرجع', Icons.phone_android_rounded),
                      const SizedBox(height: 8),
                      _buildOption(
                        2,
                        'مدى / البطاقات الائتمانية (Moyasar)',
                        moyasarActive ? 'متاح للدفع المباشر المؤمّن' : 'يتطلب تفعيل مفتاح البوابة الحية من الإدارة',
                        Icons.credit_card_rounded,
                      ),
                      const SizedBox(height: 18),

                      if (_selectedPaymentMethod == 0)
                        _buildBankDetailsCard(
                          title: '$bankName — $bankAccount',
                          valueLabel: 'رقم الآيبان (IBAN)',
                          value: bankIban.isNotEmpty ? bankIban : 'يرجى التواصل مع الإدارة لتحديث رقم الآيبان في الإعدادات',
                          canCopy: bankIban.isNotEmpty,
                        ),
                      if (_selectedPaymentMethod == 1)
                        _buildBankDetailsCard(
                          title: 'حساب STC Pay الرسمي',
                          valueLabel: 'رقم الحساب',
                          value: stcNumber.isNotEmpty ? stcNumber : 'يرجى تحديث رقم STC Pay من لوحة الإدارة',
                          canCopy: stcNumber.isNotEmpty,
                        ),

                      if (_selectedPaymentMethod == 0 || _selectedPaymentMethod == 1) ...[
                        const SizedBox(height: 14),
                        const Text('رقم مرجع الحوالة / الإيصال *', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _referenceController,
                          decoration: InputDecoration(
                            hintText: 'أدخل رقم العملية البنكية أو المرجع الحقيقي',
                            filled: true,
                            fillColor: const Color(0xFFF9FAF8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _noteController,
                          decoration: InputDecoration(
                            labelText: 'ملاحظات إضافية (اختياري)',
                            filled: true,
                            fillColor: const Color(0xFFF9FAF8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),

                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00875A),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: _isLoading ? null : _submitPayment,
                          child: _isLoading
                              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : Text(
                                  'إرسال طلب الشحن (${_amountController.text} ر.س)',
                                  style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildOption(int idx, String title, String subtitle, IconData icon) {
    final selected = _selectedPaymentMethod == idx;
    return InkWell(
      onTap: () => setState(() => _selectedPaymentMethod = idx),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE8F5EE) : const Color(0xFFFAFAFA),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? const Color(0xFF00875A) : Colors.grey.shade200, width: selected ? 1.8 : 1),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? const Color(0xFF00875A) : Colors.grey.shade700),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5, color: selected ? const Color(0xFF00875A) : Colors.black87)),
                  Text(subtitle, style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade600)),
                ],
              ),
            ),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? const Color(0xFF00875A) : Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildBankDetailsCard({required String title, required String valueLabel, required String value, required bool canCopy}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F8F5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF00875A).withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0E5039))),
          const SizedBox(height: 6),
          Text(valueLabel, style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade600)),
          Row(
            children: [
              Expanded(child: SelectableText(value, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13))),
              if (canCopy)
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF00875A)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: value));
                    AppFeedback.showSuccess(context, 'تم النسخ');
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
