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

  /// What the study reminder says: two lines for the morning, midday,
  /// afternoon, evening and night, in that order.
  static const _dailyLines = [
    'Good morning! Start the day with a lesson?',
    'A few words with your coffee?',
    'Time for a break with a quick lesson?',
    'Five minutes over lunch?',
    'Your words are waiting.',
    'A quick round this afternoon?',
    'End the day with a lesson?',
    'Still time for a few cards tonight.',
    'One more lesson before bed?',
    'Five quiet minutes before you sleep?',
  ];

  /// Sets the alarms again and renews their texts. Android drops alarms when
  /// it force stops an app, and the language may have changed.
  static Future<void> refresh(BuildContext context) async {
    for (final kind in ReminderKind.values) {
      final value = await load(kind);
      if (value == null || !value.enabled || !context.mounted) continue;
      await save(context, enabled: true, time: value.time, kind: kind);
    }
  }

  /// `flashcards`, `streak` or `path` when a notification was tapped, otherwise null.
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
      ReminderKind.due => ('Daily reminder', 'Flashcards due: {count}'),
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
          if (kind == ReminderKind.due) ...{
            'idle': l10n.t('A short lesson is enough.'),
            'lines': [for (final line in _dailyLines) l10n.t(line)],
          },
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
