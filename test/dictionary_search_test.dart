import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/dictionary/dictionary_card.dart';
import 'package:tutur_app/dictionary/japanese_query.dart';

void main() {
  group('normalizeDictionaryQuery', () {
    test('folds full-width ASCII and lower-cases', () {
      expect(normalizeDictionaryQuery('  ＴＡＢＥＲＵ  '), 'taberu');
    });

    test('collapses whitespace', () {
      expect(normalizeDictionaryQuery('to   eat'), 'to eat');
    });
  });

  group('romajiToKana', () {
    test('converts common words', () {
      expect(romajiToKana('taberu'), 'たべる');
      expect(romajiToKana('eigo'), 'えいご');
      expect(romajiToKana('juu'), 'じゅう');
      expect(romajiToKana('shinjuku'), 'しんじゅく');
      expect(romajiToKana('kanpai'), 'かんぱい');
      expect(romajiToKana('tsuzuku'), 'つずく');
    });

    test('handles sokuon and the tch digraph', () {
      expect(romajiToKana('gakkou'), 'がっこう');
      expect(romajiToKana('kitte'), 'きって');
      expect(romajiToKana('matcha'), 'まっちゃ');
    });

    test('handles the syllabic n', () {
      expect(romajiToKana('konnichiwa'), 'こんにちわ');
      expect(romajiToKana('onna'), 'おんな');
      expect(romajiToKana('senpai'), 'せんぱい');
      expect(romajiToKana("shin'you"), 'しんよう');
    });

    test('supports small kana and wāpuro shortcuts', () {
      expect(romajiToKana('xya'), 'ゃ');
      expect(romajiToKana('ltsu'), 'っ');
    });

    test('returns null for kana or unknown sequences', () {
      expect(romajiToKana('たべる'), isNull);
      expect(romajiToKana('to eat'), isNull);
    });
  });

  group('kana width', () {
    test('converts between hiragana and katakana', () {
      expect(katakanaToHiragana('タベル'), 'たべる');
      expect(hiraganaToKatakana('たべる'), 'タベル');
      expect(katakanaToHiragana('ヴァイオリン'), 'ゔぁいおりん');
    });
  });

  group('deinflectJapanese', () {
    void expectContains(String word, String lemma) {
      expect(
        deinflectJapanese(word),
        contains(lemma),
        reason: '$word should deinflect to $lemma',
      );
    }

    test('polite forms', () {
      expectContains('食べました', '食べる');
      expectContains('飲みました', '飲む');
      expectContains('話しましょう', '話す');
      expectContains('勉強します', '勉強する');
      expectContains('来ます', '来る');
      expectContains('きます', 'くる');
    });

    test('te and ta forms', () {
      expectContains('書いて', '書く');
      expectContains('泳いで', '泳ぐ');
      expectContains('読んだ', '読む');
      expectContains('待って', '待つ');
      expectContains('行って', '行く');
      expectContains('食べた', '食べる');
      expectContains('して', 'する');
    });

    test('negative, passive and causative forms', () {
      expectContains('話さない', '話す');
      expectContains('食べられない', '食べる');
      expectContains('飲まれる', '飲む');
      expectContains('食べさせる', '食べる');
      expectContains('飲ませる', '飲む');
    });

    test('conditional, volitional and potential forms', () {
      expectContains('食べれば', '食べる');
      expectContains('飲めば', '飲む');
      expectContains('書ける', '書く');
      expectContains('食べよう', '食べる');
      expectContains('飲もう', '飲む');
    });

    test('adjectives', () {
      expectContains('高かった', '高い');
      expectContains('高くない', '高い');
      expectContains('高くなかった', '高い');
    });

    test('does not produce the original word or one-character noise', () {
      final forms = deinflectJapanese('食べました');
      expect(forms, isNot(contains('食べました')));
      expect(forms.every((form) => form.runes.length >= 2), isTrue);
    });

    test('ignores English text', () {
      expect(deinflectJapanese('eat'), isEmpty);
    });
  });

  group('dictionarySearchVariants', () {
    test('keeps the literal query first', () {
      final variants = dictionarySearchVariants('taberu');
      expect(variants.first, 'taberu');
      expect(variants, contains('たべる'));
    });

    test('expands katakana and conjugations', () {
      final variants = dictionarySearchVariants('タベル');
      expect(variants, contains('たべる'));
      expect(dictionarySearchVariants('食べました'), containsAll(['食べました', '食べる']));
    });

    test('searches the は spelling of a わ greeting', () {
      expect(dictionarySearchVariants('konnichiwa'), contains('こんにちは'));
    });

    test('deduplicates and respects the limit', () {
      final variants = dictionarySearchVariants('taberu', limit: 4);
      expect(variants.length, lessThanOrEqualTo(4));
      expect(variants.toSet().length, variants.length);
    });

    test('returns nothing for a blank query', () {
      expect(dictionarySearchVariants('   '), isEmpty);
    });
  });

  group('dictionaryCardFromEntry', () {
    test('uses kanji on the front and reading plus glosses on the back', () {
      final card = dictionaryCardFromEntry({
        'kanji': ['食べる'],
        'readings': ['たべる'],
        'senses': [
          ['to eat'],
          ['to live'],
        ],
      });
      expect(card, isNotNull);
      expect(card!.front, '食べる');
      expect(card.back, 'たべる\nto eat\nto live');
    });

    test('falls back to the reading for kana-only words', () {
      final card = dictionaryCardFromEntry({
        'kanji': <String>[],
        'readings': ['ねこ'],
        'senses': [
          ['cat'],
        ],
      });
      expect(card!.front, 'ねこ');
      expect(card.back, 'cat');
    });

    test('keeps alternate readings when there is no kanji', () {
      final card = dictionaryCardFromEntry({
        'kanji': <String>[],
        'readings': ['ねこ', 'ネコ'],
        'senses': [
          ['cat'],
        ],
      });
      expect(card!.back, 'ネコ\ncat');
    });

    test('returns null when there is no front or meaning', () {
      expect(
        dictionaryCardFromEntry({
          'kanji': <String>[],
          'readings': <String>[],
          'senses': [
            ['cat'],
          ],
        }),
        isNull,
      );
      expect(
        dictionaryCardFromEntry({
          'kanji': <String>[],
          'readings': ['ねこ'],
          'senses': <List<String>>[],
        }),
        isNull,
      );
    });
  });
}
