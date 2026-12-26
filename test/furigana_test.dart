// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/furigana.dart';
import 'package:tutor_app/widgets/japanese_text.dart';

void main() {
  String shown(String text) => [
    for (final piece in Furigana.split(text))
      piece.reading == null ? piece.text : '${piece.text}(${piece.reading})',
  ].join();

  test('whole words get their kanji, with particles left as they are', () {
    expect(shown('がっこうに いきます。'), '学校(がっこう)に いきます。');
    expect(shown('きょうは いい てんきですね。'), '今日(きょう)は いい 天気(てんき)ですね。');
    expect(shown('ちち'), '父(ちち)');
    // Part of another word stays kana.
    expect(shown('こんにちは'), 'こんにちは');
  });

  test('the readings put back the original text', () {
    for (final text in ['わたしは がくせいです。', 'くるまで いきます。', 'ごごは くもりです。']) {
      expect(
        [for (final p in Furigana.split(text)) p.reading ?? p.text].join(),
        text,
      );
    }
  });

  testWidgets('kanji show only when switched on', (tester) async {
    addTearDown(() => Furigana.enabled = false);
    Widget app() => const MaterialApp(home: JapaneseText('えき', key: null));
    await tester.pumpWidget(app());
    expect(find.text('駅'), findsNothing);
    Furigana.enabled = true;
    await tester.pumpWidget(MaterialApp(home: JapaneseText('えき', key: UniqueKey())));
    expect(find.text('駅'), findsOneWidget);
  });
}
