// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One glyph for each language in its own shape; they grow in one after the
/// other and follow the theme's colours.
class LanguageShapes extends StatelessWidget {
  const LanguageShapes({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    StarBorder star(double points, double inner) => StarBorder(
      points: points,
      innerRadiusRatio: inner,
      pointRounding: 0.6,
      valleyRounding: 0.4,
    );
    final shapes = <(String, Color, Color, ShapeBorder)>[
      ('あ', scheme.primary, scheme.onPrimary, star(8, 0.86)),
      (
        '한',
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        const CircleBorder(),
      ),
      (
        'ñ',
        context.x.accent,
        ThemeData.estimateBrightnessForColor(context.x.accent) ==
                Brightness.dark
            ? Colors.white
            : Colors.black87,
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      ('A', scheme.primaryContainer, scheme.onPrimaryContainer, star(4, 0.78)),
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
