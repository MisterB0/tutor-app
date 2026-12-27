import 'package:flutter/services.dart';

/// Short tones: a right or wrong answer, and the end of onboarding. Android
/// only; silent elsewhere.
abstract final class AnswerSound {
  static void play(bool correct) {
    const MethodChannel(
      'app.tutor/app',
    ).invokeMethod<void>('answerSound', correct).ignore();
  }

  static void finale() {
    const MethodChannel(
      'app.tutor/app',
    ).invokeMethod<void>('finaleSound').ignore();
  }
}
