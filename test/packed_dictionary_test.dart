import 'dart:convert';
import 'dart:io';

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

  test('both kinds of dictionaries are read from their stream', () async {
    Stream<List<int>> zipped(String text) =>
        Stream.value(gzip.encode(utf8.encode(text)));
    final japanese = await JmDictRepository.readEntries(
      zipped(
        '<?xml version="1.0"?><JMdict>'
        '<entry><ent_seq>1</ent_seq><k_ele><keb>猫</keb></k_ele>'
        '<r_ele><reb>ねこ</reb></r_ele><sense><gloss>cat</gloss></sense></entry>'
        '<entry><ent_seq>2</ent_seq><r_ele><reb>いぬ</reb></r_ele>'
        '<sense><gloss>dog</gloss></sense></entry></JMdict>',
      ),
      japanese: true,
    ).toList();
    expect([for (final entry in japanese) entry['id']], ['1', '2']);
    expect(japanese.first['kanji'], ['猫']);

    final packed = await JmDictRepository.readEntries(
      zipped('["agua","",[["water"]]]\n\n["gato","",[["cat"]]]\n'),
      japanese: false,
    ).toList();
    expect([for (final entry in packed) entry['id']], ['0000000', '0000001']);
  });
}
