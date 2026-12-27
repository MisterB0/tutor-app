// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../path/path_progress.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';

/// Hands the home screen widgets what only the app knows: texts, theme colours,
/// today's characters and the next lesson. Streak, XP and due cards they read
/// from the database themselves, so those stay right while the app is closed.
abstract final class HomeWidgets {
  static const _channel = MethodChannel('app.tutor/app');

  static const _texts = [
    'Learn',
    'Daily goal',
    'Daily goal reached',
    'One more lesson before bed?',
    '{xp} of {goal} XP',
    '{count} cards',
    'Lesson {index} of {total}',
    'Chat',
    'Learning path',
    'Flashcards',
    'Dictionary',
    'Widget settings',
    'Design',
    'Like the app',
    'Own colours',
    'Brightness',
    'System',
    'Light',
    'Dark',
    'Transparency',
    'Background',
    'Accent',
    'Text',
    'Save',
  ];

  static Map<String, Object?> data({
    required AppLocalizations l10n,
    required AppThemeId theme,
    required AppAppearance appearance,
    required LearningLanguage learning,
    required List<(String, String)> characters,
    required PathSnapshot? path,
  }) {
    final next = path?.current;
    final unit = next == null ? null : path!.unitSnapshotFor(next.node.unitId);
    final word = next?.node.lesson?.words.firstOrNull?.writing;
    return {
      'db': learning.isJapanese
          ? 'tutor_learning.db'
          : 'tutor_learning_${learning.code}.db',
      'texts': {for (final key in _texts) key: l10n.t(key)},
      'theme': theme.name,
      'appearance': appearance.name,
      'themes': [
        for (final id in AppThemeId.values)
          {
            'id': id.name,
            'name': id.label,
            'light': _colors(AppThemes.palette(id, Brightness.light)),
            'dark': _colors(AppThemes.palette(id, Brightness.dark)),
          },
      ],
      'characters': [
        for (final (char, meaning) in characters) '$char\t$meaning',
      ],
      'lesson': next == null || unit == null
          ? null
          : {
              'title': next.node.title,
              'glyph': String.fromCharCodes(
                (word ?? next.node.title).runes.take(1),
              ),
              'index':
                  unit.nodes.indexWhere((n) => n.node.id == next.node.id) + 1,
              'total': unit.nodes.length,
            },
    };
  }

  /// The order the Kotlin side reads them in.
  static List<int> _colors(AppPalette p) => [
    p.tile.toARGB32(),
    p.ink.toARGB32(),
    p.primary.toARGB32(),
    p.onPrimary.toARGB32(),
    p.secondary.toARGB32(),
    p.onSecondary.toARGB32(),
    p.tileAlt.toARGB32(),
    p.accent.toARGB32(),
  ];

  static Future<void> push(Map<String, Object?> data) async {
    try {
      await _channel.invokeMethod<void>('widgets', data);
    } on MissingPluginException {
      // No home screen here (tests, desktop).
    }
  }
}
