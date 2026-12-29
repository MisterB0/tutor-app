import 'dart:math' as math;

import '../data/local_learning_store.dart';
import '../study/spaced_repetition.dart';
import 'kana_data.dart';

/// Spaced-repetition modes stored in `kana_progress.mode`.
abstract final class KanaModes {
  /// Recognising a character (multiple choice).
  static const String recognize = 'recognize';

  /// Picking a character after hearing its sound.
  static const String listening = 'listening';

  /// Reproducing a character by drawing it.
  static const String write = 'write';
}

enum KanaQuestionType { charToRomaji, romajiToChar, audioToChar }

class KanaQuestion {
  const KanaQuestion({
    required this.target,
    required this.type,
    required this.options,
    required this.correctIndex,
  });

  final Kana target;
  final KanaQuestionType type;
  final List<String> options;
  final int correctIndex;
}

class KanaSessionItem {
  KanaSessionItem({required this.question, this.isRepeat = false})
    : isFirstAttemptCorrect = !isRepeat;

  final KanaQuestion question;

  /// Asked again after a wrong answer: no longer a first try.
  final bool isRepeat;
  int attempts = 0;
  bool isFirstAttemptCorrect;
  bool isCompleted = false;
}

class KanaUnlockStatus {
  const KanaUnlockStatus({
    required this.unlockedRowIds,
    required this.masteredRatioPerRow,
  });

  final Set<String> unlockedRowIds;
  final Map<String, double> masteredRatioPerRow;

  bool isRowUnlocked(String rowId) => unlockedRowIds.contains(rowId);
}

abstract final class KanaSessionManager {
  /// Share of a row that has to be mastered before the next row opens.
  static const double unlockThreshold = 0.8;

  /// Computes unlock status for the given [script] based on current progress.
  ///
  /// The first row ('a') is always open. The next row opens when at least 80%
  /// of the current row's items in 'recognize' mode have intervalDays >= 1.
  /// Rows unlock in order: a locked row stops the chain, so progress in a later
  /// row can never open the row after it.
  static KanaUnlockStatus computeUnlockStatus({
    required KanaScript script,
    required Map<String, KanaProgress> progressMap,
  }) {
    final unlocked = <String>{};
    final ratios = <String, double>{};
    var chainOpen = true;

    final rows = KanaData.rowsFor(script);
    // The first row of every script is open.
    unlocked.add(rows.first.id);
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final kanaInRow = KanaData.forRow(row.id, script);
      if (kanaInRow.isEmpty) continue;

      var mastered = 0;
      for (final k in kanaInRow) {
        final p = progressMap['${k.char}-${KanaModes.recognize}'];
        if (p != null && p.isMastered) {
          mastered++;
        }
      }
      final ratio = mastered / kanaInRow.length;
      ratios[row.id] = ratio;

      if (!chainOpen) continue;
      if (ratio >= unlockThreshold && i + 1 < rows.length) {
        unlocked.add(rows[i + 1].id);
      } else if (ratio < unlockThreshold) {
        chainOpen = false;
      }
    }

    return KanaUnlockStatus(
      unlockedRowIds: unlocked,
      masteredRatioPerRow: ratios,
    );
  }

  /// Maps the number of failed attempts while writing a character to an SM-2
  /// rating: a clean character is "good", one slip is "hard" and two or more
  /// slips send the character back ("again").
  static ReviewRating writeRatingForErrors(int errors) {
    if (errors <= 0) return ReviewRating.good;
    if (errors == 1) return ReviewRating.hard;
    return ReviewRating.again;
  }

  /// Builds a randomized quiz session for the target [items].
  ///
  /// Options (wrong answers) are drawn from already unlocked rows in [script],
  /// falling back to the whole script and finally to placeholder text so a
  /// question always has four distinct options.
  static List<KanaSessionItem> createQuizSession({
    required List<Kana> items,
    required KanaScript script,
    required Set<String> unlockedRowIds,
    math.Random? random,
  }) {
    final rand = random ?? math.Random();
    final allInScript = KanaData.forScript(script);
    final unlocked = allInScript
        .where((k) => unlockedRowIds.contains(k.rowId))
        .toList();

    final sessionItems = <KanaSessionItem>[];

    // A kanji reading fits several characters, so kanji are not asked by ear.
    final types = [
      for (final type in KanaQuestionType.values)
        if (script != KanaScript.kanji || type != KanaQuestionType.audioToChar)
          type,
    ];
    for (final target in items) {
      final type = types[rand.nextInt(types.length)];

      final isCharTarget =
          type == KanaQuestionType.romajiToChar ||
          type == KanaQuestionType.audioToChar;
      final correctAnswer = isCharTarget ? target.char : target.romaji;

      final selectedDistractors = <String>[];
      void collect(Iterable<Kana> pool) {
        final shuffled =
            pool
                .where(
                  (k) => k.char != target.char && k.romaji != target.romaji,
                )
                .toList()
              ..shuffle(rand);
        for (final d in shuffled) {
          if (selectedDistractors.length >= 3) return;
          final value = isCharTarget ? d.char : d.romaji;
          if (value == correctAnswer || selectedDistractors.contains(value)) {
            continue;
          }
          selectedDistractors.add(value);
        }
      }

      collect(unlocked);
      if (selectedDistractors.length < 3) collect(allInScript);

      var filler = 1;
      while (selectedDistractors.length < 3) {
        final value = '—$filler';
        if (value != correctAnswer && !selectedDistractors.contains(value)) {
          selectedDistractors.add(value);
        }
        filler++;
      }

      final options = [...selectedDistractors, correctAnswer]..shuffle(rand);
      final correctIndex = options.indexOf(correctAnswer);

      sessionItems.add(
        KanaSessionItem(
          question: KanaQuestion(
            target: target,
            type: type,
            options: options,
            correctIndex: correctIndex,
          ),
        ),
      );
    }

    return sessionItems;
  }
}
