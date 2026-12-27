// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/speech_pack_card.dart';

void main() {
  testWidgets('a missing pack can be downloaded until it is there', (
    tester,
  ) async {
    var status = 'missing';
    const channel = MethodChannel('app.tutor/app');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'speechStatus') return status;
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: const Scaffold(body: SpeechPackCard()),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    status = 'installed';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });
}
