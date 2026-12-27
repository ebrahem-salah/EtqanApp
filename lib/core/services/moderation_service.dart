import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../providers/language_provider.dart';
import '../network/api_client.dart';
import '../utils/app_feedback.dart';

class ModerationService {
  ModerationService._();
  static final ModerationService instance = ModerationService._();

  static const String _blockedUsersKey = 'etqan_blocked_user_ids';

  static const List<Map<String, String>> reportReasonsBilingual = [
    {'ar': 'ألفاظ مسيئة أو شتائم في الشات', 'en': 'Abusive language or profanity in chat'},
    {'ar': 'إزعاج أو تشويش داخل الحلقة', 'en': 'Disruption inside the live circle'},
    {'ar': 'محتوى غير لائق أو مسيء', 'en': 'Inappropriate or offensive content'},
    {'ar': 'مخالفة شرعية أو علمية', 'en': 'Religious or educational violation'},
    {'ar': 'إعلانات مزعجة أو احتيال', 'en': 'Spam, ads, or scam'},
    {'ar': 'انتحال شخصية أو حساب وهمي', 'en': 'Impersonation or fake account'},
    {'ar': 'سبب آخر', 'en': 'Other reason'},
  ];

  static List<String> get reportReasons => reportReasonsBilingual.map((e) => e['ar']!).toList();

  static bool _isArabic(BuildContext context) {
    try {
      return Provider.of<LanguageProvider>(context, listen: false).isArabic;
    } catch (_) {
      return Localizations.maybeLocaleOf(context)?.languageCode != 'en';
    }
  }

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
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
    s = s
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي');
    s = s.replaceAll(RegExp(r'[^\u0600-\u06FFa-z0-9\s]'), ' ');
    s = s.replaceAllMapped(RegExp(r'(.)\1{2,}'), (m) => m.group(1) ?? '');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s;
  }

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

    if (tokens.length >= 3 && tokens.every((t) => t.length == 1)) {
      final joined = tokens.join();
      if (_exactBadTokens.contains(joined)) return joined;
    }
    return null;
  }

  bool containsProfanity(String text) => findProfanityMatch(text) != null;

  Future<bool> allowOutgoingChatOrAlertAdmin(
    BuildContext context, {
    required String text,
    required String contentType,
    required String contentId,
    String contextLabel = '',
  }) async {
    final matched = findProfanityMatch(text);
    if (matched == null) return true;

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
      final isAr = _isArabic(context);
      AppFeedback.showInfo(
        context,
        isAr
            ? '⚠️ تم حجب الرسالة لاحتوائها على ألفاظ تخالف آداب منصة إتقان، وتم إرسال تنبيه تلقائي للإدارة.'
            : '⚠️ Message blocked for violating Etqan community guidelines. Administration has been notified.',
        title: isAr ? 'تنبيه مراقبة الشات' : 'Chat Moderation Notice',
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
    final isAr = _isArabic(context);
    String selectedReason = reportReasonsBilingual.first['ar']!;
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
            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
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
                                ? (isAr
                                    ? 'الإبلاغ وحظر ${targetUserName ?? 'المستخدم'}'
                                    : 'Report & Block ${targetUserName ?? 'User'}')
                                : (isAr
                                    ? 'الإبلاغ عن ${targetUserName ?? 'المحتوى'}'
                                    : 'Report ${targetUserName ?? 'Content'}'),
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
                      isAr
                          ? 'تُراجع إدارة منصة إتقان البلاغات خلال 24 ساعة حفاظاً على بيئة تعليمية آمنة ومحترمة.'
                          : 'Etqan Administration reviews reports within 24 hours to keep our learning community safe and respectful.',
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
                      children: reportReasonsBilingual.map((item) {
                        final arVal = item['ar']!;
                        final label = isAr ? arVal : item['en']!;
                        final selected = selectedReason == arVal;
                        return ChoiceChip(
                          label: Text(
                            label,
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
                          onSelected: (_) => setModalState(() => selectedReason = arVal),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: isAr ? 'تفاصيل إضافية (اختياري)' : 'Additional details (optional)',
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
                          isAr
                              ? 'حظر ${targetUserName ?? 'هذا المستخدم'} وإخفاء محتواه فوراً'
                              : 'Block ${targetUserName ?? 'this user'} and hide their content immediately',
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
                                  } catch (_) {}
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  if (context.mounted) {
                                    AppFeedback.showSuccess(
                                      context,
                                      alsoBlock
                                          ? (isAr
                                              ? 'تم حظر المستخدم وإرسال البلاغ للإدارة للمراجعة.'
                                              : 'User blocked and report sent to administration.')
                                          : (isAr
                                              ? 'تم إرسال البلاغ بنجاح، شكراً لمساهمتك في أمان المجتمع.'
                                              : 'Report submitted successfully. Thank you for keeping Etqan safe.'),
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
                          alsoBlock
                              ? (isAr ? 'تأكيد الحظر وإرسال البلاغ' : 'Confirm Block & Report')
                              : (isAr ? 'إرسال البلاغ' : 'Submit Report'),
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
