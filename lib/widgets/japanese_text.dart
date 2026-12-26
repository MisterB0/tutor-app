// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../path/furigana.dart';

/// A [Text] that shows known words in kanji with their reading above, when
/// [Furigana.enabled] is on.
class JapaneseText extends StatelessWidget {
  const JapaneseText(this.text, {this.style, this.textAlign, super.key});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final pieces = Furigana.enabled ? Furigana.split(text) : null;
    if (pieces == null || pieces.every((piece) => piece.reading == null)) {
      return Text(text, style: style, textAlign: textAlign);
    }
    final base = DefaultTextStyle.of(context).style.merge(style);
    final size = base.fontSize ?? 14;
    return Text.rich(
      TextSpan(
        children: [
          for (final piece in pieces)
            if (piece.reading case final reading?)
              WidgetSpan(
                alignment: PlaceholderAlignment.bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      reading,
                      style: base.copyWith(fontSize: size * 0.5, height: 1.1),
                    ),
                    Text(piece.text, style: base),
                  ],
                ),
              )
            else
              TextSpan(text: piece.text),
        ],
      ),
      style: base,
      textAlign: textAlign,
    );
  }
}
