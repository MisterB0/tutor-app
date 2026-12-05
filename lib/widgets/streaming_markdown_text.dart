// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../chat/streaming_text_controller.dart';
import '../theme/app_theme.dart';

/// Renders streaming assistant text with a per-character fade-in.
///
/// Uses a small inline markdown renderer (headings, lists, **bold**, *italic*,
/// `code`, fenced code). When the stream is done the chat swaps to the full
/// markdown renderer.
class StreamingMarkdownText extends StatefulWidget {
  const StreamingMarkdownText({required this.controller, super.key});

  final StreamingTextController controller;

  @override
  State<StreamingMarkdownText> createState() => _StreamingMarkdownTextState();
}

class _StreamingMarkdownTextState extends State<StreamingMarkdownText> {
  final _MiniMarkdownParser _parser = _MiniMarkdownParser();

  /// Widgets of finished lines that are no longer fading. Reusing the same
  /// instance lets Flutter skip them on every animation frame.
  final Map<int, Widget> _settled = {};

  /// Style of the last build. Cached line widgets are dropped when the theme
  /// changes so they do not keep the old colours.
  TextStyle? _lastBase;
  Color? _lastCodeBackground;

  @override
  void didUpdateWidget(covariant StreamingMarkdownText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _parser.reset();
      _settled.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final base = TextStyle(
      color: scheme.primary,
      fontSize: 16,
      height: 1.18,
      fontWeight: FontWeight.w600,
    );
    final codeBackground = scheme.primary.withValues(alpha: 0.12);
    if (base != _lastBase || codeBackground != _lastCodeBackground) {
      _settled.clear();
      _lastBase = base;
      _lastCodeBackground = codeBackground;
    }
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final now = controller.nowMicros;
        final tailStart = controller.tailStart(now);
        final lines = _parser.parse(controller.text);
        final doneCount = _parser.doneCount;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < lines.length; i++)
              if (i < doneCount && lines[i].end <= tailStart)
                _settled[i] ??= _buildLine(
                  lines[i],
                  controller,
                  now,
                  tailStart,
                  base,
                  codeBackground,
                )
              else
                _buildLine(
                  lines[i],
                  controller,
                  now,
                  tailStart,
                  base,
                  codeBackground,
                ),
          ],
        );
      },
    );
  }

  Widget _buildLine(
    _Line line,
    StreamingTextController controller,
    int now,
    int tailStart,
    TextStyle base,
    Color codeBackground,
  ) {
    switch (line.kind) {
      case _Kind.blank:
        return const SizedBox(height: 6);
      case _Kind.fence:
        return const SizedBox(height: 2);
      case _Kind.code:
        return Text.rich(
          TextSpan(
            children: _spans(
              line.segments,
              base.copyWith(
                fontFamily: 'monospace',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                backgroundColor: codeBackground,
              ),
              codeBackground,
              controller,
              now,
              tailStart,
            ),
          ),
        );
      case _Kind.heading:
        final size = switch (line.level) {
          1 => 23.0,
          2 => 20.0,
          _ => 18.0,
        };
        return Padding(
          padding: const EdgeInsets.only(top: 9, bottom: 4),
          child: Text.rich(
            TextSpan(
              children: _spans(
                line.segments,
                base.copyWith(fontSize: size, fontWeight: FontWeight.w800),
                codeBackground,
                controller,
                now,
                tailStart,
              ),
            ),
          ),
        );
      case _Kind.bullet:
      case _Kind.ordered:
        return Padding(
          padding: EdgeInsets.only(left: line.indent * 14.0, bottom: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: line.kind == _Kind.bullet ? 18 : 26,
                child: Text(
                  line.kind == _Kind.bullet ? '•' : line.marker,
                  style: base,
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: _spans(
                      line.segments,
                      base,
                      codeBackground,
                      controller,
                      now,
                      tailStart,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      case _Kind.paragraph:
        if (line.segments.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(
            TextSpan(
              children: _spans(
                line.segments,
                base,
                codeBackground,
                controller,
                now,
                tailStart,
              ),
            ),
          ),
        );
    }
  }

  List<InlineSpan> _spans(
    List<_Seg> segments,
    TextStyle base,
    Color codeBackground,
    StreamingTextController controller,
    int now,
    int tailStart,
  ) {
    final spans = <InlineSpan>[];
    for (final seg in segments) {
      var style = base;
      if (seg.bold) style = style.copyWith(fontWeight: FontWeight.w800);
      if (seg.italic) style = style.copyWith(fontStyle: FontStyle.italic);
      if (seg.code) {
        style = style.copyWith(
          fontFamily: 'monospace',
          fontSize: (base.fontSize ?? 16) - 1,
          backgroundColor: codeBackground,
        );
      }
      final end = seg.start + seg.text.length;
      if (end <= tailStart) {
        spans.add(TextSpan(text: seg.text, style: style));
        continue;
      }
      final split = (tailStart - seg.start).clamp(0, seg.text.length);
      if (split > 0) {
        spans.add(TextSpan(text: seg.text.substring(0, split), style: style));
      }
      final color = style.color ?? base.color ?? const Color(0xFF000000);
      var index = seg.start + split;
      for (final rune in seg.text.substring(split).runes) {
        final char = String.fromCharCode(rune);
        final alpha = controller.alphaAt(index, now);
        spans.add(
          TextSpan(
            text: char,
            style: style.copyWith(color: color.withValues(alpha: alpha)),
          ),
        );
        index += char.length;
      }
    }
    return spans;
  }
}

enum _Kind { blank, paragraph, heading, bullet, ordered, code, fence }

class _Seg {
  const _Seg(
    this.text, {
    required this.start,
    this.bold = false,
    this.italic = false,
    this.code = false,
  });

  final String text;

  /// Index of the first character of [text] in the full streamed string.
  final int start;
  final bool bold;
  final bool italic;
  final bool code;
}

class _Line {
  const _Line(
    this.kind, {
    this.segments = const [],
    this.level = 0,
    this.marker = '',
    this.indent = 0,
  });

  final _Kind kind;
  final List<_Seg> segments;
  final int level;
  final String marker;
  final int indent;

  /// Index just after the last character of this line in the streamed string,
  /// or -1 when the line has no visible text.
  int get end =>
      segments.isEmpty ? -1 : segments.last.start + segments.last.text.length;
}

/// Incremental line-based parser. Completed lines are cached; only the last,
/// still growing line is parsed again on every frame.
class _MiniMarkdownParser {
  final List<_Line> _done = [];
  int _consumed = 0;
  bool _inFence = false;

  int get doneCount => _done.length;
  static final RegExp _headingPattern = RegExp(r'^(#{1,3})\s+');
  static final RegExp _bulletPattern = RegExp(r'^[-*+]\s+');
  static final RegExp _orderedPattern = RegExp(r'^(\d{1,3}[.)])\s+');

  void reset() {
    _done.clear();
    _consumed = 0;
    _inFence = false;
  }

  List<_Line> parse(String text) {
    if (text.length < _consumed) reset();
    var pos = _consumed;
    while (true) {
      final newline = text.indexOf('\n', pos);
      if (newline < 0) break;
      final result = _parseLine(text.substring(pos, newline), pos, _inFence);
      _done.add(result.$1);
      _inFence = result.$2;
      pos = newline + 1;
    }
    _consumed = pos;
    final tail = _parseLine(text.substring(pos), pos, _inFence).$1;
    return [..._done, tail];
  }

  (_Line, bool) _parseLine(String line, int base, bool inFence) {
    final trimmed = line.trimLeft();
    final indentChars = line.length - trimmed.length;

    if (trimmed.startsWith('```')) {
      return (const _Line(_Kind.fence), !inFence);
    }
    if (inFence) {
      return (
        _Line(
          _Kind.code,
          segments: line.isEmpty
              ? const []
              : [_Seg(line, start: base, code: true)],
        ),
        true,
      );
    }
    if (trimmed.isEmpty) return (const _Line(_Kind.blank), false);

    final heading = _headingPattern.firstMatch(trimmed);
    if (heading != null) {
      final contentStart = indentChars + heading.end;
      return (
        _Line(
          _Kind.heading,
          level: heading.group(1)!.length,
          segments: _inline(line.substring(contentStart), base + contentStart),
        ),
        false,
      );
    }
    final bullet = _bulletPattern.firstMatch(trimmed);
    if (bullet != null) {
      final contentStart = indentChars + bullet.end;
      return (
        _Line(
          _Kind.bullet,
          indent: indentChars ~/ 2,
          segments: _inline(line.substring(contentStart), base + contentStart),
        ),
        false,
      );
    }
    final ordered = _orderedPattern.firstMatch(trimmed);
    if (ordered != null) {
      final contentStart = indentChars + ordered.end;
      return (
        _Line(
          _Kind.ordered,
          indent: indentChars ~/ 2,
          marker: ordered.group(1)!,
          segments: _inline(line.substring(contentStart), base + contentStart),
        ),
        false,
      );
    }
    return (_Line(_Kind.paragraph, segments: _inline(line, base)), false);
  }

  /// Parses **bold**, *italic*, _italic_ and `code`. Unclosed markers apply to
  /// the rest of the line so styling shows up while the text is still streaming.
  List<_Seg> _inline(String line, int base) {
    final segments = <_Seg>[];
    var bold = false;
    var italic = false;
    var code = false;
    var runStart = 0;

    void flush(int end) {
      if (end > runStart) {
        segments.add(
          _Seg(
            line.substring(runStart, end),
            start: base + runStart,
            bold: bold,
            italic: italic,
            code: code,
          ),
        );
      }
    }

    bool isSpace(int i) =>
        i < 0 || i >= line.length || line[i] == ' ' || line[i] == '\t';
    bool isWord(int i) {
      if (i < 0 || i >= line.length) return false;
      final c = line.codeUnitAt(i);
      return (c >= 48 && c <= 57) ||
          (c >= 65 && c <= 90) ||
          (c >= 97 && c <= 122) ||
          c > 127;
    }

    var i = 0;
    while (i < line.length) {
      final ch = line[i];
      if (ch == '`') {
        flush(i);
        code = !code;
        i++;
        runStart = i;
        continue;
      }
      if (!code) {
        if (ch == '*' && i + 1 < line.length && line[i + 1] == '*') {
          flush(i);
          bold = !bold;
          i += 2;
          runStart = i;
          continue;
        }
        if (ch == '*') {
          final toggles = italic ? !isSpace(i - 1) : !isSpace(i + 1);
          if (toggles) {
            flush(i);
            italic = !italic;
            i++;
            runStart = i;
            continue;
          }
        }
        if (ch == '_') {
          final toggles = italic
              ? (!isSpace(i - 1) && !isWord(i + 1))
              : (!isWord(i - 1) && !isSpace(i + 1));
          if (toggles) {
            flush(i);
            italic = !italic;
            i++;
            runStart = i;
            continue;
          }
        }
      }
      i++;
    }
    flush(line.length);
    return segments;
  }
}
