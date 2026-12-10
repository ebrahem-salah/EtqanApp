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
}
