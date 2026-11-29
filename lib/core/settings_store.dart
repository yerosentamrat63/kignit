import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage { en, am }

class SettingsStore extends ChangeNotifier {
  static const _langKey = 'kignit-lang';
  static const _themeKey = 'kignit-theme';

  AppLanguage _language = AppLanguage.en;
  ThemeMode _themeMode = ThemeMode.light;

  AppLanguage get language => _language;
  bool get isAmharic => _language == AppLanguage.am;
  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final langStr = prefs.getString(_langKey);
      if (langStr == 'am') {
        _language = AppLanguage.am;
      } else {
        _language = AppLanguage.en;
      }

      final themeStr = prefs.getString(_themeKey);
      if (themeStr == 'dark') {
        _themeMode = ThemeMode.dark;
      } else {
        _themeMode = ThemeMode.light;
      }
    } catch (_) {
      // Keep defaults on error.
    }
    notifyListeners();
  }

  Future<void> setLanguage(AppLanguage lang) async {
    if (_language == lang) return;
    _language = lang;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langKey, lang.name);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode == ThemeMode.dark ? 'dark' : 'light');
  }

  Future<void> toggleTheme() =>
      setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);
}
