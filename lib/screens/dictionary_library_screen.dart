import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/local_learning_store.dart';
import '../dictionary/dictionary_card.dart';
import '../dictionary/jmdict_repository.dart';
import '../l10n/app_localizations.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/deck_picker_sheet.dart';
import '../widgets/tight_space.dart';

class DictionaryLibraryScreen extends StatefulWidget {
  const DictionaryLibraryScreen({
    required this.store,
    required this.onBack,
    this.onOpenDeck,
    super.key,
  });

  final LocalLearningStore store;
  final VoidCallback onBack;

  /// Opens a deck after the word was saved, so the new card is one tap away.
  final ValueChanged<String>? onOpenDeck;

  @override
  State<DictionaryLibraryScreen> createState() =>
      _DictionaryLibraryScreenState();
}

class _DictionaryLibraryScreenState extends State<DictionaryLibraryScreen> {
  final bool _japanese = LearningLanguage.current.isJapanese;
  final _controller = TextEditingController();
  late final JmDictRepository _repository = JmDictRepository(widget.store);
  Timer? _debounce;
  List<Map<String, Object?>> _results = [];
  bool _ready = false;
  bool _busy = false;
  bool _updateAvailable = false;
  int _indexed = 0;
  String? _error;
  String? _busyEntryId;
  String? _speakingEntryId;

