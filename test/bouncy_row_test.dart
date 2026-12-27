import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/widgets/bouncy_row.dart';

void main() {
  testWidgets('the pressed button swells and its neighbour gives way', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 400,
            child: BouncyRow(
              children: [
                SizedBox(key: Key('a'), height: 50),
                SizedBox(key: Key('b'), height: 50),
              ],
            ),
          ),
        ),
      ),
    );
    double width(String key) => tester.getSize(find.byKey(Key(key))).width;
    expect(width('a'), 200);
    final press = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('a'))),
    );
    await tester.pumpAndSettle();
    expect(width('a'), greaterThan(210));
    expect(width('b'), lessThan(190));
    await press.up();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(width('a'), 200);
  });
}
