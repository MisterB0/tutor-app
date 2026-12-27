import 'dart:convert';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_parsing/path_parsing.dart';

class SvgPathProxy extends PathProxy {
  final Path path = Path();

  @override
  void close() {
    path.close();
  }

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) {
    path.cubicTo(x1, y1, x2, y2, x3, y3);
  }

  @override
  void lineTo(double x, double y) {
    path.lineTo(x, y);
  }

  @override
  void moveTo(double x, double y) {
    path.moveTo(x, y);
  }
}

Path parseSvgPathStringToFlutterPath(String svgPathString) {
  final proxy = SvgPathProxy();
  writeSvgPathDataToPath(svgPathString, proxy);
  return proxy.path;
}

abstract final class KanaStrokes {
  static Map<String, List<String>>? _rawStrokes;
  static final Map<String, List<Path>> _parsedPaths = {};

  static Future<void> load() async {
    if (_rawStrokes != null) return;
    try {
      final strokes = <String, List<String>>{};
      for (final file in const [
        'strokes.json',
        'kanji_strokes.json',
        'hangul_strokes.json',
      ]) {
        // Decoded here: loadString hands large files to another isolate,
        // which widget tests never wait for.
        final bytes = await rootBundle.load('assets/kana/$file');
        final map =
            jsonDecode(utf8.decode(Uint8List.sublistView(bytes)))
                as Map<String, dynamic>;
        for (final MapEntry(:key, :value) in map.entries) {
          strokes[key] = [for (final path in value as List<dynamic>) '$path'];
        }
      }
      _rawStrokes = strokes;
    } catch (_) {
      _rawStrokes = {};
    }
  }

  static List<String> getRawStrokePaths(String char) {
    return _rawStrokes?[char] ?? const [];
  }

  /// True when [char] can be drawn, so the UI can hide the stroke-order and
  /// writing features instead of showing an empty canvas.
  static bool hasStrokes(String char) => getParsedPaths(char).isNotEmpty;

  static List<Path> getParsedPaths(String char) {
    if (_parsedPaths.containsKey(char)) return _parsedPaths[char]!;
    final list = <Path>[];
    for (final s in getRawStrokePaths(char)) {
      try {
        list.add(parseSvgPathStringToFlutterPath(s));
      } catch (_) {}
    }
    if (list.isEmpty) list.addAll(_compose(char));
    // Not cached before the data is loaded, or it would stay empty.
    if (_rawStrokes == null) return list;
    _parsedPaths[char] = list;
    return list;
  }

  /// Only the basic characters are bundled. Voiced kana are the base plus two
  /// ticks or a circle, combined kana are a large and a small character.
  static List<Path> _compose(String char) {
    if (char.length == 2) {
      final large = getParsedPaths(char[0]);
      // The small ゃ ゅ ょ sit one code point before the large ones.
      final small = getParsedPaths(
        String.fromCharCode(char.codeUnitAt(1) + 1),
      );
      if (large.isEmpty || small.isEmpty) return const [];
      return [
        for (final path in large) _place(path, 0.66, 0, 20),
        for (final path in small) _place(path, 0.5, 56, 46),
      ];
    }
    final code = char.codeUnitAt(0);
    // が follows か; ぱ is two after は.
    for (final offset in const [1, 2]) {
      final base = String.fromCharCode(code - offset);
      if (offset == 2 && !'はひふへほハヒフヘホ'.contains(base)) continue;
      final paths = _rawStrokes?[base] == null
          ? const <Path>[]
          : getParsedPaths(base);
      if (paths.isEmpty) continue;
      return [
        for (final path in paths) _place(path, 0.9, 0, 10),
        if (offset == 1) ...[
          parseSvgPathStringToFlutterPath('M80,11L89,24'),
          parseSvgPathStringToFlutterPath('M92,7L101,20'),
        ] else
          parseSvgPathStringToFlutterPath(
            'M92,5C97,5 101,9 101,14C101,19 97,23 92,23'
            'C87,23 83,19 83,14C83,9 87,5 92,5',
          ),
      ];
    }
    return const [];
  }

  static Path _place(Path path, double scale, double dx, double dy) =>
      path.transform(
        Float64List.fromList([
          scale, 0, 0, 0, //
          0, scale, 0, 0,
          0, 0, 1, 0,
          dx, dy, 0, 1,
        ]),
      );
}
