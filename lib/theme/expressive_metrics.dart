// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Central radii, spacings, and typography metrics for Expressive M3 components.
abstract final class ExpressiveMetrics {
  // --- Eckenradien ---
  static const double radiusS = 12.0;
  static const double radiusM = 16.0;
  static const double radiusL = 22.0;
  static const double radiusXL = 28.0;
  static const double radiusPill = 45.0;

  static const BorderRadius borderRadiusS = BorderRadius.all(Radius.circular(radiusS));
  static const BorderRadius borderRadiusM = BorderRadius.all(Radius.circular(radiusM));
  static const BorderRadius borderRadiusL = BorderRadius.all(Radius.circular(radiusL));
  static const BorderRadius borderRadiusXL = BorderRadius.all(Radius.circular(radiusXL));
  static const BorderRadius borderRadiusPill = BorderRadius.all(Radius.circular(radiusPill));

  // --- Abstände / Spacings ---
  static const double spacingXS = 4.0;
  static const double spacingS = 8.0;
  static const double spacingM = 12.0;
  static const double spacingL = 16.0;
  static const double spacingXL = 24.0;
  static const double spacingXXL = 32.0;

  // --- Touch Target ---
  static const double minTouchTarget = 48.0;

  // --- Seiten-Layout ---
  /// Horizontaler Standardabstand für Story-Mode-Seiten.
  static const double pageHorizontal = 20.0;

  /// Standard-Seitenrand für scrollbare Inhalte.
  static const EdgeInsets pagePadding = EdgeInsets.symmetric(
    horizontal: pageHorizontal,
  );

  /// Innenabstand für Bottom-Sheets.
  static const EdgeInsets sheetPadding = EdgeInsets.fromLTRB(
    pageHorizontal,
    12,
    pageHorizontal,
    pageHorizontal,
  );

  // --- Standard Text-Styles ---
  static TextStyle titleLarge(BuildContext context) {
    final x = ExpressiveColors.of(context);
    return TextStyle(
      color: x.ink,
      fontSize: 24,
      fontWeight: FontWeight.w800,
    );
  }

  static TextStyle titleMedium(BuildContext context) {
    final x = ExpressiveColors.of(context);
    return TextStyle(
      color: x.ink,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
  }

  static TextStyle bodyLarge(BuildContext context) {
    final x = ExpressiveColors.of(context);
    return TextStyle(
      color: x.ink,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    );
  }

  static TextStyle bodyMedium(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextStyle(
      color: scheme.onSurfaceVariant,
      fontSize: 14,
      fontWeight: FontWeight.w500,
    );
  }

  static TextStyle subtitle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextStyle(
      color: scheme.onSurfaceVariant,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
  }

  static TextStyle caption(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextStyle(
      color: scheme.onSurfaceVariant,
      fontSize: 11,
      fontWeight: FontWeight.w600,
    );
  }
}
