import 'dart:convert';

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
      final jsonString = await rootBundle.loadString('assets/kana/strokes.json');
      final map = jsonDecode(jsonString) as Map<String, dynamic>;
      _rawStrokes = map.map(
        (key, value) => MapEntry(
          key,
          (value as List<dynamic>).map((e) => e.toString()).toList(),
        ),
      );
    } catch (_) {
      _rawStrokes = {};
    }
  }

  static List<String> getRawStrokePaths(String char) {
    return _rawStrokes?[char] ?? const [];
  }

  /// True when stroke data for [char] is bundled, so the UI can hide the
  /// stroke-order and writing features instead of showing an empty canvas.
  static bool hasStrokes(String char) => getRawStrokePaths(char).isNotEmpty;

  static List<Path> getParsedPaths(String char) {
    if (_parsedPaths.containsKey(char)) return _parsedPaths[char]!;
    final rawList = getRawStrokePaths(char);
    final list = <Path>[];
    for (final s in rawList) {
      try {
        list.add(parseSvgPathStringToFlutterPath(s));
      } catch (_) {}
    }
    _parsedPaths[char] = list;
    return list;
  }
}
