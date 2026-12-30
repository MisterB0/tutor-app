import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/ai/ai_json.dart';
import 'package:tutor_app/data/local_learning_store.dart';
import 'package:tutor_app/kana/kana_data.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/path/path_progress.dart';
import 'package:tutor_app/path/path_settings.dart';

PathCurriculum _loadCurriculum() {
  final raw = File(Curriculum.assetPath).readAsStringSync();
  return Curriculum.parse(raw);
}

void main() {
  late PathCurriculum curriculum;

  setUpAll(() {
    curriculum = _loadCurriculum();
  });

  group('curriculum', () {
    test('has seventeen ordered units with the expected lesson structure', () {
      expect(curriculum.units.length, 17);
      expect(
        curriculum.units.map((unit) => unit.order),
        orderedEquals([for (var i = 1; i <= 17; i++) i]),
      );
      expect(
        curriculum.units.map((unit) => unit.title),
        containsAll([
          'Hiragana',
          'Begrüßungen',
          'Sich vorstellen',
          'Katakana',
          'Zahlen und Preise',
          'Essen und Bestellen',
          'Alltag und Verben',
          'Orte und Wege',
        ]),
      );

      for (final unit in curriculum.units) {
        if (unit.id == 'u1' || unit.id == 'u4') {
          // The ten basic rows, then five voiced and eleven combined ones.
          expect(unit.nodes.length, 26, reason: unit.id);
          for (final node in unit.nodes) {
            expect(node.isKana, isTrue);
            expect(node.kanaRowId, isNotNull);
            expect(node.kanaScript, unit.id == 'u1' ? 'hiragana' : 'katakana');
          }
        } else {
          // The later topic units are half as long.
          // Question, filler and linking words joined the introductions.
          final lessons = unit.id == 'u3'
              ? 7
              : unit.order <= 8
              ? 4
              : 2;
          expect(unit.nodes.length, lessons + 1, reason: unit.id);
          expect(
            unit.nodes.where((node) => node.isLesson).length,
            lessons,
            reason: unit.id,
          );
          expect(
            unit.nodes.where((node) => node.isReview).length,
            1,
            reason: unit.id,
          );
        }
      }
    });

    test('node, lesson and word ids are unique', () {
      final nodeIds = <String>{};
      final lessonIds = <String>{};
      final wordIds = <String>{};
      for (final node in curriculum.nodes) {
        expect(nodeIds.add(node.id), isTrue, reason: 'duplicate ${node.id}');
        final lesson = node.lesson;
        if (lesson == null) continue;
        expect(
          lessonIds.add(lesson.id),
          isTrue,
          reason: 'duplicate lesson ${lesson.id}',
        );
        for (final word in lesson.words) {
          expect(
            wordIds.add(word.id),
            isTrue,
            reason: 'duplicate word ${word.id}',
          );
          expect(word.writing, isNotEmpty);
          expect(word.reading, isNotEmpty);
          expect(word.meaning, isNotEmpty);
        }
      }
    });

    test('every sentence word id exists in its lesson', () {
      for (final node in curriculum.nodes) {
        final lesson = node.lesson;
        if (lesson == null) continue;
        final ids = lesson.words.map((word) => word.id).toSet();
        for (final sentence in lesson.sentences) {
          for (final id in sentence.wordIds) {
            expect(
              ids.contains(id),
              isTrue,
              reason: '${lesson.id} sentence "${sentence.ja}" uses $id',
            );
          }
        }
      }
    });

    test('lesson units have enough words, grammar and sentences', () {
      for (final node in curriculum.nodes.where((node) => node.isLesson)) {
        final lesson = node.lesson!;
        expect(
          lesson.words.length,
          inInclusiveRange(6, 8),
          reason: lesson.id,
        );
        expect(lesson.grammar, isNotEmpty, reason: lesson.id);
        expect(
          lesson.sentences.length,
          greaterThanOrEqualTo(6),
          reason: lesson.id,
        );
        expect(lesson.dialogue.length, 4, reason: lesson.id);
      }
    });

    test('units before Katakana use only hiragana', () {
      final forbidden = RegExp(r'[^\u3040-\u309f\u3000-\u303f\uff01-\uff65\s]');
      for (final unit in curriculum.units.where(
        (unit) => unit.order <= 3,
      )) {
        for (final node in unit.nodes) {
          final lesson = node.lesson;
          if (lesson == null) continue;
          for (final word in lesson.words) {
            expect(
              forbidden.hasMatch(word.writing),
              isFalse,
              reason: '${word.id} writing',
            );
            expect(
              forbidden.hasMatch(word.reading),
              isFalse,
              reason: '${word.id} reading',
            );
          }
          for (final sentence in lesson.sentences) {
            expect(
              forbidden.hasMatch(sentence.ja),
              isFalse,
              reason: '${lesson.id} sentence "${sentence.ja}"',
            );
            expect(
              forbidden.hasMatch(sentence.reading),
              isFalse,
              reason: '${lesson.id} reading "${sentence.reading}"',
            );
          }
          for (final line in lesson.dialogue) {
            expect(
              forbidden.hasMatch(line.ja),
              isFalse,
              reason: '${lesson.id} dialogue "${line.ja}"',
            );
            expect(
              forbidden.hasMatch(line.reading),
              isFalse,
              reason: '${lesson.id} dialogue reading "${line.reading}"',
            );
          }
        }
      }
    });

    test('review nodes reference earlier lessons in the same unit', () {
      for (final node in curriculum.nodes.where((node) => node.isReview)) {
        final lesson = node.lesson!;
        expect(
          lesson.reviewOf.length,
          curriculum.unitById(node.unitId)!.nodes.length - 1,
          reason: lesson.id,
        );
        for (final id in lesson.reviewOf) {
          final source = curriculum.lessonById(id);
          expect(source, isNotNull, reason: '${lesson.id} -> $id');
          expect(source!.unitId, node.unitId);
        }
        expect(curriculum.wordsFor(node), isNotEmpty);
        expect(curriculum.sentencesFor(node).length, greaterThanOrEqualTo(6));
        expect(curriculum.dialogueFor(node).length, 4);
      }
    });

    test('the JSON format is stable and machine readable', () {
      final decoded = jsonDecode(File(Curriculum.assetPath).readAsStringSync());
      expect(decoded, isA<Map<String, dynamic>>());
      expect((decoded as Map<String, dynamic>)['_note'], contains('geprüft'));
    });
  });

  group('path progress', () {
    test('the first node is current and the rest are locked', () {
      final snapshot = PathProgress.build(
        curriculum: curriculum,
        progress: const {},
      );
      expect(snapshot.nodes.first.isCurrent, isTrue);
      expect(snapshot.nodes.first.node.id, 'u1_kana_a');
      expect(snapshot.nodes.skip(1).every((node) => node.isLocked), isTrue);
      expect(snapshot.completed, 0);
      expect(snapshot.current?.node.id, 'u1_kana_a');
    });

    test('completing a node opens exactly the next one', () {
      final first = curriculum.nodes.first;
      final snapshot = PathProgress.build(
        curriculum: curriculum,
        progress: {
          first.id: const PathLessonProgress(
            lessonId: 'u1_kana_a',
            status: 'done',
            stars: 2,
          ),
        },
      );
      expect(snapshot.nodes[0].isDone, isTrue);
      expect(snapshot.nodes[0].stars, 2);
      expect(snapshot.nodes[1].isCurrent, isTrue);
      expect(snapshot.nodes[2].isLocked, isTrue);
    });

    test('a mastered kana row completes its node without a stored row', () {
      final progress = <String, KanaProgress>{};
      for (final kana in KanaData.forRow('a', KanaScript.hiragana).take(4)) {
        progress['${kana.char}-recognize'] = KanaProgress(
          char: kana.char,
          mode: 'recognize',
          intervalDays: 2,
        );
      }
      final snapshot = PathProgress.build(
        curriculum: curriculum,
        progress: const {},
        kanaProgress: progress,
      );
      expect(snapshot.nodes.first.isDone, isTrue);
      expect(snapshot.nodes.first.stars, 3);
      expect(snapshot.nodes[1].isCurrent, isTrue);
    });

    test('stars follow first-try mistakes', () {
      expect(PathProgress.starsForMistakes(0), 3);
      expect(PathProgress.starsForMistakes(1), 2);
      expect(PathProgress.starsForMistakes(2), 2);
      expect(PathProgress.starsForMistakes(3), 1);
      expect(PathProgress.starsForMistakes(9), 1);
    });

    test('placement marks every node before the start unit', () {
      final ids = PathProgress.nodesBeforeUnit(curriculum, 'u5');
      expect(ids, contains('u1_kana_a'));
      expect(ids, contains('u4_kana_wa'));
      expect(ids, isNot(contains('u5_l1')));

      final snapshot = PathProgress.build(
        curriculum: curriculum,
        progress: {
          for (final id in ids)
            id: PathLessonProgress(lessonId: id, status: 'done'),
        },
      );
      expect(snapshot.current?.node.id, 'u5_l1');
      expect(snapshot.nodes.where((node) => node.isLocked).length, 46);
    });

    test('unit progress counts completed nodes', () {
      final unit = curriculum.units[1];
      final snapshot = PathProgress.build(
        curriculum: curriculum,
        progress: {
          for (final node in unit.nodes.take(2))
            node.id: PathLessonProgress(lessonId: node.id, status: 'done'),
        },
      );
      final unitSnapshot = snapshot.unitSnapshotFor(unit.id)!;
      expect(unitSnapshot.completed, 2);
      expect(unitSnapshot.total, 5);
      expect(unitSnapshot.progress, closeTo(0.4, 0.0001));
    });
  });

  group('path preferences', () {
    test('defaults to chat and no placement', () {
      final preferences = PathPreferences.fromSettings(const {});
      expect(preferences.homeMode, HomeMode.chat);
      expect(preferences.startUnitId, isNull);
      expect(preferences.interests, isEmpty);
      expect(preferences.placementDone, isFalse);
    });

    test('round-trips through settings keys', () {
      const preferences = PathPreferences(
        homeMode: HomeMode.path,
        startUnitId: 'u5',
        interests: ['food', 'travel'],
        placementDone: true,
      );
      final settings = preferences.toSettings();
      expect(settings.keys, unorderedEquals(PathPreferences.settingKeys));
      final restored = PathPreferences.fromSettings(settings);
      expect(restored.homeMode, HomeMode.path);
      expect(restored.startUnitId, 'u5');
      expect(restored.interests, ['food', 'travel']);
      expect(restored.placementDone, isTrue);
    });

    test('placement result only skips earlier units', () {
      final result = PathPlacementResult(
        startUnit: curriculum.units[4],
        correct: 8,
        total: 10,
      );
      final skipped = result.skippedNodeIds(curriculum);
      expect(skipped, contains('u1_kana_a'));
      expect(skipped, contains('u4_kana_wa'));
      expect(skipped, isNot(contains('u5_l1')));
      expect(skipped.length, 65);
      // Learners who were past a unit are not sent back to rows added to it.
      final kept = PathProgress.nodesUpToLastDone(curriculum, {
        'u2_l1': PathLessonProgress(
          lessonId: 'u2_l1',
          status: 'done',
        ),
      });
      expect(kept, containsAll(['u1_kana_wa', 'u1_kana_pya', 'u2_l1']));
      expect(kept, isNot(contains('u2_l2')));
    });
  });

  group('shared AI JSON helper', () {
    test('decodes plain, fenced and chatty JSON', () {
      expect(decodeJsonObject('{"a":1}'), {'a': 1});
      expect(decodeJsonObject('```json\n{"a":1}\n```'), {'a': 1});
      expect(decodeJsonObject('Sure! {"a":1} Hope it helps.'), {'a': 1});
    });

    test('rejects broken or non-object JSON', () {
      expect(decodeJsonObject(''), isNull);
      expect(decodeJsonObject('{broken'), isNull);
      expect(decodeJsonObject('[1,2,3]'), isNull);
    });

    test('detects usable flashcard and quiz payloads', () {
      expect(
        hasUsableActivity({
          'cards': [
            {'front': 'a', 'back': 'b'},
          ],
        }, 'Flashcards'),
        isTrue,
      );
      expect(hasUsableActivity({'cards': []}, 'Flashcards'), isFalse);
      expect(hasUsableActivity(null, 'Quizzes'), isFalse);
    });
  });
}
