import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../kana/hangul_composer.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';
import 'hangul_letter.dart';

/// An exercise: the letters of [word] lie mixed up below its empty syllables
/// and are dragged, or tapped, to their place. Once [checked], the letters melt
/// into finished syllables that show what was right.
class HangulBuilder extends StatefulWidget {
  const HangulBuilder({
    required this.word,
    required this.checked,
    required this.onChanged,
    super.key,
  });

  final String word;
  final bool checked;

  /// The word that was built, or `null` while places are empty.
  final ValueChanged<String?> onChanged;

  @override
  State<HangulBuilder> createState() => _HangulBuilderState();
}

class _HangulBuilderState extends State<HangulBuilder> {
  static const _gap = 4.0;
  static const _piece = Size(54, 54);

  /// The letters each syllable needs, in the order they are read.
  late final List<List<String>> _syllables = [
    for (final syllable in widget.word.split('')) hangulLetters(syllable),
  ];

  /// What belongs in each place, all syllables in a row.
  late final List<String> _wanted = _syllables.expand((s) => s).toList();
  late final List<String> _pieces = [..._wanted]..shuffle(math.Random());

  /// Which piece lies in each place.
  late final List<int?> _placed = List.filled(_wanted.length, null);

  bool _fits(int piece, int place) =>
      isHangulVowel(_pieces[piece]) == isHangulVowel(_wanted[place]);

  void _put(int piece, int? place) {
    Haptics.tap();
    setState(() {
      final from = _placed.indexOf(piece);
      if (from >= 0) _placed[from] = null;
      if (place != null) {
        // Coming from another place, the two swap.
        if (from >= 0) _placed[from] = _placed[place];
        _placed[place] = piece;
      }
    });
    widget.onChanged(
      _placed.contains(null)
          ? null
          : composeHangul([for (final piece in _placed) _pieces[piece!]]),
    );
  }

  /// Puts a tapped piece where the next one of its kind is missing.
  void _putNext(int piece) {
    for (var place = 0; place < _placed.length; place++) {
      if (_placed[place] == null && _fits(piece, place)) {
        return _put(piece, place);
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final block = math.min(128.0, (constraints.maxWidth - 24) / 3);
      var first = 0;
      final blocks = <Widget>[];
      for (final letters in _syllables) {
        blocks.add(
          SizedBox.square(
            dimension: block,
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween(begin: 0.8, end: 1.0).animate(animation),
                  child: child,
                ),
              ),
              child: widget.checked
                  ? _finished(first, letters, block)
                  : _open(first, letters, block),
            ),
          ),
        );
        first += letters.length;
      }
      return Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: blocks,
          ),
          if (!widget.checked) ...[
            const SizedBox(height: 20),
            Text(
              context.l10n.t('Drag the letters to their place.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.scheme.onSurfaceVariant,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var piece = 0; piece < _pieces.length; piece++)
                  // Leaves its gap, so the others stay where they are.
                  _placed.contains(piece)
                      ? SizedBox.fromSize(size: _piece)
                      : _draggable(piece, _piece, () => _putNext(piece)),
              ],
            ),
          ],
        ],
      );
    },
  );

  /// The places of a syllable, arranged like the letters in it.
  Widget _open(int first, List<String> letters, double size) {
    final ends = letters.length - 2;
    final lying = isLyingVowel(letters[1]);
    // Beside each other the first two get more height than what is below.
    final row = !lying
        ? (size - _gap) / 2.6
        : ends == 0
        ? (size - _gap) / 2
        : (size - 2 * _gap) / 3;
    final half = (size - _gap) / 2;
    final top = ends == 0 ? size : row * 1.6;
    return Column(
      key: const ValueKey('open'),
      spacing: _gap,
      children: [
        if (lying) ...[
          _place(first, Size(size, row)),
          _place(first + 1, Size(size, row)),
        ] else
          Row(
            spacing: _gap,
            children: [
              _place(first, Size(half, top)),
              _place(first + 1, Size(half, top)),
            ],
          ),
        if (ends > 0)
          Row(
            spacing: _gap,
            children: [
              for (var end = 0; end < ends; end++)
                _place(first + 2 + end, Size(ends == 1 ? size : half, row)),
            ],
          ),
      ],
    );
  }

  Widget _place(int place, Size size) {
    final vowel = isHangulVowel(_wanted[place]);
    final piece = _placed[place];
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => _fits(details.data, place),
      onAcceptWithDetails: (details) => _put(details.data, place),
      builder: (context, coming, _) {
        if (piece != null && coming.isEmpty) {
          return _draggable(piece, size, () => _put(piece, null));
        }
        final color = HangulLetter.background(context, vowel);
        return Semantics(
          label: context.l10n.t('Empty place'),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(
              color: color.withValues(alpha: coming.isEmpty ? 0.12 : 0.45),
              borderRadius: HangulLetter.radius(vowel, size),
              border: Border.all(
                color: vowel ? color : context.scheme.outline,
                width: coming.isEmpty ? 1.5 : 3,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _draggable(int piece, Size size, VoidCallback onTap) {
    final letter = HangulLetter(_pieces[piece], size: size);
    return Draggable<int>(
      data: piece,
      // The letter hangs over the finger, not under it.
      dragAnchorStrategy: (_, _, _) =>
          Offset(_piece.width / 2, _piece.height * 0.9),
      feedbackOffset: Offset(0, -_piece.height * 0.4),
      onDragStarted: Haptics.tap,
      feedback: Transform.scale(
        scale: 1.2,
        child: DefaultTextStyle(
          style: DefaultTextStyle.of(context).style,
          child: HangulLetter(_pieces[piece], size: _piece),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.25, child: letter),
      child: Semantics(
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: PopIn(child: letter),
        ),
      ),
    );
  }

  Widget _finished(int first, List<String> letters, double size) {
    final built = [
      for (var i = 0; i < letters.length; i++)
        if (_placed[first + i] case final piece?) _pieces[piece],
    ];
    final right = built.join() == letters.join();
    final x = context.x;
    return Container(
      key: const ValueKey('finished'),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: right ? x.knowContainer : x.practiceContainer,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: right ? x.know : x.practice, width: 2),
      ),
      child: Text(
        composeHangul(built),
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: x.ink,
          fontSize: size * 0.6,
          height: 1.1,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
