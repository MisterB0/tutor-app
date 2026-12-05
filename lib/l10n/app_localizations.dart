import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'translations.dart';

/// Languages the app can display. English text doubles as the translation key,
/// so a missing entry always falls back to readable English instead of a blank
/// label or a raw key.
enum AppLanguage {
  system(null, 'System default', 'System default'),
  english('en', 'English', 'English'),
  german('de', 'Deutsch', 'German'),
  spanish('es', 'Español', 'Spanish'),
  french('fr', 'Français', 'French'),
  italian('it', 'Italiano', 'Italian'),
  portuguese('pt', 'Português', 'Portuguese'),
  russian('ru', 'Русский', 'Russian'),
  japanese('ja', '日本語', 'Japanese'),
  korean('ko', '한국어', 'Korean'),
  chineseSimplified('zh', '简体中文', 'Chinese (Simplified)'),
  chineseTraditional('zh-Hant', '繁體中文', 'Chinese (Traditional)');

  const AppLanguage(this.code, this.nativeName, this.englishName);

  /// Null for [system], which follows the device language.
  final String? code;
  final String nativeName;
  final String englishName;

  Locale? get locale {
    switch (this) {
      case AppLanguage.system:
        return null;
      case AppLanguage.chineseSimplified:
        return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans');
      case AppLanguage.chineseTraditional:
        return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
      default:
        return Locale(code!);
    }
  }

  static AppLanguage fromCode(String? value) {
    if (value == null || value.isEmpty || value == 'system') {
      return AppLanguage.system;
    }
    for (final language in AppLanguage.values) {
      if (language.code == value) return language;
    }
    return AppLanguage.system;
  }

  /// Picks the closest supported language for a platform locale.
  static AppLanguage resolve(Locale locale) {
    final code = locale.languageCode.toLowerCase();
    if (code == 'zh') {
      final script = locale.scriptCode?.toLowerCase();
      final country = locale.countryCode?.toUpperCase();
      if (script == 'hant' ||
          country == 'TW' ||
          country == 'HK' ||
          country == 'MO') {
        return AppLanguage.chineseTraditional;
      }
      return AppLanguage.chineseSimplified;
    }
    for (final language in AppLanguage.values) {
      if (language.code == code) return language;
    }
    return AppLanguage.english;
  }

  static const List<Locale> supportedLocales = [
    Locale('en'),
    Locale('de'),
    Locale('es'),
    Locale('fr'),
    Locale('it'),
    Locale('pt'),
    Locale('ru'),
    Locale('ja'),
    Locale('ko'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];
}

/// Tiny translation layer. Values are keyed by their English text, which keeps
/// the call sites readable and gives every language an English fallback.
class AppLocalizations {
  const AppLocalizations._(this.language);

  final AppLanguage language;

  static const AppLocalizationsDelegate delegate = AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations.forLocale(
          Localizations.maybeLocaleOf(context) ?? const Locale('en'),
        );
  }

  static AppLocalizations forLocale(Locale locale) =>
      AppLocalizations._(AppLanguage.resolve(locale));

  static AppLocalizations forLanguage(AppLanguage language) =>
      AppLocalizations._(
        language == AppLanguage.system ? AppLanguage.english : language,
      );

  String t(String key, [Map<String, Object?> args = const {}]) {
    var value = appTranslations[language.code]?[key] ?? key;
    for (final entry in args.entries) {
      value = value.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return value;
  }

  /// Picks the singular or plural template and fills in `{count}`.
  ///
  /// Each language can translate the two templates independently, which keeps
  /// word order and plural rules natural instead of gluing English suffixes on.
  String count(String singular, String plural, int value) =>
      t(value == 1 ? singular : plural, {'count': value});
}

class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(AppLocalizations.forLocale(locale));

  @override
  bool shouldReload(AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
