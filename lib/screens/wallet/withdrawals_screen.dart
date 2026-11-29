import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/app_feedback.dart';

class WithdrawalsScreen extends StatefulWidget {
  const WithdrawalsScreen({super.key});

  @override
  State<WithdrawalsScreen> createState() => _WithdrawalsScreenState();
}

class _WithdrawalsScreenState extends State<WithdrawalsScreen> {
  final ApiClient _apiClient = ApiClient();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _accountCtrl = TextEditingController();

  bool _isLoading = true;
  bool _isSubmitting = false;
  double _balance = 0.0;
  double _availableBalance = 0.0;
  double _pendingAmount = 0.0;
  double _minWithdrawal = 50.0;
  String _selectedMethod = 'bank_transfer';
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _accountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final cfgRes = await _apiClient.getPaymentConfig();
      if (cfgRes.statusCode == 200 && cfgRes.data?['data'] != null) {
        final mw = double.tryParse('${cfgRes.data['data']['min_withdrawal_sar'] ?? ''}');
        if (mw != null && mw >= 10) _minWithdrawal = mw;
      }
      final res = await _apiClient.getMyWithdrawals();
      if (res.statusCode == 200 && res.data?['data'] != null) {
        final d = res.data['data'];
        if (!mounted) return;
        setState(() {
          _balance = double.tryParse('${d['balance'] ?? 0}') ?? 0.0;
          _availableBalance = double.tryParse('${d['available_balance'] ?? 0}') ?? 0.0;
          _pendingAmount = double.tryParse('${d['pending_amount'] ?? 0}') ?? 0.0;
          final List raw = d['requests'] is List ? d['requests'] : [];
          _requests = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        });
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'تحميل بيانات السحب', e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitWithdrawal() async {
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final account = _accountCtrl.text.trim();
    if (amount < _minWithdrawal) {
      AppFeedback.showError(context, 'طلب السحب', 'الحد الأدنى للسحب هو ${_minWithdrawal.toStringAsFixed(0)} ر.س');
      return;
    }
    if (amount > _availableBalance) {
      AppFeedback.showError(context, 'طلب السحب', 'المبلغ يتجاوز الرصيد المتاح للسحب (${_availableBalance.toStringAsFixed(2)} ر.س)');
      return;
    }
    if (account.length < 6) {
      AppFeedback.showError(context, 'طلب السحب', 'يرجى كتابة رقم الآيبان (IBAN) أو STC Pay بشكل صحيح');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await _apiClient.requestWithdrawal({
        'amount': amount,
        'method': _selectedMethod,
        'account_details': account,
      });
      _amountCtrl.clear();
      _accountCtrl.clear();
      if (mounted) {
        AppFeedback.showSuccess(context, 'تم إرسال طلب سحب الأرباح إلى الإدارة بنجاح ✅');
      }
      await _loadData();
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'طلب سحب الأرباح', e);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          centerTitle: true,
          title: const Text(
            'سحب الأرباح والمستحقات 💸',
            style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : RefreshIndicator(
                onRefresh: _loadData,
                color: AppColors.primary,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF00875A), Color(0xFF005F3F)]),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          const Text('الرصيد المتاح للسحب الآن', style: TextStyle(fontFamily: 'Dubai', color: Colors.white70, fontSize: 13)),
                          const SizedBox(height: 4),
                          Text(
                            '${_availableBalance.toStringAsFixed(2)} ر.س',
                            style: const TextStyle(fontFamily: 'Dubai', color: Color(0xFFFFDF73), fontSize: 28, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Text('إجمالي المحفظة: ${_balance.toStringAsFixed(2)} ر.س', style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 12)),
                              Text('قيد المراجعة: ${_pendingAmount.toStringAsFixed(2)} ر.س', style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 12)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('تقديم طلب سحب جديد', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15)),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              value: _selectedMethod,
                              decoration: InputDecoration(
                                labelText: 'طريقة التحويل',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'bank_transfer', child: Text('تحويل بنكي (IBAN)', style: TextStyle(fontFamily: 'Dubai'))),
                                DropdownMenuItem(value: 'stc_pay', child: Text('STC Pay', style: TextStyle(fontFamily: 'Dubai'))),
                              ],
                              onChanged: (v) => setState(() => _selectedMethod = v ?? 'bank_transfer'),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _amountCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'المبلغ (الحد الأدنى ${_minWithdrawal.toStringAsFixed(0)} ر.س)',
                                suffixText: 'ر.س',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _accountCtrl,
                              decoration: InputDecoration(
                                labelText: _selectedMethod == 'stc_pay'
                                    ? 'رقم جوال STC Pay واسم المستفيد'
                                    : 'رقم الآيبان (IBAN) واسم البنك واسم المستفيد',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _isSubmitting ? null : _submitWithdrawal,
                              icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                              label: Text(
                                _isSubmitting ? 'جاري الإرسال...' : 'إرسال طلب السحب للإدارة',
                                style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    const Text('سجل طلبات السحب:', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    if (_requests.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: Text('لا توجد طلبات سحب سابقة.', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Dubai', color: Colors.grey.shade600)),
                      )
                    else
                      ..._requests.map((r) {
                        final st = (r['status'] ?? 'pending').toString();
                        final Color stColor = st == 'approved'
                            ? Colors.green.shade700
                            : (st == 'rejected' ? Colors.red.shade700 : Colors.orange.shade800);
                        final String stLabel = st == 'approved' ? 'تم التحويل ✅' : (st == 'rejected' ? 'مرفوض ❌' : 'قيد المراجعة ⏳');
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          child: ListTile(
                            title: Text('${r['amount']} ر.س (${r['method'] == 'stc_pay' ? 'STC Pay' : 'تحويل بنكي'})',
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text((r['account_details'] ?? '').toString(), style: const TextStyle(fontFamily: 'Dubai', fontSize: 12)),
                                if ((r['admin_note'] ?? '').toString().isNotEmpty)
                                  Text('ملاحظة الإدارة: ${r['admin_note']}', style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: stColor)),
                              ],
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: stColor.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                              child: Text(stLabel, style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 11, color: stColor)),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
      ),
    );
  }
}
