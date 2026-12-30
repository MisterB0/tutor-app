import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../dictionary/dictionary_card.dart';
import '../kana/hangul_composer.dart';
import '../kana/kana_data.dart';
import '../kana/romaji.dart';
import '../l10n/app_localizations.dart';
import '../study/korean_words.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import 'deck_picker_sheet.dart';
import 'expressive_components.dart';
import 'hangul_letter.dart';
import 'quiz_widgets.dart';
import 'speak_back_button.dart';

/// A place to try out Korean letters: they join to syllables while typing, and
/// the word below says what it means and how it sounds.
class HangulPlayground extends StatefulWidget {
  const HangulPlayground({
    required this.store,
    required this.onOpenDictionary,
    this.onOpenDeck,
    super.key,
  });

  final LocalLearningStore store;

  /// Where the dictionary can be downloaded.
  final VoidCallback onOpenDictionary;

  /// Opens the deck a word was just added to.
  final ValueChanged<String>? onOpenDeck;

  @override
  State<HangulPlayground> createState() => _HangulPlaygroundState();
}

class _HangulPlaygroundState extends State<HangulPlayground> {
  /// Long enough for the longest words of the course.
  static const _maxLetters = 24;

  final List<String> _letters = [];
  Future<Map<String, String>>? _course;
  bool _hasDictionary = true;
  Timer? _wait;

  /// What the word means, `null` while that is being looked up and empty for
  /// letters that are no word.
  String? _meaning = '';

  String get _word => composeHangul(_letters);

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.store.hasDictionaryData().then((has) {
        if (mounted) setState(() => _hasDictionary = has);
      }),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _course ??= loadKoreanWords(context.l10n.language).then(
      (words) => {
        // The first lesson with a word explains it best.
        for (final word in words.reversed) word.writing: word.meaning,
      },
    );
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _change(VoidCallback change) {
    Haptics.tap();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _wait?.cancel();
    setState(() {
      change();
      _meaning = isHangulWord(_word) ? null : '';
    });
    if (_meaning == null) {
      // Not for every letter of a word typed in one go.
      _wait = Timer(
        const Duration(milliseconds: 250),
        () => unawaited(_lookUp(_word)),
      );
    }
  }

  Future<void> _lookUp(String word) async {
    var meaning = '';
    try {
      meaning = (await _course!)[word] ?? await _fromDictionary(word);
    } catch (_) {
      // Without a meaning the word can still be heard.
    }
    if (mounted && word == _word) setState(() => _meaning = meaning);
  }

  Future<String> _fromDictionary(String word) async {
    final rows = await widget.store.searchDictionary(word, limit: 5);
    return [
      for (final row in rows)
        if ((row['kanji'] as List).contains(word))
          for (final sense in row['senses'] as List) (sense as List).join('; '),
    ].take(3).join('\n');
  }

