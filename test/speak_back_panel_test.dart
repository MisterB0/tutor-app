import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/speak_back_button.dart';

void main() {
  const channel = MethodChannel('app.tutor/app');
  late List<String> calls;
  late Completer<List<String>> heard;

  setUp(() {
    calls = [];
    heard = Completer();
  });

  Future<void> show(WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return call.method == 'listen' ? heard.future : null;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: const Scaffold(body: SpeakBackPanel('저', 'ko-KR')),
      ),
    );
  }

  testWidgets('a second tap sends what was said', (tester) async {
    await show(tester);
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump(const Duration(seconds: 1));
    expect(calls.where((call) => call.endsWith('istening')), [
      'finishListening',
    ]);
    expect(find.text('Checking the answer...'), findsOneWidget);
    heard.complete(['저']);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Sounds right!'), findsOneWidget);
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
  });

  testWidgets('a small slip is marked instead of wrong', (tester) async {
    await show(tester);
    await tester.tap(find.byIcon(Icons.mic_rounded));
    heard.complete(['처']);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Almost right! I heard: 처'), findsOneWidget);
  });

  testWidgets('leaving closes the microphone', (tester) async {
    await show(tester);
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    expect(calls, contains('cancelListening'));
    heard.complete([]);
    await tester.pumpAndSettle();
  });
}
