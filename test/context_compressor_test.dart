// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/chat/chat_message.dart';
import 'package:tutur_app/screens/chat_screen.dart';
import 'package:tutur_app/theme/app_theme.dart';
import 'package:tutur_app/util/context_compressor.dart';

ChatMessage _user(String text) =>
    ChatMessage(role: ChatMessageRole.user, text: text);

ChatMessage _assistant(String text) =>
    ChatMessage(role: ChatMessageRole.assistant, text: text);

const _marker = ChatMessage(
  role: ChatMessageRole.assistant,
  text: '',
  isCompactionMarker: true,
);

void main() {
  group('token estimation', () {
    test('counts Japanese characters as roughly one token each', () {
      expect(ContextCompressor.estimateTokens('日本語'), 3);
      expect(ContextCompressor.estimateTokens(''), 0);
    });

    test('counts ASCII text at about four characters per token', () {
      // About 0.27 tokens per ASCII character.
      expect(
        ContextCompressor.estimateTokens('a' * 100),
        inInclusiveRange(27, 28),
      );
      expect(ContextCompressor.estimateTokens(''), 0);
    });

    test('sums a message list but skips compaction markers', () {
      final messages = [_user('hello'), _marker, _assistant('world')];
      expect(
        ContextCompressor.estimateTotalTokens(messages),
        ContextCompressor.estimateTokens('hello') +
            ContextCompressor.estimateTokens('world'),
      );
    });
  });

  group('compression threshold', () {
    test('triggers at or above the threshold', () {
      expect(ContextCompressor.shouldCompress(totalTokens: 2599), isFalse);
      expect(ContextCompressor.shouldCompress(totalTokens: 2600), isTrue);
    });

    test('accepts a custom threshold', () {
      expect(
        ContextCompressor.shouldCompress(totalTokens: 50, threshold: 50),
        isTrue,
      );
    });
  });

  group('recent window', () {
    test('returns zero for an empty conversation', () {
      expect(ContextCompressor.recentWindowStart(const []), 0);
    });

    test('keeps the newest turns that fit the budget', () {
      // Each line ("Learner: " + 100 chars) costs 30 tokens.
      final messages = [
        _user('a' * 100),
        _assistant('a' * 100),
        _user('a' * 100),
      ];
      expect(ContextCompressor.recentWindowStart(messages, budget: 70), 1);
    });

    test('always keeps at least the newest message', () {
      final messages = [_user('a' * 500)];
      expect(ContextCompressor.recentWindowStart(messages, budget: 10), 0);
    });

    test('skips markers and empty messages', () {
      final messages = [_user('a' * 100), _marker, _assistant('  ')];
      final start = ContextCompressor.recentWindowStart(messages, budget: 1000);
      expect(start, 0);
    });
  });

  group('summary building', () {
    test('captures learner topics and Japanese vocabulary', () {
      final summary = ContextCompressor.buildSummary(
        olderMessages: [
          _user('I want to practice 水 and 猫 today please'),
          _assistant('Great, let us talk about 水 and 猫.'),
        ],
      );
      expect(summary, contains('Japanese'));
      expect(summary, contains('水'));
      expect(summary, contains('猫'));
    });

    test('carries previous vocabulary forward across compactions', () {
      final first = ContextCompressor.buildSummary(
        olderMessages: [_user('We studied 水 yesterday')],
      );
      final second = ContextCompressor.buildSummary(
        olderMessages: [_user('Now let us review 猫')],
        existingSummary: first,
      );
      expect(second, contains('水'));
      expect(second, contains('猫'));
    });

    test('never exceeds the character cap', () {
      final long = List.generate(
        40,
        (index) => _user('Topic number $index with 日本語 and 単語 practice'),
      );
      final summary = ContextCompressor.buildSummary(olderMessages: long);
      expect(
        summary.length,
        lessThanOrEqualTo(ContextCompressor.maxSummaryChars + 1),
      );
    });

    test('falls back to a friendly line for empty input', () {
      final summary = ContextCompressor.buildSummary(olderMessages: const []);
      expect(summary, isNotEmpty);
    });
  });

  group('prompt assembly', () {
    test('returns the plain prompt without summary or transcript', () {
      final prompt = ContextCompressor.buildPromptWithMemory(
        modelPrompt: 'Teach me particles.',
        recentMessages: const [],
      );
      expect(prompt, 'Teach me particles.');
    });

    test('includes the memory summary and recent transcript', () {
      final prompt = ContextCompressor.buildPromptWithMemory(
        modelPrompt: 'What next?',
        recentMessages: [_user('I learned 水.'), _assistant('Nice work.')],
        existingSummary: 'Earlier: we covered greetings.',
      );
      expect(prompt, contains('[Chat Memory Summary'));
      expect(prompt, contains('we covered greetings'));
      expect(prompt, contains('Learner: I learned 水.'));
      expect(prompt, contains('Tutor: Nice work.'));
      expect(prompt, contains('New request:\nWhat next?'));
    });

    test('never replays compaction markers', () {
      final prompt = ContextCompressor.buildPromptWithMemory(
        modelPrompt: 'Continue.',
        recentMessages: [_user('Older turn.'), _marker, _user('Newer turn.')],
        existingSummary: 'summary',
      );
      expect(prompt, isNot(contains('Compacted Chat')));
      expect(prompt, contains('Older turn.'));
      expect(prompt, contains('Newer turn.'));
    });
  });

  group('compaction divider', () {
    testWidgets('renders when the message is a compaction marker', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
          home: Scaffold(
            body: ChatScreen(
              designHeight: 860,
              streakCount: 0,
              onOpenMenu: () {},
              onOpenStreak: () {},
              onOpenStudySet: (_, _) {},
              messages: const [_marker],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Compacted Chat'), findsOneWidget);
      expect(find.byIcon(Icons.compress_rounded), findsOneWidget);
    });
  });
}
