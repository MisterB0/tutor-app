import 'package:flutter/services.dart';

/// Short tone for a right or wrong answer. Android only; silent elsewhere.
abstract final class AnswerSound {
  static void play(bool correct) {
    const MethodChannel(
      'app.tutor/app',
    ).invokeMethod<void>('answerSound', correct).ignore();
  }
}
