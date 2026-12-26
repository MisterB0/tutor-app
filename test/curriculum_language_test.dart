import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/path_pace.dart';

void main() {
  final source = File(Curriculum.assetPath).readAsStringSync();
  final texts = jsonDecode(File(Curriculum.textsPath).readAsStringSync()) as Map;
  Map<String, String> of(String language) =>
      Map<String, String>.from(texts[language] as Map);

  test('every meaning and translation exists in German', () {
    final written = Curriculum.parse(source);
    final german = of('de');
    final missing = {
      for (final node in written.nodes)
        for (final text in [
          for (final word in node.lesson?.words ?? const []) word.meaning,
          for (final line in node.lesson?.sentences ?? const []) line.en,
          for (final line in node.lesson?.dialogue ?? const []) line.en,
        ])
          if (!german.containsKey(text)) text,
    };
    // The same word in both languages.
    expect(missing.difference({'Japan', 'Japan.', 'Yes.', 'Hobby', 'Name', 'Park', 'Bus', 'Kaffee'}), isEmpty);
  });

  test('every lesson ends with grammar questions with one right answer', () {
    final paced = pacePath(Curriculum.parse(source));
    final drills = [
      for (final node in paced.nodes.where((node) => node.isLesson))
        ...paced.drillsFor(node),
    ];
    expect(drills.length, 48);
    for (final drill in drills) {
      expect(drill.options.toSet().length, 3, reason: drill.en);
      if (drill.prompt.isNotEmpty) {
        expect('＿'.allMatches(drill.prompt).length, 1, reason: drill.prompt);
      }
      expect(of('de'), contains(drill.en));
    }
  });

  test('the path is in one language', () {
    final german = pacePath(
      Curriculum.parse(source, language: 'de', texts: of('de')),
    );
    final english = pacePath(
      Curriculum.parse(source, language: 'en', texts: of('en')),
    );
    expect(german.nodeById('u2_l1')!.lesson!.words.first.meaning, 'guten Morgen');
    expect(german.units[1].subtitle, 'Begrüßungen');
    expect(english.units[1].title, 'Hello and goodbye');
    expect(english.units[1].subtitle, 'Greetings');
    expect(english.nodeById('u2_l1_r')!.title, 'Review: Hello and goodbye');
    expect(english.nodeById('u1_kana_a')!.title, 'A row');
    expect(german.nodes.length, english.nodes.length);
  });
}
