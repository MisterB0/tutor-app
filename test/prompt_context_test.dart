import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/chat/prompt_context.dart';

void main() {
  test('the learner’s prompt stays whole, the app’s notes are cut', () {
    const notes = '\n\nNotes\n- first\n- second';
    expect(withContext('base', notes), 'base$notes');
    expect(withContext('base', notes, limit: 25), 'base\n\nNotes\n- first');
    final long = 'x' * 8100;
    final full = withContext(long, '\n${'- a note about the learner\n' * 400}');
    expect(full, startsWith(long));
    expect(full.length, inInclusiveRange(11900, 12000));
    expect(withContext('x' * 40, notes, limit: 30), 'x' * 40);
  });
}