  @override
  void initState() {
    super.initState();
    _refreshState();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _refreshState() async {
    final ready = await widget.store.hasDictionaryData();
    final updatedAt = await widget.store.getDictionaryUpdatedAt();
    if (!mounted) return;
    setState(() {
      _ready = ready;
      _updateAvailable =
          updatedAt == null ||
          DateTime.now().millisecondsSinceEpoch - updatedAt >=
              const Duration(days: 30).inMilliseconds;
    });
    if (ready) await _loadSuggestions();
  }

  Future<void> _install() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _indexed = 0;
    });
    try {
      await _repository.installOrUpdate(
        onProgress: (count) {
          if (mounted) setState(() => _indexed = count);
        },
      );
      await _refreshState();
      await _search(_controller.text);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              '${context.l10n.t('The dictionary could not be downloaded. Check your connection and try again.')}\n$error',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 240), () => _search(value));
  }

  Future<void> _search(String value) async {
    if (!_ready || value.trim().isEmpty) {
      if (mounted) setState(() => _results = []);
      return;
    }
    final terms = value.trim().split(RegExp(r'\s+'));
    final results = <String, Map<String, Object?>>{};
    for (final term in terms.take(3)) {
      for (final row in await widget.store.searchDictionary(term, limit: 12)) {
        results[row['id'] as String] = row;
      }
    }
    if (mounted) setState(() => _results = results.values.take(30).toList());
  }

  // ------------------------------------------------------- add to deck

  Future<void> _addToDeck(Map<String, Object?> row) async {
    final card = dictionaryCardFromEntry(row);
    if (card == null || _busyEntryId != null) return;
    final rowId = '${row['id']}';
    setState(() => _busyEntryId = rowId);
    try {
      final result = await pickDeckAndAdd(context, widget.store, card);
      if (result == null || !mounted) return;
      final (:setId, title: deckTitle, :added) = result;
      final openDeck = widget.onOpenDeck;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              added
                  ? context.l10n.t('Added {front} to {deck}', {
                      'front': card.front,
                      'deck': deckTitle,
                    })
                  : context.l10n.t('{front} is already in {deck}', {
                      'front': card.front,
                      'deck': deckTitle,
                    }),
            ),
            action: openDeck == null
                ? null
                : SnackBarAction(
                    label: context.l10n.t('Open deck'),
                    onPressed: () => openDeck(setId),
                  ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              context.l10n.t('Could not add that word: {error}', {
                'error': error,
              }),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _busyEntryId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tight = TightSpace.of(context);
    return ColoredBox(
      color: scheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: 17,
            right: 17,
            top: 8,
            height: 38,
            child: tight ? const SizedBox.shrink() : _header(),
          ),
          Positioned(
            left: 20,
            right: 20,
            top: tight ? 4 : 64,
            height: 52,
            child: TextField(
              controller: _controller,
              onChanged: _onQueryChanged,
              style: TextStyle(color: scheme.onSurface, fontSize: 17),
              decoration: InputDecoration(
                hintText: _ready
                    ? context.l10n.t(
                        _japanese
                            ? 'Kanji, kana, romaji, or English'
                            : 'A word or its meaning',
                      )
                    : context.l10n.t('Install the offline dictionary first'),
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: scheme.onSurfaceVariant,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            top: tight ? 62 : 128,
            bottom: tight ? 0 : 66,
            child: _body(),
          ),
          if (!tight)
            Positioned(
              left: 20,
              right: 20,
              bottom: 3,
              child: Center(
                child: TextButton(
                  onPressed: _showCredits,
                  child: Text(
                    context.l10n.t(
                      _japanese
                          ? 'JMdict source & license'
                          : 'Wiktionary source & license',
                    ),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _header() {
    final scheme = context.scheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.secondary,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              context.l10n.t('Dictionary'),
              style: TextStyle(
                color: scheme.onSecondary,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: widget.onBack,
            icon: Icon(
              Icons.close_rounded,
              color: scheme.onSecondary,
              size: 22,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _body() {
    final scheme = context.scheme;
    if (_busy) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: scheme.primary),
            const SizedBox(height: 14),
            Text(
              _indexed == 0
                  ? context.l10n.t(
                      _japanese
                          ? 'Downloading JMdict…'
                          : 'Downloading the dictionary…',
                    )
                  : context.l10n.t('Indexing {count} entries…', {
                      'count': _indexed,
                    }),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.l10n.t(
                'This happens on your device. You can use it offline afterward.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ],
        ),
      );
    }
    if (!_ready) {
      return Center(
        // Scrolls where the screen is too short, as on a phone held sideways.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.menu_book_rounded, color: scheme.primary, size: 42),
              const SizedBox(height: 12),
              Text(
                context.l10n.t(
                  _japanese
                      ? 'Install the offline Japanese dictionary'
                      : 'Install the offline dictionary',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.t(
                  _japanese
                      ? 'Download JMdict once to search a large Japanese–English vocabulary list without an internet connection.'
                      : 'Download it once to look up words without an internet connection.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.3),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _install,
                child: Text(context.l10n.t('Download dictionary')),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.error, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        if (_updateAvailable)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _install,
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: Text(context.l10n.t('Update dictionary')),
            ),
          ),
        Expanded(
          child: _results.isEmpty && _controller.text.trim().isEmpty
              ? _suggestions()
              : _results.isEmpty
              ? Center(
                  child: Text(
                    context.l10n.t('No matching entries found.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 16,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(top: 6, bottom: 8),
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 9),
                  itemBuilder: (context, index) => _entryCard(_results[index]),
                ),
        ),
      ],
    );
  }

  /// Well-known words, shown as cards while nothing is searched.
  static const List<(String, String)> _important = [
    ('私', 'わたし'),
    ('水', 'みず'),
    ('食べる', 'たべる'),
    ('行く', 'いく'),
    ('今日', 'きょう'),
    ('友達', 'ともだち'),
    ('学校', 'がっこう'),
    ('ありがとう', 'ありがとう'),
  ];

  List<Map<String, Object?>> _suggested = [];

  Future<void> _loadSuggestions() async {
    final found = <Map<String, Object?>>[];
    for (final (word, reading) in _important) {
      final rows = await widget.store.searchDictionary(word, limit: 30);
      // Many entries share a spelling; take the one with this word and reading.
      final row = rows
          .where(
            (row) =>
                (row['readings'] as List).contains(reading) &&
                (word == reading || (row['kanji'] as List).contains(word)),
          )
          .firstOrNull;
      if (row != null) found.add(row);
    }
    if (mounted) setState(() => _suggested = found);
  }

  Widget _suggestions() => ListView.separated(
    padding: const EdgeInsets.only(top: 6, bottom: 8),
    // The suggested words are Japanese; elsewhere there are none yet.
    itemCount: _suggested.isEmpty ? 0 : _suggested.length + 1,
    separatorBuilder: (_, _) => const SizedBox(height: 9),
    itemBuilder: (context, index) => index == 0
        ? Text(
            context.l10n.t('Suggested'),
            style: TextStyle(
              color: context.scheme.onSurfaceVariant,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          )
        : _entryCard(_suggested[index - 1]),
  );

  Widget _entryCard(Map<String, Object?> row) {
    final scheme = context.scheme;
    final kanji = (row['kanji'] as List<dynamic>? ?? const [])
        .map((value) => '$value')
        .toList();
    final readings = (row['readings'] as List<dynamic>? ?? const [])
        .map((value) => '$value')
        .toList();
    final senses = (row['senses'] as List<dynamic>? ?? const [])
        .map(
          (sense) =>
              (sense as List<dynamic>).map((value) => '$value').join('; '),
        )
        .where((value) => value.isNotEmpty)
        .toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kanji.isNotEmpty)
                  Text(
                    kanji.join(' · '),
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                if (readings.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      readings.join(' · '),
                      style: TextStyle(
                        color: scheme.primary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (senses.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: _Senses(
                      key: ValueKey('senses-${row['id']}'),
                      text: senses.join('\n'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            children: [
              _ttsButton(row),
              const SizedBox(height: 6),
              _addButton(row),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ttsButton(Map<String, Object?> row) {
    final scheme = context.scheme;
    final kanji = (row['kanji'] as List<dynamic>? ?? const [])
        .map((value) => '$value')
        .toList();
    final readings = (row['readings'] as List<dynamic>? ?? const [])
        .map((value) => '$value')
        .toList();
    final termToSpeak = kanji.isNotEmpty
        ? kanji.first
        : (readings.isNotEmpty ? readings.first : '');
    if (termToSpeak.isEmpty) return const SizedBox.shrink();

    final isSpeaking = _speakingEntryId == '${row['id']}';
    return IconButton.filledTonal(
      tooltip: context.l10n.t('Pronounce'),
      onPressed: () async {
        Haptics.tap();
        setState(() => _speakingEntryId = '${row['id']}');
        try {
          final ok = await JapaneseTts.instance.speak(termToSpeak);
          if (!ok && mounted) {
            final available = await JapaneseTts.instance.isAvailable();
            if (!available && mounted) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      context.l10n.t(
                        _japanese
                            ? 'Japanese voice data is not installed on this device.'
                            : 'This phone has no voice for this language.',
                      ),
                    ),
                  ),
                );
            }
          }
        } finally {
          if (mounted) setState(() => _speakingEntryId = null);
        }
      },
      style: IconButton.styleFrom(
        backgroundColor: isSpeaking
            ? scheme.primary
            : scheme.secondaryContainer.withValues(alpha: 0.6),
        foregroundColor: isSpeaking
            ? scheme.onPrimary
            : scheme.onSecondaryContainer,
        minimumSize: const Size(42, 42),
        padding: EdgeInsets.zero,
      ),
      icon: isSpeaking
          ? const Icon(Icons.volume_up_rounded, size: 21)
          : const Icon(Icons.volume_down_rounded, size: 21),
    );
  }

  Widget _addButton(Map<String, Object?> row) {
    final scheme = context.scheme;
    final busy = _busyEntryId == '${row['id']}';
    return IconButton.filledTonal(
      tooltip: context.l10n.t('Add to deck'),
      onPressed: busy ? null : () => _addToDeck(row),
      style: IconButton.styleFrom(
        backgroundColor: scheme.primary.withValues(alpha: 0.14),
        foregroundColor: scheme.primary,
        minimumSize: const Size(42, 42),
        padding: EdgeInsets.zero,
      ),
      icon: busy
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: scheme.primary,
              ),
            )
          : const Icon(Icons.playlist_add_rounded, size: 21),
    );
  }

  Future<void> _showCredits() async {
    final source = _japanese
        ? 'https://www.edrdg.org/wiki/JMdict_Next_Generation.html'
        : 'https://kaikki.org';
    final license = _japanese
        ? 'https://www.edrdg.org/edrdg/licence.html'
        : 'https://creativecommons.org/licenses/by-sa/4.0/';
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.t('Dictionary data')),
        content: Text(
          context.l10n.t(
            !_japanese
                ? 'The words come from Wiktionary, by its contributors, via kaikki.org, shortened for the phone. They are licensed under Creative Commons Attribution-ShareAlike 4.0.'
                : 'This app uses JMdict data by the Electronic Dictionary Research and Development Group (EDRDG). The data is licensed under Creative Commons Attribution-ShareAlike 4.0. JMdict is provided without warranty and EDRDG does not endorse this app.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(source),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(context.l10n.t(_japanese ? 'JMdict source' : 'Source')),
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(license),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(context.l10n.t('License')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.t('Close')),
          ),
        ],
      ),
    );
  }
}

/// The meanings of an entry. Long lists start short and can be opened.
class _Senses extends StatefulWidget {
  const _Senses({required this.text, super.key});

  final String text;

  @override
  State<_Senses> createState() => _SensesState();
}

class _SensesState extends State<_Senses> {
  static const int _shortLines = 3;
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final style = DefaultTextStyle.of(context).style.merge(
      TextStyle(color: scheme.onSurfaceVariant, fontSize: 14, height: 1.3),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _shortLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? const Duration(milliseconds: 1)
                  : const Duration(milliseconds: 220),
              alignment: Alignment.topLeft,
              child: Text(
                widget.text,
                style: style,
                maxLines: _open ? null : _shortLines,
                overflow: _open ? null : TextOverflow.ellipsis,
              ),
            ),
            if (long)
              TextButton.icon(
                onPressed: () {
                  Haptics.tap();
                  setState(() => _open = !_open);
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                  foregroundColor: scheme.primary,
                ),
                icon: Icon(
                  _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 20,
                ),
                label: Text(context.l10n.t(_open ? 'Show less' : 'Show more')),
              ),
          ],
        );
      },
    );
  }
}
