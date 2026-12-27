// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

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
                    const _Shapes(),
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

/// One glyph for each language in its own shape; they grow in one after
/// the other.
class _Shapes extends StatelessWidget {
  const _Shapes();

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final shapes = <(String, Color, Color, ShapeBorder)>[
      (
        'あ',
        scheme.primary,
        scheme.onPrimary,
        const StarBorder(
          points: 8,
          innerRadiusRatio: 0.86,
          pointRounding: 0.6,
          valleyRounding: 0.4,
        ),
      ),
      (
        '한',
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        const CircleBorder(),
      ),
      (
        'ñ',
        context.x.accent,
        Colors.black87,
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      (
        'A',
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        const StarBorder(
          points: 4,
          innerRadiusRatio: 0.78,
          pointRounding: 0.6,
          valleyRounding: 0.4,
        ),
      ),
    ];
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (i, (glyph, color, ink, shape)) in shapes.indexed)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: still ? 1 : 0, end: 1),
              duration: Duration(milliseconds: 500 + i * 160),
              curve: Curves.easeOutBack,
              builder: (context, value, child) =>
                  Transform.scale(scale: value, child: child),
              child: Container(
                width: 72,
                height: 72,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: ShapeDecoration(color: color, shape: shape),
                child: Text(
                  glyph,
                  style: TextStyle(
                    color: ink,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
