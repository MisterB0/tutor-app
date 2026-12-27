import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/kana/kana_data.dart';
import 'package:tutor_app/kana/kana_strokes.dart';

void main() {
  testWidgets('every Hangul letter can be drawn inside the canvas', (
    tester,
  ) async {
    await KanaStrokes.load();
    final letters = KanaData.forScript(KanaScript.hangul);
    expect(letters, hasLength(40));
    for (final letter in letters) {
      final strokes = KanaStrokes.getParsedPaths(letter.char);
      expect(strokes, isNotEmpty, reason: letter.char);
      for (final stroke in strokes) {
        final bounds = stroke.getBounds();
        expect(bounds.left, greaterThanOrEqualTo(0), reason: letter.char);
        expect(bounds.bottom, lessThanOrEqualTo(109), reason: letter.char);
      }
    }
    expect(
      KanaData.rowsFor(KanaScript.hangul)
          .expand((row) => KanaData.forRow(row.id, KanaScript.hangul))
          .length,
      40,
    );
  });
}
