import '../study/learning_language.dart';
import '../chat/chat_message.dart';

/// Utility for token estimation, dynamic context compression thresholding,
/// and hierarchical context prompt assembly for long chats.
///
/// Everything here is cheap, synchronous string work: no model call is needed
/// to compact a chat, so long conversations stay fast on the phone.
class ContextCompressor {
  const ContextCompressor();

  /// Target maximum token budget for the recent message transcript window.
  static const int defaultTranscriptTokenBudget = 1400;

  /// High-water token threshold for triggering conversation compaction.
  static const int compactionTokenThreshold = 2600;

  /// Upper bound for the stored memory summary, in characters.
  static const int maxSummaryChars = 700;

  static final RegExp _japaneseRun = RegExp(
    r'[\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff]{1,8}',
  );

  /// Estimates the number of tokens in [text].
  ///
  /// Japanese characters count as ~1 token each, ASCII text ~0.27 tokens/char.
  static int estimateTokens(String text) {
    var tokens = 0.0;
    for (final rune in text.runes) {
      tokens += rune > 0x2E7F ? 1.0 : 0.27;
    }
    return tokens.ceil();
  }

  /// Estimates the total token count across a list of [messages].
  static int estimateTotalTokens(List<ChatMessage> messages) {
    var total = 0;
    for (final message in messages) {
      if (message.isCompactionMarker) continue;
      total += estimateTokens(message.text);
    }
    return total;
  }

  /// Determines whether the conversation should be compacted based on [totalTokens].
  static bool shouldCompress({
    required int totalTokens,
    int threshold = compactionTokenThreshold,
  }) {
    return totalTokens >= threshold;
  }

  static String _line(ChatMessage message) =>
      '${message.role == ChatMessageRole.user ? 'Learner' : 'Tutor'}: ${message.text}';

  /// Index of the oldest message that still fits into the recent transcript
  /// window of [budget] tokens. Messages before it are "older" and are
  /// represented by the memory summary instead. Returns `messages.length`
  /// when nothing fits (for example an empty list).
  static int recentWindowStart(
    List<ChatMessage> messages, {
    int budget = defaultTranscriptTokenBudget,
  }) {
    var start = messages.length;
    var tokens = 0;
    var included = 0;
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isCompactionMarker || msg.text.trim().isEmpty) continue;
      final cost = estimateTokens(_line(msg));
      if (included > 0 && tokens + cost > budget) break;
      tokens += cost;
      included++;
      start = i;
    }
    return start;
  }

  /// Summarizes older turns into a short memory string. The newest topics and
  /// terms win, because they matter most for continuing the chat. The result
  /// never exceeds [maxSummaryChars].
  static String buildSummary({
    required List<ChatMessage> olderMessages,
    String? existingSummary,
  }) {
    final topics = <String>[];
    final vocab = <String>[];

    void rememberTerm(String term) {
      vocab.remove(term);
      vocab.add(term);
    }

    // Carry vocabulary from the previous summary forward, so repeated
    // compactions accumulate memory instead of replacing it.
    final prior = existingSummary?.trim() ?? '';
    for (final match in _japaneseRun.allMatches(prior)) {
      rememberTerm(match.group(0)!);
    }

    for (final msg in olderMessages) {
      if (msg.isCompactionMarker || msg.text.trim().isEmpty) continue;
      final text = msg.text.trim();

      for (final match in _japaneseRun.allMatches(text)) {
        rememberTerm(match.group(0)!);
      }

      if (msg.role == ChatMessageRole.user && text.length > 5) {
        final oneLine = text.replaceAll(RegExp(r'\s+'), ' ');
        final snippet = oneLine.length > 40
            ? '${oneLine.substring(0, 40)}…'
            : oneLine;
        topics.remove(snippet);
        topics.add(snippet);
      }
    }

    final recentTopics = topics.length > 5
        ? topics.sublist(topics.length - 5)
        : topics;
    final recentVocab = vocab.length > 10
        ? vocab.sublist(vocab.length - 10)
        : vocab;

    final buffer = StringBuffer();
    if (prior.isNotEmpty) {
      buffer.write(
        'Earlier: ${prior.length > 250 ? '${prior.substring(0, 250)}…' : prior}\n',
      );
    }
    if (recentTopics.isNotEmpty) {
      buffer.write('Recent learner topics: ${recentTopics.join('; ')}\n');
    }
    if (recentVocab.isNotEmpty) {
      buffer.write('${LearningLanguage.current.englishName} terms covered: ${recentVocab.join('、')}');
    }

    final summary = buffer.toString().trim();
    if (summary.isEmpty) {
      return 'Learner engaged in ${LearningLanguage.current.englishName} dialogue practice.';
    }
    return summary.length > maxSummaryChars
        ? '${summary.substring(0, maxSummaryChars)}…'
        : summary;
  }

  /// Assembles a prompt incorporating [existingSummary], [recentMessages], and [modelPrompt].
  static String buildPromptWithMemory({
    required String modelPrompt,
    required List<ChatMessage> recentMessages,
    String? existingSummary,
    int transcriptBudget = defaultTranscriptTokenBudget,
  }) {
    final start = recentWindowStart(recentMessages, budget: transcriptBudget);
    final lines = <String>[
      for (var i = start; i < recentMessages.length; i++)
        if (!recentMessages[i].isCompactionMarker &&
            recentMessages[i].text.trim().isNotEmpty)
          _line(recentMessages[i]),
    ];

    final transcript = lines.join('\n');
    final hasSummary =
        existingSummary != null && existingSummary.trim().isNotEmpty;

    if (!hasSummary && transcript.isEmpty) return modelPrompt;

    final summarySection = hasSummary
        ? '[Chat Memory Summary — Internal Reference Only]\n${existingSummary.trim()}\n\n'
        : '';

    final transcriptSection = transcript.isEmpty
        ? ''
        : 'Continue this existing ${LearningLanguage.current.englishName}-learning chat. Here is its recent transcript:\n$transcript\n\n';

    return '$summarySection${transcriptSection}New request:\n$modelPrompt';
  }
}
