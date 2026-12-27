import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/magnetic_slider.dart';

void main() {
  test('the handle sticks to a stop and meets the next one halfway', () {
    expect(MagneticSlider.magnet(1), 1);
    expect(MagneticSlider.magnet(1.1), lessThan(1.01));
    expect(MagneticSlider.magnet(1.499), closeTo(1.5, 0.01));
    expect(MagneticSlider.magnet(1.501), closeTo(1.5, 0.01));
  });

  testWidgets('dragging picks the stop under the finger', (tester) async {
    var picked = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => MagneticSlider(
              semanticLabel: 'goal',
              labels: const ['15', '30', '60', '100'],
              index: picked,
              onChanged: (index) => setState(() => picked = index),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(MagneticSlider), const Offset(380, 0));
    await tester.pumpAndSettle();
    expect(picked, 3);
  });
}
