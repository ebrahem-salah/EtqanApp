import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../network/api_client.dart';

class ModerationService {
  ModerationService._();
  static final ModerationService instance = ModerationService._();

  static const String _blockedUsersKey = 'etqan_blocked_user_ids';

  static const List<String> reportReasons = [
    'محتوى غير لائق أو مسيء',
    'إساءة لفظية أو تنمّر',
    'إعلانات مزعجة أو احتيال',
    'مخالفة شرعية أو علمية',
    'انتحال شخصية أو حساب وهمي',
    'سبب آخر',
  ];

  Future<Set<int>> getBlockedUserIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_blockedUsersKey) ?? const [];
      return list.map((e) => int.tryParse(e)).whereType<int>().toSet();
    } catch (_) {
      return <int>{};
    }
  }

  Future<bool> isUserBlocked(int userId) async {
    final blocked = await getBlockedUserIds();
    return blocked.contains(userId);
  }

  Future<void> blockUser(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    final blocked = await getBlockedUserIds();
    blocked.add(userId);
    await prefs.setStringList(
      _blockedUsersKey,
      blocked.map((e) => e.toString()).toList(),
    );
  }

  Future<void> unblockUser(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    final blocked = await getBlockedUserIds();
    blocked.remove(userId);
    await prefs.setStringList(
      _blockedUsersKey,
      blocked.map((e) => e.toString()).toList(),
    );
  }

  Future<void> showReportOrBlockSheet(
    BuildContext context, {
    required String contentType,
    required String contentId,
    int? targetUserId,
    String? targetUserName,
    bool initialBlockMode = false,
    VoidCallback? onBlocked,
  }) async {
    String selectedReason = reportReasons.first;
    final detailsController = TextEditingController();
    bool alsoBlock = initialBlockMode && targetUserId != null;
    bool isSubmitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(
                          alsoBlock ? Icons.block_rounded : Icons.flag_outlined,
                          color: Colors.red.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            alsoBlock
                                ? 'الإبلاغ وحظر ${targetUserName ?? 'المستخدم'}'
                                : 'الإبلاغ عن ${targetUserName ?? 'المحتوى'}',
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF191919),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'تُراجع إدارة منصة إتقان البلاغات خلال 24 ساعة حفاظاً على بيئة تعليمية آمنة ومحترمة.',
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 12.5,
                        color: Colors.grey.shade600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: reportReasons.map((reason) {
                        final selected = selectedReason == reason;
                        return ChoiceChip(
                          label: Text(
                            reason,
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 12,
                              color: selected ? Colors.white : const Color(0xFF191919),
                              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          selected: selected,
                          selectedColor: const Color(0xFF00875A),
                          backgroundColor: Colors.grey.shade100,
                          onSelected: (_) => setModalState(() => selectedReason = reason),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'تفاصيل إضافية (اختياري)',
                        hintStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 13),
                        filled: true,
                        fillColor: const Color(0xFFF7F8F7),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                    ),
                    if (targetUserId != null) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: Colors.red.shade700,
                        value: alsoBlock,
                        onChanged: (val) => setModalState(() => alsoBlock = val ?? false),
                        title: Text(
                          'حظر ${targetUserName ?? 'هذا المستخدم'} وإخفاء محتواه فوراً',
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 13),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: alsoBlock ? Colors.red.shade700 : const Color(0xFF00875A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                setModalState(() => isSubmitting = true);
                                try {
                                  if (alsoBlock && targetUserId != null) {
                                    await blockUser(targetUserId);
                                  }
                                  try {
                                    await ApiClient().submitModerationReport(
                                      contentType: contentType,
                                      contentId: contentId,
                                      reason: selectedReason,
                                      details: detailsController.text.trim(),
                                      targetUserId: targetUserId,
                                      blocked: alsoBlock,
                                    );
                                  } catch (_) {
                                    // Keep local block active even if offline/guest
                                  }
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          alsoBlock
                                              ? 'تم حظر المستخدم وإرسال البلاغ للإدارة للمراجعة.'
                                              : 'تم إرسال البلاغ بنجاح، شكراً لمساهمتك في أمان المجتمع.',
                                          style: const TextStyle(fontFamily: 'Dubai'),
                                        ),
                                        backgroundColor: const Color(0xFF00875A),
                                      ),
                                    );
                                  }
                                  if (alsoBlock && onBlocked != null) {
                                    onBlocked();
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setModalState(() => isSubmitting = false);
                                  }
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(alsoBlock ? Icons.block_rounded : Icons.send_rounded, size: 18),
                        label: Text(
                          alsoBlock ? 'تأكيد الحظر وإرسال البلاغ' : 'إرسال البلاغ',
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    detailsController.dispose();
  }
}