  /// Same card as from the dictionary: the reading above the meaning.
  void _addToDeck(String word, String meaning) {
    Haptics.tap();
    unawaited(
      addToDeck(
        context,
        widget.store,
        DictionaryCardDraft(
          front: word,
          back: '${Romaji.toRomaji(word)}\n$meaning',
        ),
        onOpenDeck: widget.onOpenDeck,
        // Above the keyboard, so it covers no letters.
        margin: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          _HangulKeyboard.keyHeight(context) * 3 +
              16 +
              View.of(context).viewPadding.bottom /
                  View.of(context).devicePixelRatio,
        ),
      ),
    );
  }

  static final _sounds = {
    for (final letter in KanaData.forScript(KanaScript.hangul))
      letter.char: letter,
  };

  /// How [text] sounds. A lone letter shows all its sounds, one still waiting
  /// at the end of a word only the first.
  static String _reading(String text) =>
      _sounds[text]?.romaji ??
      Romaji.toRomaji(text).replaceAllMapped(
        RegExp('[ㄱ-ㅣ]'),
        // A waiting ㅇ starts the next syllable, where it is silent.
        (match) => match[0] == 'ㅇ'
            ? ''
            : _sounds[match[0]]?.romaji.split(' ').first ?? '',
      );

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _letters.isEmpty ? _empty() : _stage(),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: _HangulKeyboard(
              onLetter: (letter) {
                if (_letters.length >= _maxLetters) return Haptics.warning();
                _change(() => _letters.add(letter));
              },
              onDelete: _letters.isEmpty
                  ? null
                  : () => _change(_letters.removeLast),
              onClear: () => _change(_letters.clear),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _empty() => Text(
    context.l10n.t('Tap letters to build a word, for example ㅁ ㅜ ㄹ.'),
    textAlign: TextAlign.center,
    style: TextStyle(
      color: context.scheme.onSurfaceVariant,
      fontSize: 18,
      height: 1.4,
      fontWeight: FontWeight.w700,
    ),
  );

  Widget _stage() {
    final word = _word;
    final complete = isHangulWord(word);
    // The voice would read a lone letter by its name.
    final spoken = _sounds[word]?.spoken ?? word;
    return Column(
      children: [
        Semantics(
          label: word,
          liveRegion: true,
          excludeSemantics: true,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 14,
            children: [
              for (final (index, syllable) in word.split('').indexed)
                _Syllable(syllable, key: ValueKey(index)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // These lines keep their room, so the word does not jump about.
        Text(
          _reading(word),
          style: TextStyle(
            color: context.scheme.onSurfaceVariant,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: _meaningText(complete),
        ),
        Visibility(
          visible: complete || _sounds.containsKey(word),
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 12,
              children: [
                IconButton.filled(
                  onPressed: () =>
                      unawaited(JapaneseTts.instance.speak(spoken)),
                  tooltip: context.l10n.t('Read aloud'),
                  iconSize: 28,
                  style: IconButton.styleFrom(
                    fixedSize: const Size(72, 56),
                    foregroundColor: context.scheme.onPrimary,
                  ),
                  icon: const Icon(Icons.volume_up_rounded),
                ),
                SlowSpeakButton(spoken),
                if (complete) ...[
                  SpeakBackButton(word, size: 56),
                  IconButton.filledTonal(
                    // A card needs a meaning on its back.
                    onPressed: (_meaning ?? '').isEmpty
                        ? null
                        : () => _addToDeck(word, _meaning!),
                    tooltip: context.l10n.t('Add to deck'),
                    iconSize: 26,
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(56),
                    ),
                    icon: const Icon(Icons.add_card_rounded),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _meaningText(bool complete) {
    final l10n = context.l10n;
    final meaning = _meaning;
    final found = meaning != null && meaning.isNotEmpty;
    final text = !complete
        // A vowel nothing stands in front of is where beginners get stuck.
        ? isHangulVowel(_word[0])
              ? l10n.t(
                  'A syllable starts with a consonant. Put the silent ㅇ in front of a vowel.',
                )
              : _word == 'ㅇ'
              ? l10n.t('Silent at the start of a syllable, ng at the end.')
              : ''
        : found
        ? meaning
        : meaning == null
        ? ''
        : l10n.t(
            _hasDictionary
                ? 'This word is not in the dictionary. You can still listen to it.'
                : 'Download the dictionary once to see what words mean.',
          );
    return Column(
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: found && complete
              ? TextStyle(
                  color: context.x.ink,
                  fontSize: 22,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                )
              : TextStyle(
                  color: context.scheme.onSurfaceVariant,
                  fontSize: 15,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
        ),
        if (complete && meaning == '' && !_hasDictionary)
          TextButton(
            onPressed: widget.onOpenDictionary,
            child: Text(l10n.t('Dictionary')),
          ),
      ],
    );
  }
}

/// A syllable that springs whenever a letter joins it, over its letters.
class _Syllable extends StatelessWidget {
  const _Syllable(this.syllable, {super.key});

  final String syllable;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 6,
    children: [
      PopIn(
        key: ValueKey(syllable),
        child: Container(
          width: 92,
          height: 92,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.x.tile,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Text(
            syllable,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: context.x.ink,
              fontSize: 60,
              height: 1.1,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 3,
        children: [
          for (final (index, letter) in hangulLetters(syllable).indexed)
            PopIn(
              key: ValueKey('$index$letter'),
              child: HangulLetter(letter, size: const Size(24, 24)),
            ),
        ],
      ),
    ],
  );
}

/// The layout of a real Korean keyboard, so what is learned here also works in
/// every other app.
class _HangulKeyboard extends StatefulWidget {
  const _HangulKeyboard({
    required this.onLetter,
    required this.onDelete,
    required this.onClear,
  });

  final ValueChanged<String> onLetter;
  final VoidCallback? onDelete;
  final VoidCallback onClear;

  static double keyHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 500 ? 44 : 72;

  @override
  State<_HangulKeyboard> createState() => _HangulKeyboardState();
}

class _HangulKeyboardState extends State<_HangulKeyboard> {
  static const _rows = ['ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ', 'ㅁㄴㅇㄹㅎㅗㅓㅏㅣ', 'ㅋㅌㅊㅍㅠㅜㅡ'];
  static const _shifted = {
    'ㅂ': 'ㅃ', 'ㅈ': 'ㅉ', 'ㄷ': 'ㄸ', 'ㄱ': 'ㄲ', 'ㅅ': 'ㅆ', 'ㅐ': 'ㅒ', //
    'ㅔ': 'ㅖ',
  };

  /// For the next letter only, like on a phone.
  bool _shift = false;

  @override
  Widget build(BuildContext context) {
    final height = _HangulKeyboard.keyHeight(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / 10;
          return Column(
            children: [
              for (final (index, row) in _rows.indexed)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (index == 2)
                      _action(
                        width: width * 1.5,
                        height: height,
                        icon: Icons.keyboard_arrow_up_rounded,
                        label: 'Double letters',
                        selected: _shift,
                        onTap: () {
                          Haptics.tap();
                          setState(() => _shift = !_shift);
                        },
                      ),
                    for (final key in row.split(''))
                      _key(
                        _shift ? _shifted[key] ?? key : key,
                        Size(width, height),
                      ),
                    if (index == 2)
                      GestureDetector(
                        onLongPress: widget.onDelete == null
                            ? null
                            : widget.onClear,
                        child: _action(
                          width: width * 1.5,
                          height: height,
                          icon: Icons.backspace_outlined,
                          label: 'Delete letter',
                          onTap: widget.onDelete,
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _key(String letter, Size size) {
    final vowel = isHangulVowel(letter);
    return _tile(
      width: size.width,
      height: size.height,
      color: HangulLetter.background(context, vowel),
      radius: HangulLetter.radius(vowel, Size.square(size.width - 4)),
      label: letter,
      onTap: () {
        widget.onLetter(letter);
        if (_shift) setState(() => _shift = false);
      },
      child: Text(
        letter,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: vowel ? context.scheme.onPrimary : context.x.ink,
          fontSize: 27,
          height: 1.1,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _action({
    required double width,
    required double height,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool selected = false,
  }) => _tile(
    width: width,
    height: height,
    color: selected ? context.x.ink : context.x.tile,
    radius: BorderRadius.circular(14),
    label: context.l10n.t(label),
    selected: selected,
    onTap: onTap,
    child: Icon(
      icon,
      size: 26,
      color: selected
          ? context.scheme.surface
          : context.scheme.primary.withValues(alpha: onTap == null ? 0.4 : 1),
    ),
  );

  Widget _tile({
    required double width,
    required double height,
    required Color color,
    required BorderRadius radius,
    required String label,
    required VoidCallback? onTap,
    required Widget child,
    bool? selected,
  }) => SizedBox(
    width: width,
    height: height,
    child: Padding(
      padding: const EdgeInsets.all(2),
      child: ExpressiveTile(
        color: color,
        radius: radius,
        padding: EdgeInsets.zero,
        semanticLabel: label,
        selected: selected,
        onTap: onTap,
        child: Center(child: child),
      ),
    ),
  );
}
