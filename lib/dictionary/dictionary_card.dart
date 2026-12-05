/// Turns a decoded JMdict row into a flashcard draft.
library;

/// The front and back of a card created from a dictionary entry.
class DictionaryCardDraft {
  const DictionaryCardDraft({required this.front, required this.back});

  final String front;
  final String back;
}

List<String> _strings(Object? value) => (value as List<dynamic>? ?? const [])
    .map((item) => '$item'.trim())
    .where((item) => item.isNotEmpty)
    .toList();

/// Front is the written form (kanji when available), back carries the reading
/// and up to three glosses, which is exactly what a flashcard needs.
///
/// Returns `null` for rows without a written form or a meaning.
DictionaryCardDraft? dictionaryCardFromEntry(Map<String, Object?> row) {
  final kanji = _strings(row['kanji']);
  final readings = _strings(row['readings']);
  final senses = (row['senses'] as List<dynamic>? ?? const [])
      .map(
        (sense) => (sense as List<dynamic>).map((value) => '$value').join('; '),
      )
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  final front = kanji.isNotEmpty
      ? kanji.first
      : readings.isNotEmpty
      ? readings.first
      : '';
  if (front.isEmpty) return null;

  final backLines = <String>[
    if (kanji.isNotEmpty && readings.isNotEmpty) readings.join(' · '),
    if (kanji.isEmpty && readings.length > 1) readings.skip(1).join(' · '),
    ...senses.take(3),
  ];
  final back = backLines.join('\n').trim();
  if (back.isEmpty) return null;

  return DictionaryCardDraft(front: front, back: back);
}
