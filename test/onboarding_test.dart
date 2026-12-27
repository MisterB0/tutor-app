// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/screens/onboarding_screen.dart';
import 'package:tutor_app/theme/app_theme.dart';

void main() {
  testWidgets('the second page hands over goal and level', (tester) async {
    var about = ('', '');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: OnboardingScreen(
            onComplete: (_) {},
            onSkip: () {},
            onLearningLanguage: (_) {},
            onAbout: (goal, level) => about = (goal, level),
            runMiniBenchmark: () => throw UnimplementedError(),
            initialModelId: 'gemma-4-E2B-it',
            installedModelIds: const {},
            canSkipModel: false,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Travel'));
    await tester.tap(find.text('I know a little'));
    await tester.pumpAndSettle();
    expect(about, ('travel', 'Some basics'));
  });
}
