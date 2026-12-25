import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../network/api_client.dart';

class ModerationService {
  ModerationService._();
  static final ModerationService instance = ModerationService._();

  static const String _blockedUsersKey = 'etqan_blocked_user_ids';

  static const List<String> reportReasons = [
    'ألفاظ مسيئة أو شتائم في الشات',
    'إزعاج أو تشويش داخل الحلقة',
    'محتوى غير لائق أو مسيء',
    'مخالفة شرعية أو علمية',
    'إعلانات مزعجة أو احتيال',
    'انتحال شخصية أو حساب وهمي',
    'سبب آخر',
  ];

  static const Set<String> _exactBadTokens = {
    'احا', 'احاا', 'شرموط', 'شرموطه', 'شراميط', 'منيوك', 'منيوكه', 'متناك', 'متناكه',
    'عرص', 'معرص', 'معرصين', 'خول', 'خولات', 'قحبه', 'قحاب', 'زاني', 'زانيه',
    'عاهر', 'عاهره', 'داعر', 'داعره', 'قواد', 'ديوث', 'سافل', 'سافله', 'منحط', 'منحطه',
    'واطي', 'واطيه', 'زباله', 'قذر', 'قذره', 'نجس', 'كلب', 'ياكلب', 'حيوان', 'ياحيوان',
    'حمار', 'ياحمار', 'غبي', 'ياغبي', 'تافه', 'حقير', 'ياحقير', 'ملعون', 'لعين',
    'كس', 'كسمك', 'كسم', 'طيز', 'طيزك', 'زب', 'زبي', 'زبك', 'نيك', 'انيك', 'انيكك',
    'بضان', 'مبضون', 'فاجر', 'فاجره', 'خنيث', 'مخنث', 'لوطي', 'سحاق',
    'fuck', 'fucking', 'fucker', 'motherfucker', 'shit', 'bitch', 'asshole', 'bastard',
    'dick', 'pussy', 'whore', 'slut', 'cunt', 'idiot', 'stupid', 'moron',
  };

  static const List<String> _badPhrases = [
    'ابن الكلب', 'ابن القحبه', 'ابن الشرموطه', 'ابن الوسخه', 'ابن المتناكه', 'ابن الحرام',
    'بنت الكلب', 'بنت الشرموطه', 'بنت الوسخه', 'يلعن ابوك', 'يلعن امك', 'يلعن دينك',
    'ودينك', 'يلعن اهلك', 'كس امك', 'كس اختك', 'امك شرموطه', 'يا وسخ', 'يا وسخه',
    'يا كلب', 'يا حمار', 'يا حيوان', 'يا حقير', 'يا واطي', 'يا سافل', 'يا عرص', 'يا خول',
    'غور في داهيه', 'جتكم القرف', 'تفو عليك', 'تفوو عليك', 'fuck you', 'shut up bitch',
  ];

  static String normalizeForModeration(String input) {
    var s = input.toLowerCase();
    // Strip Arabic diacritics & tatweel
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
    s = s
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي');
    // Replace non-letters/digits with spaces
    s = s.replaceAll(RegExp(r'[^\u0600-\u06FFa-z0-9\s]'), ' ');
    // Collapse 3+ repeated characters
    s = s.replaceAllMapped(RegExp(r'(.)\1{2,}'), (m) => m.group(1) ?? '');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s;
  }

  /// Returns the matched profanity term if abusive language is detected, or null if clean.
  String? findProfanityMatch(String text) {
    final norm = normalizeForModeration(text);
    if (norm.isEmpty) return null;

    for (final phrase in _badPhrases) {
      final np = normalizeForModeration(phrase);
      if (np.isNotEmpty && RegExp('(^|\\s)${RegExp.escape(np)}(\\s|\$)').hasMatch(norm)) {
        return phrase;
      }
    }

    final tokens = norm.split(' ');
    for (final tok in tokens) {
      if (tok.isEmpty) continue;
      if (_exactBadTokens.contains(tok)) return tok;
      for (final prefix in const ['يا', 'ال', 'وال']) {
        if (tok.length > prefix.length + 2 && tok.startsWith(prefix)) {
          final stripped = tok.substring(prefix.length);
          if (_exactBadTokens.contains(stripped)) return stripped;
        }
      }
    }

    // Spaced single-letter obfuscation (e.g. "ع ر ص" or "ك س م ك")
    if (tokens.length >= 3 && tokens.every((t) => t.length == 1)) {
      final joined = tokens.join();
      if (_exactBadTokens.contains(joined)) return joined;
    }
    return null;
  }

  bool containsProfanity(String text) => findProfanityMatch(text) != null;

  /// Checks outgoing chat text: if profanity is found, blocks sending immediately,
  /// silently alerts Administration on the server, and shows a stern warning.
  Future<bool> allowOutgoingChatOrAlertAdmin(
    BuildContext context, {
    required String text,
    required String contentType,
    required String contentId,
    String contextLabel = '',
  }) async {
    final matched = findProfanityMatch(text);
    if (matched == null) return true;

    // Fire automatic moderation incident + Admin push alert safely in background
    Future<void>(() async {
      try {
        await ApiClient().submitModerationReport(
          contentType: contentType,
          contentId: contentId,
          sourceType: 'auto_chat_filter',
          reason: 'رصد تلقائي لألفاظ مخالفة في الشات',
          details: contextLabel.isNotEmpty ? 'المكان: $contextLabel' : '',
          flaggedText: text,
        );
      } catch (_) {}
    });

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            '⚠️ تم حجب الرسالة لاحتوائها على ألفاظ تخالف آداب منصة إتقان، وتم إرسال تنبيه تلقائي للإدارة.',
            style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.red.shade800,
          duration: const Duration(seconds: 4),
        ),
      );
    }
    return false;
  }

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
