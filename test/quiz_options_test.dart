import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/widgets/quiz_widgets.dart';

void main() {
  testWidgets('answers stack on phones and pair up when there is room', (
    tester,
  ) async {
    Future<double> secondTileTop(double width) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: width,
              child: const QuizOptions(
                children: [
                  SizedBox(height: 40, key: ValueKey('a')),
                  SizedBox(height: 40, key: ValueKey('b')),
                ],
              ),
            ),
          ),
        ),
      );
      return tester.getTopLeft(find.byKey(const ValueKey('b'))).dy -
          tester.getTopLeft(find.byKey(const ValueKey('a'))).dy;
    }

    expect(await secondTileTop(360), 50);
    expect(await secondTileTop(700), 0);
  });
}
