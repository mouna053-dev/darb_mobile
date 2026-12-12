import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_colors.dart';

enum AppLanguage {
  english('en', 'English'),
  french('fr', 'Français'),
  arabic('ar', 'العربية');

  const AppLanguage(this.code, this.nativeName);

  final String code;
  final String nativeName;

  static AppLanguage fromCode(String? code) {
    for (final AppLanguage language in AppLanguage.values) {
      if (language.code == code) return language;
    }
    return AppLanguage.english;
  }
}

/// App-wide settings (theme and language), saved on the device.
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  static const String _themeKey = 'settings.theme';
  static const String _languageKey = 'settings.language';

  ThemeMode _themeMode = ThemeMode.light;
  AppLanguage _language = AppLanguage.english;

  ThemeMode get themeMode => _themeMode;
  AppLanguage get language => _language;
  bool get isRtl => _language == AppLanguage.arabic;

  /// Call once in main() before runApp().
  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? theme = prefs.getString(_themeKey);
      _themeMode = ThemeMode.values.firstWhere(
        (ThemeMode m) => m.name == theme,
        orElse: () => ThemeMode.light,
      );
      _language = AppLanguage.fromCode(prefs.getString(_languageKey));
    } catch (_) {
      // Keep defaults when storage is unavailable.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _save((SharedPreferences p) => p.setString(_themeKey, mode.name));
  }

  Future<void> setLanguage(AppLanguage language) async {
    if (language == _language) return;
    _language = language;
    notifyListeners();
    await _save(
      (SharedPreferences p) => p.setString(_languageKey, language.code),
    );
  }

  /// Removes everything stored on the device (used by "Delete account").
  Future<void> clear() async {
    _themeMode = ThemeMode.light;
    _language = AppLanguage.english;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (_) {}
  }

  Future<void> _save(Future<bool> Function(SharedPreferences) write) async {
    try {
      await write(await SharedPreferences.getInstance());
    } catch (_) {}
  }

  /// Translates [key] to the current language (English as fallback).
  String tr(String key) =>
      _strings[_language]?[key] ?? _strings[AppLanguage.english]![key] ?? key;

  static const Map<AppLanguage, Map<String, String>>
  _strings = <AppLanguage, Map<String, String>>{
    AppLanguage.english: <String, String>{
      'settings': 'Settings',
      'appearance': 'Appearance',
      'theme_system': 'System',
      'theme_light': 'Light',
      'theme_dark': 'Dark',
      'language': 'Language',
      'about': 'About DARB',
      'about_tagline': 'DARB – Your journey, made easier.',
      'about_body':
          'Say goodbye to waiting and wasted time. Enjoy safer, easier, and '
          'smarter transportation.\n\n'
          'Less worry, more time for your future!',
      'account': 'Account',
      'delete_account': 'Delete account',
      'delete_title': 'Delete your account?',
      'delete_body':
          'This will permanently remove your account and your data. '
          'This action cannot be undone.',
      'cancel': 'Cancel',
      'delete': 'Delete',
      'delete_failed': 'Could not delete the account. Please try again.',
    },
    AppLanguage.french: <String, String>{
      'settings': 'Paramètres',
      'appearance': 'Apparence',
      'theme_system': 'Système',
      'theme_light': 'Clair',
      'theme_dark': 'Sombre',
      'language': 'Langue',
      'about': 'À propos de DARB',
      'about_tagline': 'DARB – Votre trajet, en toute simplicité.',
      'about_body':
          'Dites adieu à l’attente et au temps perdu. Profitez d’un transport '
          'plus sûr, plus simple et plus intelligent.\n\n'
          'Moins de soucis, plus de temps pour votre avenir !',
      'account': 'Compte',
      'delete_account': 'Supprimer le compte',
      'delete_title': 'Supprimer votre compte ?',
      'delete_body':
          'Votre compte et vos données seront supprimés définitivement. '
          'Cette action est irréversible.',
      'cancel': 'Annuler',
      'delete': 'Supprimer',
      'delete_failed': 'Impossible de supprimer le compte. Réessayez.',
    },
    AppLanguage.arabic: <String, String>{
      'settings': 'الإعدادات',
      'appearance': 'المظهر',
      'theme_system': 'النظام',
      'theme_light': 'فاتح',
      'theme_dark': 'داكن',
      'language': 'اللغة',
      'about': 'عن درب',
      'about_tagline': 'DARB – رحلتك، بكل سهولة.',
      'about_body':
          'ودّع الانتظار وضياع الوقت. استمتع بنقل أكثر أماناً وسهولة وذكاءً.\n\n'
          'قلق أقل، ووقت أكثر لمستقبلك!',
      'account': 'الحساب',
      'delete_account': 'حذف الحساب',
      'delete_title': 'حذف حسابك؟',
      'delete_body':
          'سيتم حذف حسابك وبياناتك نهائياً. لا يمكن التراجع عن هذا الإجراء.',
      'cancel': 'إلغاء',
      'delete': 'حذف',
      'delete_failed': 'تعذّر حذف الحساب. حاول مرة أخرى.',
    },
  };
}

class AppTheme {
  const AppTheme._();

  /// Dark theme. Keep using your current theme as the light one.
  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF0A1A30),
    colorScheme: const ColorScheme.dark(
      primary: AppColors.lightBlue,
      secondary: AppColors.orange,
      surface: Color(0xFF132A4A),
      onSurface: AppColors.white,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.navy,
      foregroundColor: AppColors.white,
      elevation: 0,
    ),
  );
}
