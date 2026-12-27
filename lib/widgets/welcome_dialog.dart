// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'language_shapes.dart';

/// Shown once to learners who update to 2.0: what is new, with a few shapes in
/// the theme's colours.
Future<void> showWelcome(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => const Dialog.fullscreen(child: WelcomePage()),
);

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  static const _features = [
    (Icons.translate_rounded, 'Learn Korean, Spanish and English too'),
    (Icons.mic_rounded, 'Say words out loud and hear if they fit'),
    (Icons.notifications_rounded, 'Reminders that fit the time of day'),
    (Icons.emoji_events_rounded, 'Points, levels and badges'),
    (Icons.tablet_android_rounded, 'Made for tablets and sideways phones'),
    (Icons.auto_awesome_rounded, 'A new look with light and motion'),
    (Icons.bolt_rounded, 'The model only loads when you type'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                  children: [
                    const LanguageShapes(),
                    const SizedBox(height: 20),
                    Text(
                      l10n.t('Welcome to 2.0'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.primary,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 20),
                    for (final (icon, text) in _features)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          children: [
                            Icon(icon, color: scheme.primary),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                l10n.t(text),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(l10n.t('Continue')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
