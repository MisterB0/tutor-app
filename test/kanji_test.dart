import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/kana/kana_data.dart';
import 'package:tutor_app/kana/kana_session.dart';
import 'package:tutor_app/kana/kanji_data.dart';

void main() {
  test('every kanji has strokes, a reading and meanings of its own', () {
    final strokes =
        jsonDecode(File('assets/kana/kanji_strokes.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(kanjiList.length, 100);
    expect(strokes.keys.toSet(), {for (final kanji in kanjiList) kanji.char});
    for (final text in [
      [for (final kanji in kanjiList) kanji.english],
      [for (final kanji in kanjiList) kanji.german],
    ]) {
      expect(text.toSet().length, 100);
    }
    expect(KanaData.kanjiRows.length, 20);
    expect(kanjiList.first.spoken, 'ひと');
  });

  test('kanji are never asked by ear and open row by row', () {
    final unlock = KanaSessionManager.computeUnlockStatus(
      script: KanaScript.kanji,
      progressMap: const {},
    );
    expect(unlock.unlockedRowIds, {'k1'});
    final session = KanaSessionManager.createQuizSession(
      items: kanjiList,
      script: KanaScript.kanji,
      unlockedRowIds: unlock.unlockedRowIds,
    );
    expect(
      session.map((item) => item.question.type),
      isNot(contains(KanaQuestionType.audioToChar)),
    );
  });
}
