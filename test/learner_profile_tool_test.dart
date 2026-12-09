import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/data/local_learning_store.dart';

void main() {
  group('LearnerProfileNotes', () {
    test('default notes are empty', () {
      const notes = LearnerProfileNotes();
      expect(notes.isEmpty, isTrue);
      expect(notes.targetGoal, isEmpty);
      expect(notes.currentLevel, isEmpty);
      expect(notes.grammarFocus, isEmpty);
      expect(notes.recurringMistakes, isEmpty);
    });

    test('equality and hashCode work as expected', () {
      const notes1 = LearnerProfileNotes(
        targetGoal: 'JLPT N4',
        currentLevel: 'Beginner',
      );
      const notes2 = LearnerProfileNotes(
        targetGoal: 'JLPT N4',
        currentLevel: 'Beginner',
      );
      const notes3 = LearnerProfileNotes(
        targetGoal: 'JLPT N3',
        currentLevel: 'Intermediate',
      );

      expect(notes1, equals(notes2));
      expect(notes1.hashCode, equals(notes2.hashCode));
      expect(notes1, isNot(equals(notes3)));
    });

    test('mergeWith updates specified non-empty fields while preserving others', () {
      const initial = LearnerProfileNotes(
        targetGoal: 'JLPT N4',
        currentLevel: 'Beginner',
        grammarFocus: 'Particles',
        recurringMistakes: 'Confuses wa and ga',
      );

      final merged = initial.mergeWith(
        grammarFocus: 'Te-form verbs',
        recurringMistakes: 'Wa vs ga and ni vs de',
      );

      expect(merged.targetGoal, equals('JLPT N4'));
      expect(merged.currentLevel, equals('Beginner'));
      expect(merged.grammarFocus, equals('Te-form verbs'));
      expect(merged.recurringMistakes, equals('Wa vs ga and ni vs de'));
    });

    test('toMap and fromMap roundtrip', () {
      const notes = LearnerProfileNotes(
        targetGoal: 'Travel to Tokyo',
        currentLevel: 'JLPT N5',
        grammarFocus: 'Polite forms',
        recurringMistakes: 'Particle de',
      );

      final map = notes.toMap();
      final restored = LearnerProfileNotes.fromMap(map);

      expect(restored, equals(notes));
    });

    test('fromMap parses both database key formats correctly', () {
      final dbMap = {
        'learner_goal': 'JLPT N4',
        'learner_level': 'Elementary',
        'learner_grammar_focus': 'Particles wa/ga',
        'learner_recurring_mistakes': 'Particles',
      };
      final jsonMap = {
        'targetGoal': 'JLPT N4',
        'currentLevel': 'Elementary',
        'grammarFocus': 'Particles wa/ga',
        'recurringMistakes': 'Particles',
      };

      final profileFromDb = LearnerProfileNotes.fromMap(dbMap);
      final profileFromJson = LearnerProfileNotes.fromMap(jsonMap);

      expect(profileFromDb, equals(profileFromJson));
      expect(profileFromDb.targetGoal, equals('JLPT N4'));
      expect(profileFromDb.currentLevel, equals('Elementary'));
      expect(profileFromDb.grammarFocus, equals('Particles wa/ga'));
      expect(profileFromDb.recurringMistakes, equals('Particles'));
    });
  });
}
