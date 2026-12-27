import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/dictionary/jmdict_repository.dart';

void main() {
  test('a packed line becomes a searchable entry', () {
    final entry = JmDictRepository.packedEntry(
      '["adiós", "", [["Tschüss"], ["ein langer Satz, der viel zu viel erklärt"]]]',
      7,
    )!;
    expect(entry['id'], '0000007');
    expect(entry['kanji'], ['adiós']);
    expect(entry['terms'], containsAll(['adiós', 'adios', 'tschüss']));
    expect(entry['terms'], isNot(contains('erklärt')));
    expect(JmDictRepository.packedEntry('', 0), isNull);
  });
}
