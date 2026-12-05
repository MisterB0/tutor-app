import 'package:flutter/widgets.dart';

import '../data/local_learning_store.dart';
import 'app_localizations.dart';

/// Remembers the selected UI language. `system` follows the device locale.
class LanguageController extends ChangeNotifier {
  static const String _settingKey = 'language';

  AppLanguage _language = AppLanguage.system;
  bool _touched = false;

  AppLanguage get language => _language;

  /// Null means "let MaterialApp follow the device locale".
  Locale? get locale => _language.locale;

  /// Reads the saved language. Safe to call before the first frame; the app
  /// paints with the device language and switches when this finishes.
  Future<void> load() async {
    try {
      final store = await LocalLearningStore.open();
      final saved = await store.getSetting(_settingKey);
      if (_touched) return;
      final language = AppLanguage.fromCode(saved);
      if (language != _language) {
        _language = language;
        notifyListeners();
      }
    } catch (_) {
      // Keep following the device language.
    }
  }

  Future<void> select(AppLanguage language) async {
    _touched = true;
    if (language == _language) return;
    _language = language;
    notifyListeners();
    try {
      final store = await LocalLearningStore.open();
      await store.setSetting(_settingKey, language.code ?? 'system');
    } catch (_) {
      // The in-memory choice still applies for this session.
    }
  }
}
