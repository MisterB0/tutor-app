import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/l10n/app_localizations.dart';
import 'package:tutor_app/l10n/translations.dart';

void main() {
  group('language resolution', () {
    test('matches plain language codes', () {
      expect(AppLanguage.resolve(const Locale('de')), AppLanguage.german);
      expect(
        AppLanguage.resolve(const Locale('ja', 'JP')),
        AppLanguage.japanese,
      );
      expect(
        AppLanguage.resolve(const Locale('pt', 'BR')),
        AppLanguage.portuguese,
      );
    });

    test('splits Chinese by script and region', () {
      expect(
        AppLanguage.resolve(const Locale('zh', 'CN')),
        AppLanguage.chineseSimplified,
      );
      expect(
        AppLanguage.resolve(const Locale('zh', 'TW')),
        AppLanguage.chineseTraditional,
      );
      expect(
        AppLanguage.resolve(
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ),
        AppLanguage.chineseTraditional,
      );
    });

    test('falls back to English for unsupported locales', () {
      expect(AppLanguage.resolve(const Locale('sv')), AppLanguage.english);
    });

    test('codes round-trip through fromCode', () {
      for (final language in AppLanguage.values) {
        expect(AppLanguage.fromCode(language.code), language);
      }
      expect(AppLanguage.fromCode(null), AppLanguage.system);
      expect(AppLanguage.fromCode('system'), AppLanguage.system);
      expect(AppLanguage.fromCode('xx'), AppLanguage.system);
    });
  });

  group('translations', () {
    test('translate known English keys', () {
      expect(
        AppLocalizations.forLanguage(AppLanguage.german).t('Menu'),
        'Menü',
      );
      expect(
        AppLocalizations.forLanguage(AppLanguage.japanese).t('Flashcards'),
        'フラッシュカード',
      );
      expect(
        AppLocalizations.forLanguage(AppLanguage.chineseTraditional).t('Dark'),
        '深色',
      );
    });

    test('unknown keys fall back to readable English', () {
      const key = 'This key has no translation yet.';
      for (final language in AppLanguage.values) {
        expect(AppLocalizations.forLanguage(language).t(key), key);
      }
    });

    test('placeholders are substituted after translation', () {
      final german = AppLocalizations.forLanguage(AppLanguage.german);
      expect(german.t('{count} due', {'count': 7}), '7 fällig');
      expect(
        german.t('Delete “{title}”?', {'title': 'Reise'}),
        '„Reise“ löschen?',
      );
    });

    test('every language map has the same keys', () {
      final english = appTranslations['en']!;
      expect(english, isEmpty, reason: 'English is the fallback key itself');
      final base = appTranslations['de']!.keys.toSet();
      expect(base, isNotEmpty);
      for (final entry in appTranslations.entries) {
        if (entry.key == 'en') continue;
        expect(
          entry.value.keys.toSet(),
          base,
          reason: '${entry.key} is out of sync',
        );
      }
    });

    test('every translation is non-empty and keeps placeholders', () {
      final placeholder = RegExp(r'\{[a-zA-Z]+\}');
      for (final entry in appTranslations.entries) {
        if (entry.key == 'en') continue;
        for (final translation in entry.value.entries) {
          expect(
            translation.value.trim(),
            isNotEmpty,
            reason: '${entry.key}: "${translation.key}" is blank',
          );
          final expected = placeholder
              .allMatches(translation.key)
              .map((m) => m.group(0)!)
              .toSet();
          final actual = placeholder
              .allMatches(translation.value)
              .map((m) => m.group(0)!)
              .toSet();
          expect(
            actual,
            containsAll(expected),
            reason:
                '${entry.key}: "${translation.key}" is missing a placeholder',
          );
        }
      }
    });

    test('system language renders English', () {
      final localizations = AppLocalizations.forLanguage(AppLanguage.system);
      expect(localizations.language, AppLanguage.english);
      expect(localizations.t('Settings'), 'Settings');
    });
  });
}
