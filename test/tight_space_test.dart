import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/screens/placement_chat_screen.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/tight_space.dart';

void main() {
  final curriculum = Curriculum.parse(
    File(Curriculum.assetPath).readAsStringSync(),
  );

  testWidgets('only the answer is left beside a sideways keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show({required bool tight}) async {
      tester.view.physicalSize = Size(900, tight ? 180 : 420);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
          home: TightSpace(
            tight: tight,
            child: PlacementChatScreen(
              curriculum: curriculum,
              ask:
                  ({
                    required String systemPrompt,
                    required String prompt,
                    void Function(String text)? onText,
                  }) async => 'Why?',
              onCompleted: (_) {},
              onUseQuickTest: () {},
              onBack: () {},
            ),
          ),
        ),
      );
      // The progress line keeps moving, so nothing ever settles.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }

    await show(tight: false);
    expect(find.text('Take the quick test instead'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'a trip');
    final field = tester.state<EditableTextState>(find.byType(EditableText));

    // Losing the focus here would close the keyboard at once.
    await show(tight: true);
    expect(find.text('Take the quick test instead'), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(find.text('Why?'), findsOneWidget);
    expect(tester.state(find.byType(EditableText)), same(field));
    expect(field.widget.focusNode.hasFocus, isTrue);

    await show(tight: false);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.text('a trip'), findsOneWidget);
    expect(field.widget.focusNode.hasFocus, isTrue);
  });
}
