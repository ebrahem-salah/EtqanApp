import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageProvider extends ChangeNotifier {
  static const String _prefKey = 'app_language';

  Locale _locale = const Locale('ar', 'SA');
  Locale get locale => _locale;

  bool get isArabic => _locale.languageCode == 'ar';
  String get languageCode => _locale.languageCode;

  LanguageProvider() {
    _loadSavedLanguage();
  }

  Future<void> _loadSavedLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'en') {
        _locale = const Locale('en', 'US');
        notifyListeners();
      } else if (saved == 'ar') {
        _locale = const Locale('ar', 'SA');
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setLanguage(String code) async {
    final normalized = code.toLowerCase() == 'en' ? 'en' : 'ar';
    if (_locale.languageCode == normalized) return;
    _locale = normalized == 'en' ? const Locale('en', 'US') : const Locale('ar', 'SA');
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, normalized);
    } catch (_) {}
  }

  String tr(String ar, String en) => isArabic ? ar : en;

  static const Map<String, String> _sectionTranslations = {
    'القرآن الكريم': 'Holy Quran',
    'السنة النبوية': 'Prophetic Sunnah',
    'مقرأة إهداء الثواب': 'Reward Dedication',
    'تعليم الحروف والقاعدة النورانية': 'Alphabet & Nourania',
    'المكتبة الإلكترونية': 'Digital Library',
    'قسم الفقه': 'Islamic Fiqh',
    'المرأة المسلمة': 'Muslim Woman',
    'الطفل المسلم': 'Muslim Child',
    'قسم الابتهال': 'Supplications & Ibtihal',
    'المسابقات الدينية': 'Islamic Competitions',
    'الشهادات والإجازات': 'Certificates & Ijazat',
    'الإذاعات الإسلامية': 'Islamic Radios',
    'الأئمة والمؤذنون': 'Imams & Muezzins',
    'المتطوعون في المنصة': 'Platform Volunteers',
    'التفسير والحديث': 'Tafsir & Hadith',
    'الفتاوى': 'Islamic Fatwas',
    'الرقية الشرعية': 'Ruqyah',
    'العلوم الشرعية الأخرى': 'Other Islamic Sciences',
    'الدورات العلمية': 'Islamic Courses',
    'الأذكار والأدعية': 'Azkar & Duas',
  };

  String translateSection(String arTitle) {
    if (isArabic) return arTitle;
    return _sectionTranslations[arTitle] ?? arTitle;
  }
}
