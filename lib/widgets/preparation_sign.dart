// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../theme/app_theme.dart';
import 'expressive_components.dart';

/// Text for [preparation], or null when there is nothing to say.
String? preparationLabel(BuildContext context, PathPreparation preparation) =>
    switch (preparation) {
      PathPreparation.none => null,
      PathPreparation.waiting => context.l10n.t(
        'Personal sentences are planned',
      ),
      PathPreparation.writing => context.l10n.t(
        'Personal sentences are being written',
      ),
      PathPreparation.ready => context.l10n.t('Personal sentences are ready'),
    };

/// Small round sign for how far the personal text of a lesson is: a clock
/// while it waits, a breathing pencil while it is written, a check when ready.
class PreparationSign extends StatelessWidget {
  const PreparationSign({required this.preparation, super.key});

  final PathPreparation preparation;

  static const double size = 24;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final ready = preparation == PathPreparation.ready;
    final foreground = ready ? scheme.onSecondary : scheme.onSurfaceVariant;
    Widget icon(IconData data) => Icon(data, size: 13, color: foreground);
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: preparation == PathPreparation.none
          ? const SizedBox.square(dimension: size)
          : Container(
              key: ValueKey(preparation),
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: ready ? scheme.secondary : x.tile,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.surface, width: 2),
              ),
              child: switch (preparation) {
                PathPreparation.waiting => icon(Icons.schedule_rounded),
                PathPreparation.writing => Breathing(
                  child: icon(Icons.edit_rounded),
                ),
                _ => icon(Icons.check_rounded),
              },
            ),
    );
  }
}
