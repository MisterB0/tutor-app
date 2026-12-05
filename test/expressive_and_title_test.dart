// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/util/chat_title.dart';
import 'package:tutur_app/widgets/expressive_components.dart';
import 'package:tutur_app/widgets/expressive_progress.dart';

void main() {
  group('cleanChatTitle', () {
    test('keeps short titles', () {
      expect(cleanChatTitle('Greetings in Japanese'), 'Greetings in Japanese');
    });

    test('collapses whitespace and line breaks into one line', () {
      expect(cleanChatTitle('  Verb\n forms \t basics '), 'Verb forms basics');
    });

    test('empty titles use the fallback', () {
      expect(cleanChatTitle('   '), 'Learning Chat');
    });

    test('titles that are too long keep whole words and end with "..."', () {
      expect(
        cleanChatTitle(
          'How to use particles wa and ga correctly in long sentences',
        ),
        'How to use particles wa and...',
      );
    });

    test('a single very long word is cut', () {
      final title = cleanChatTitle('A' * 50);
      expect(title, '${'A' * 28}...');
    });
  });

  group('expressive widgets', () {
    testWidgets('progress indicators render', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                WavyProgressIndicator(
                  value: 0.4,
                  color: Colors.purple,
                  trackColor: Colors.grey,
                ),
                ProgressRing(
                  value: 0.7,
                  size: 80,
                  color: Colors.purple,
                  trackColor: Colors.grey,
                  child: Text('70%'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('70%'), findsOneWidget);
    });

    testWidgets('stat tile counts up to its value', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ExpressiveStatTile(
              icon: Icons.check,
              value: 12,
              suffix: '%',
              label: 'Known',
              background: Colors.white,
              foreground: Colors.black,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('12%'), findsOneWidget);
    });
  });
}
