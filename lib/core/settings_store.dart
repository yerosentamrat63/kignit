import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'instrument.dart';

enum AppLanguage { en, am }

class SettingsStore extends ChangeNotifier {
  static const _langKey = 'kignit-lang';
  static const _themeKey = 'kignit-theme';
  static const _instrumentKey = 'kignit-instrument';
  static const _onboardingKey = 'kignit-onboarding-seen';
  static String _coachKey(String tabName) => 'kignit-coach-$tabName';

  AppLanguage _language = AppLanguage.en;
  ThemeMode _themeMode = ThemeMode.light;
  // Begena first, so nothing disappears for people who already use the library.
  Instrument _instrument = Instrument.begena;
  bool _onboardingSeen = false;
  final Set<String> _seenCoaches = {};

  AppLanguage get language => _language;
  bool get isAmharic => _language == AppLanguage.am;
  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;
  Instrument get instrument => _instrument;
  bool get onboardingSeen => _onboardingSeen;

  bool isCoachSeen(String tabName) => _seenCoaches.contains(tabName);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final langStr = prefs.getString(_langKey);
      _language = langStr == 'am' ? AppLanguage.am : AppLanguage.en;

      final themeStr = prefs.getString(_themeKey);
      _themeMode = themeStr == 'dark' ? ThemeMode.dark : ThemeMode.light;

      _instrument = Instrument.values
              .asNameMap()[prefs.getString(_instrumentKey)] ??
          Instrument.begena;

      _onboardingSeen = prefs.getBool(_onboardingKey) ?? false;
      for (final tab in const [
        'detector',
        'library',
        'scales',
        'tuner',
        'history',
      ]) {
        if (prefs.getBool(_coachKey(tab)) ?? false) {
          _seenCoaches.add(tab);
        }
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

  Future<void> setInstrument(Instrument instrument) async {
    if (_instrument == instrument) return;
    _instrument = instrument;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_instrumentKey, instrument.name);
  }

  Future<void> completeOnboarding() async {
    if (_onboardingSeen) return;
    _onboardingSeen = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, true);
  }

  Future<void> markCoachSeen(String tabName) async {
    if (_seenCoaches.contains(tabName)) return;
    _seenCoaches.add(tabName);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_coachKey(tabName), true);
  }
}
