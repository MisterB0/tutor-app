// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'quiz_widgets.dart';
import '../data/local_learning_store.dart';
import '../dictionary/dictionary_card.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/japanese_tts.dart';
import 'deck_picker_sheet.dart';

/// The words found in a piece of Japanese that was tapped in the chat.
class WordLookupSheet extends StatefulWidget {
  const WordLookupSheet({
    required this.text,
    required this.store,
    required this.onOpenDictionary,
    super.key,
  });

  final String text;
  final LocalLearningStore store;

  /// Where the dictionary can be downloaded.
  final VoidCallback onOpenDictionary;

  @override
  State<WordLookupSheet> createState() => _WordLookupSheetState();
}

class _WordLookupSheetState extends State<WordLookupSheet> {
  late final Future<List<Map<String, Object?>>?> _words = _load();
  final Set<String> _added = {};

  /// `null` while there is no dictionary to search.
  Future<List<Map<String, Object?>>?> _load() async =>
      await widget.store.hasDictionaryData()
      ? widget.store.lookupWords(widget.text)
      : null;

  Future<void> _add(String id, DictionaryCardDraft card) async {
    final result = await pickDeckAndAdd(context, widget.store, card);
    if (result != null && mounted) setState(() => _added.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    return SafeArea(
      bottom: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.text,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.t('Read aloud'),
                    onPressed: () => JapaneseTts.instance.speak(widget.text),
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                  SlowSpeakButton(widget.text, small: true),
                ],
              ),
              Flexible(
                child: FutureBuilder<List<Map<String, Object?>>?>(
                  future: _words,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final words = snapshot.data;
                    if (words == null) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l10n.t(
                                'Download the dictionary once to see what words mean.',
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: widget.onOpenDictionary,
                              child: Text(l10n.t('Dictionary')),
                            ),
                          ],
                        ),
                      );
                    }
                    if (words.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(l10n.t('No words found.')),
                      );
                    }
                    return ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.only(
                        bottom: 12 + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        for (final row in words) _tile(row, scheme),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(Map<String, Object?> row, ColorScheme scheme) {
    final card = dictionaryCardFromEntry(row);
    if (card == null) return const SizedBox.shrink();
    final id = '${row['id']}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        card.front,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(card.back, maxLines: 3, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: context.l10n.t('Add to deck'),
        onPressed: _added.contains(id) ? null : () => _add(id, card),
        icon: Icon(
          _added.contains(id) ? Icons.check_rounded : Icons.add_card_rounded,
          color: scheme.primary,
        ),
      ),
    );
  }
}
