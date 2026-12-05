import 'package:flutter/services.dart';

/// Central place for tactile feedback. Respects the user's Haptic Feedback
/// setting and keeps the strengths consistent across the app.
class Haptics {
  Haptics._();

  static bool enabled = true;

  static void tap() {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void select() {
    if (enabled) HapticFeedback.selectionClick();
  }

  static void success() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  static void tool() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  static void warning() {
    if (enabled) HapticFeedback.heavyImpact();
  }
}
