// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';

/// The daily notifications, each with its own switch and time.
enum ReminderKind { due, streak, goal }

/// The reminders as Android stores them.
class ReminderChannel {
  static const MethodChannel _channel = MethodChannel('app.tutor/reminder');

  /// `null` where there is no reminder, as in tests and on desktop.
  static Future<({bool enabled, TimeOfDay time})?> load([
    ReminderKind kind = ReminderKind.due,
  ]) async {
    try {
      final value = await _channel.invokeMapMethod<String, Object?>('get', {
        'kind': kind.name,
      });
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

  /// `flashcards` or `streak` when a notification was tapped, otherwise null.
  static Future<String?> takeOpened() async {
    try {
      return await _channel.invokeMethod<String>('takeOpened');
    } on MissingPluginException {
      return null;
    }
  }

  /// Returns `false` when notifications are not allowed.
  static Future<bool> save(
    BuildContext context, {
    required bool enabled,
    required TimeOfDay time,
    ReminderKind kind = ReminderKind.due,
  }) async {
    final l10n = context.l10n;
    final (title, body) = switch (kind) {
      ReminderKind.due => ('Time to review', 'Flashcards due: {count}'),
      ReminderKind.streak => (
        'Your streak ends tonight',
        'Learn something today to keep your streak. Days so far: {count}',
      ),
      ReminderKind.goal => ('Daily goal', 'XP still to go today: {count}'),
    };
    return await _channel.invokeMethod<bool>('set', {
          'kind': kind.name,
          'enabled': enabled,
          'hour': time.hour,
          'minute': time.minute,
          'title': l10n.t(title),
          // Filled in by Android when the notification is shown.
          'body': l10n.t(body, {'count': '{count}'}),
        }) ??
        false;
  }
}

/// Offers the daily reminder during onboarding. Empty where there is none.
class ReminderCard extends StatefulWidget {
  const ReminderCard({super.key});

  @override
  State<ReminderCard> createState() => _ReminderCardState();
}

class _ReminderCardState extends State<ReminderCard> {
  bool _available = false;
  bool _enabled = false;
  bool _denied = false;
  TimeOfDay _time = const TimeOfDay(hour: 18, minute: 0);

  @override
  void initState() {
    super.initState();
    ReminderChannel.load().then((value) {
      if (value == null || !mounted) return;
      setState(() {
        _available = true;
        _enabled = value.enabled;
        _time = value.time;
      });
    });
  }

  Future<void> _save(bool enabled, TimeOfDay time) async {
    setState(() {
      _enabled = enabled;
      _time = time;
      _denied = false;
    });
    final allowed = await ReminderChannel.save(
      context,
      enabled: enabled,
      time: time,
    );
    if (!allowed && mounted) {
      setState(() {
        _enabled = false;
        _denied = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              title: Text(context.l10n.t('Daily reminder')),
              subtitle: _denied
                  ? Text(
                      context.l10n.t('Allow notifications to get reminders.'),
                    )
                  : null,
              value: _enabled,
              onChanged: (value) => _save(value, _time),
            ),
            if (_enabled)
              ListTile(
                title: Text(context.l10n.t('Reminder time')),
                trailing: Text(_time.format(context)),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _time,
                  );
                  if (picked != null && mounted) await _save(true, picked);
                },
              ),
          ],
        ),
      ),
    );
  }
}
