const String fallbackChatTitle = 'Learning Chat';

/// Longest title text (before the "...") that fits on one line of the menu.
const int _maxChatTitleLength = 28;

/// Turns a generated chat title into a single, short line.
///
/// Line breaks and repeated spaces are collapsed. A title that is too long is
/// cut after the last whole word that fits and gets "..." appended, so the menu
/// never shows several wrapped lines on top of each other. Empty titles become
/// "Learning Chat".
String cleanChatTitle(String raw) {
  final singleLine = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (singleLine.isEmpty) return fallbackChatTitle;
  if (singleLine.length <= _maxChatTitleLength) return singleLine;

  var kept = '';
  for (final word in singleLine.split(' ')) {
    final next = kept.isEmpty ? word : '$kept $word';
    if (next.length > _maxChatTitleLength) break;
    kept = next;
  }
  // A single very long word: cut it.
  if (kept.isEmpty) kept = singleLine.substring(0, _maxChatTitleLength);
  return '$kept...';
}
