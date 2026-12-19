import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/kana/romaji.dart';

void main() {
  group('Romaji Hepburn Converter Unit Tests', () {
    test('converts basic words correctly', () {
      expect(Romaji.toRomaji('きょう'), equals('kyou'));
      expect(Romaji.toRomaji('きって'), equals('kitte'));
      expect(Romaji.toRomaji('がっこう'), equals('gakkou'));
      expect(Romaji.toRomaji('こんにちは'), equals('konnichiha'));
      expect(
        Romaji.toRomaji('こんにちは', overrideRomaji: 'konnichiwa'),
        equals('konnichiwa'),
      );
      expect(Romaji.toRomaji('ラーメン'), equals('raamen'));
      expect(Romaji.toRomaji('せんせい'), equals('sensei'));
      expect(Romaji.toRomaji('しんい'), equals("shin'i"));
    });

    test('converts Katakana and Digraphs', () {
      expect(Romaji.toRomaji('シャツ'), equals('shatsu'));
      expect(Romaji.toRomaji('チョコレート'), equals('chokoreeto'));
      expect(Romaji.toRomaji('サッカー'), equals('sakkaa'));
      expect(Romaji.toRomaji('マッチ'), equals('matchi'));
    });

    test('curriculum.json test: no Hiragana or Katakana remaining after conversion', () {
      final file = File('assets/path/curriculum.json');
      expect(file.existsSync(), isTrue, reason: 'curriculum.json must exist');

      final content = file.readAsStringSync();
      final json = jsonDecode(content) as Map<String, dynamic>;
      final units = json['units'] as List<dynamic>;

      final kanaPattern = RegExp(r'[\u3040-\u309F\u30A0-\u30FF]');

      for (final unit in units) {
        final nodes = (unit['nodes'] as List<dynamic>?) ?? [];
        for (final node in nodes) {
          final words = (node['words'] as List<dynamic>?) ?? [];
          for (final w in words) {
            final writing = w['writing'] as String;
            final reading = w['reading'] as String?;
            final romaji = Romaji.toRomaji(writing, overrideRomaji: w['romaji'] as String?);
            final readingRomaji = reading != null ? Romaji.toRomaji(reading) : '';

            expect(
              kanaPattern.hasMatch(romaji),
              isFalse,
              reason: 'Writing "$writing" -> "$romaji" still contains kana',
            );
            if (reading != null) {
              expect(
                kanaPattern.hasMatch(readingRomaji),
                isFalse,
                reason: 'Reading "$reading" -> "$readingRomaji" still contains kana',
              );
            }
          }

          final sentences = (node['sentences'] as List<dynamic>?) ?? [];
          for (final s in sentences) {
            final ja = s['ja'] as String;
            final romaji = Romaji.toRomaji(ja, overrideRomaji: s['romaji'] as String?);
            expect(
              kanaPattern.hasMatch(romaji),
              isFalse,
              reason: 'Sentence "$ja" -> "$romaji" still contains kana',
            );
          }
        }
      }
    });
  });
}
