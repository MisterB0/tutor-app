// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/stroke_canvas.dart';

void main() {
  testWidgets('the line under the finger is repainted while it grows', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: StrokeCanvasWriter(char: 'あ', onCompleted: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final canvas = find.descendant(
      of: find.byType(StrokeCanvasWriter),
      matching: find.byWidgetPredicate(
        (w) =>
            w is CustomPaint && '${w.painter.runtimeType}'.contains('Writer'),
      ),
    );
    CustomPainter painter() => tester.widget<CustomPaint>(canvas).painter!;

    final finger = await tester.startGesture(tester.getCenter(canvas));
    await finger.moveBy(const Offset(40, 0));
    await tester.pump();
    final before = painter();
    await finger.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(painter().shouldRepaint(before), isTrue);
    await finger.cancel();
  });
}
