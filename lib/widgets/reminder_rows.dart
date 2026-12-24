// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';

/// The daily reminder as Android stores it.
class ReminderChannel {
  static const MethodChannel _channel = MethodChannel('app.tutor/reminder');

  /// `null` where there is no reminder, as in tests and on desktop.
  static Future<({bool enabled, TimeOfDay time})?> load() async {
    try {
      final value = await _channel.invokeMapMethod<String, Object?>('get');
      if (value == null) return null;
      return (
        enabled: value['enabled'] == true,
        time: TimeOfDay(
          hour: value['hour'] as int? ?? 18,
          minute: value['minute'] as int? ?? 0,
        ),
      );
    } on MissingPluginException {
      return null;
    }
  }

  /// Returns `false` when notifications are not allowed.
  static Future<bool> save(
    BuildContext context, {
    required bool enabled,
    required TimeOfDay time,
  }) async {
    final l10n = context.l10n;
    return await _channel.invokeMethod<bool>('set', {
          'enabled': enabled,
          'hour': time.hour,
          'minute': time.minute,
          'title': l10n.t('Time to review'),
          // Filled in by Android when the notification is shown.
          'body': l10n.t('Flashcards due: {count}', {'count': '{count}'}),
        }) ??
        false;
  }
}
