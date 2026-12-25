import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../kana/kana_strokes.dart';
import '../kana/stroke_matcher.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';

class StrokeCanvasPreview extends StatefulWidget {
  const StrokeCanvasPreview({
    required this.char,
    this.size = 220,
    this.showNumbers = true,
    this.autoPlay = true,
    super.key,
  });

  final String char;
  final double size;
  final bool showNumbers;
  final bool autoPlay;

  @override
  State<StrokeCanvasPreview> createState() => _StrokeCanvasPreviewState();
}

class _StrokeCanvasPreviewState extends State<StrokeCanvasPreview>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  List<Path> _strokePaths = [];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _initStrokes();
  }

  @override
  void didUpdateWidget(covariant StrokeCanvasPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.char != widget.char) {
      _initStrokes();
    }
  }

  Future<void> _initStrokes() async {
    await KanaStrokes.load();
    final paths = KanaStrokes.getParsedPaths(widget.char);
    if (!mounted) return;
    setState(() {
      _strokePaths = paths;
    });

    final disableAnim = MediaQuery.of(context).disableAnimations;
    if (disableAnim) {
      _controller.value = 1.0;
    } else if (widget.autoPlay) {
      _controller.reset();
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  void replay() {
    if (_strokePaths.isEmpty) return;
    _controller.reset();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return CustomPaint(
                size: Size(widget.size, widget.size),
                painter: _StrokeCanvasPainter(
                  strokePaths: _strokePaths,
                  progress: _controller.value,
                  showNumbers: widget.showNumbers,
                  color: scheme.primary,
                  templateColor: scheme.outlineVariant.withValues(alpha: 0.3),
                  numberColor: scheme.secondary,
                ),
              );
            },
          ),
          Positioned(
            right: 4,
            bottom: 4,
            child: IconButton.filledTonal(
              onPressed: replay,
              icon: const Icon(Icons.replay_rounded, size: 18),
              tooltip: context.l10n.t('Replay stroke order'),
            ),
          ),
        ],
      ),
    );
  }
}

class _StrokeCanvasPainter extends CustomPainter {
  _StrokeCanvasPainter({
    required this.strokePaths,
    required this.progress,
    required this.showNumbers,
    required this.color,
    required this.templateColor,
    required this.numberColor,
  });

  final List<Path> strokePaths;
  final double progress;
  final bool showNumbers;
  final Color color;
  final Color templateColor;
  final Color numberColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (strokePaths.isEmpty) return;

    // KanjiVG ViewBox is 109x109
    final scale = size.width / 109.0;
    canvas.scale(scale, scale);

    final templatePaint = Paint()
      ..color = templateColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Draw background guide template
    for (final path in strokePaths) {
      canvas.drawPath(path, templatePaint);
    }

    // Total stroke progress
    final totalStrokes = strokePaths.length;
    final currentStrokeFloat = progress * totalStrokes;
    final activeIndex = currentStrokeFloat.floor().clamp(0, totalStrokes - 1);
    final activeSubProgress = (currentStrokeFloat - activeIndex).clamp(0.0, 1.0);

    // Draw completed strokes
    for (var i = 0; i < activeIndex; i++) {
      canvas.drawPath(strokePaths[i], strokePaint);
    }

    // Draw active animated stroke
    if (activeIndex < totalStrokes && progress > 0) {
      final activePath = strokePaths[activeIndex];
      final metrics = activePath.computeMetrics().toList();
      for (final metric in metrics) {
        final extract = metric.extractPath(0, metric.length * activeSubProgress);
        canvas.drawPath(extract, strokePaint);
      }
    }

    // Draw stroke numbers at start points
    if (showNumbers) {
      for (var i = 0; i < strokePaths.length; i++) {
        final metrics = strokePaths[i].computeMetrics().toList();
        if (metrics.isEmpty) continue;
        final startPos = metrics.first.getTangentForOffset(0)?.position;
        if (startPos != null) {
          final tp = TextPainter(
            text: TextSpan(
              text: '${i + 1}',
              style: TextStyle(
                color: numberColor,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(startPos.dx - 12, startPos.dy - 12));
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StrokeCanvasPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.strokePaths != strokePaths ||
        oldDelegate.color != color ||
        oldDelegate.templateColor != templateColor ||
        oldDelegate.numberColor != numberColor ||
        oldDelegate.showNumbers != showNumbers;
  }
}

class StrokeCanvasWriter extends StatefulWidget {
  const StrokeCanvasWriter({
    required this.char,
    required this.onCompleted,
    this.size = 280,
    this.showTemplate = true,
    this.alwaysHint = false,
    super.key,
  });

  final String char;
  final ValueChanged<int> onCompleted; // returns total error count

  /// Highlights the next stroke from the start, not only after mistakes.
  final bool alwaysHint;
  final double size;
  final bool showTemplate;

  @override
  State<StrokeCanvasWriter> createState() => _StrokeCanvasWriterState();
}

class _StrokeCanvasWriterState extends State<StrokeCanvasWriter> {
  List<Path> _templatePaths = [];
  int _completedStrokes = 0;
  List<Offset> _activeUserPoints = [];
  int _currentStrokeErrors = 0;
  int _totalErrorCount = 0;
  bool _showHintForActiveStroke = false;

  @override
  void initState() {
    super.initState();
    _initStrokes();
  }

  @override
  void didUpdateWidget(covariant StrokeCanvasWriter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.char != widget.char) {
      _initStrokes();
    }
  }

  Future<void> _initStrokes() async {
    await KanaStrokes.load();
    final paths = KanaStrokes.getParsedPaths(widget.char);
    if (!mounted) return;
    setState(() {
      _templatePaths = paths;
      _completedStrokes = 0;
      _activeUserPoints = [];
      _currentStrokeErrors = 0;
      _totalErrorCount = 0;
      _showHintForActiveStroke = false;
    });
  }

  void _onPanStart(DragStartDetails details) {
    if (_completedStrokes >= _templatePaths.length) return;
    setState(() {
      _activeUserPoints = [details.localPosition];
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_completedStrokes >= _templatePaths.length) return;
    setState(() {
      // A new list, or the painter sees the same one and draws nothing.
      _activeUserPoints = [..._activeUserPoints, details.localPosition];
    });
  }

  void _onPanEnd(DragEndDetails details) {
    if (_completedStrokes >= _templatePaths.length || _activeUserPoints.length < 2) {
      setState(() => _activeUserPoints = []);
      return;
    }

    final targetPath = _templatePaths[_completedStrokes];
    final isMatch = StrokeMatcher.matchStroke(
      userPoints: _activeUserPoints,
      templatePath: targetPath,
      bounds: Size(widget.size, widget.size),
    );

    if (isMatch) {
      Haptics.success();
      setState(() {
        _completedStrokes++;
        _activeUserPoints = [];
        _currentStrokeErrors = 0;
        _showHintForActiveStroke = false;
      });

      if (_completedStrokes >= _templatePaths.length) {
        widget.onCompleted(_totalErrorCount);
      }
    } else {
      Haptics.warning();
      setState(() {
        _activeUserPoints = [];
        _currentStrokeErrors++;
        _totalErrorCount++;
        if (_currentStrokeErrors >= 2) {
          _showHintForActiveStroke = true;
        }
      });
    }
  }

  void _onPanCancel() {
    if (_activeUserPoints.isEmpty) return;
    setState(() => _activeUserPoints = []);
  }

  void reset() {
    setState(() {
      _completedStrokes = 0;
      _activeUserPoints = [];
      _currentStrokeErrors = 0;
      _totalErrorCount = 0;
      _showHintForActiveStroke = false;
    });
  }

  void skip() {
    setState(() {
      _completedStrokes = _templatePaths.length;
      _activeUserPoints = [];
    });
    widget.onCompleted(_totalErrorCount + 3);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          onPanCancel: _onPanCancel,
          child: Container(
            width: widget.size,
            height: widget.size,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
            ),
            // The border is painted on top instead of inset, so the drawing
            // surface is exactly widget.size and touch coordinates map 1:1.
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _StrokeCanvasWriterPainter(
                templatePaths: _templatePaths,
                completedStrokes: _completedStrokes,
                activeUserPoints: _activeUserPoints,
                showTemplate: widget.showTemplate,
                showHint: widget.alwaysHint || _showHintForActiveStroke,
                color: scheme.primary,
                templateColor: scheme.outlineVariant.withValues(alpha: 0.25),
                hintColor: scheme.tertiary,
                onHintColor: scheme.onTertiary,
                userStrokeColor: scheme.secondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: reset,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(context.l10n.t('Reset')),
            ),
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: skip,
              icon: const Icon(Icons.skip_next_rounded, size: 18),
              label: Text(context.l10n.t('Skip')),
            ),
          ],
        ),
      ],
    );
  }
}

class _StrokeCanvasWriterPainter extends CustomPainter {
  _StrokeCanvasWriterPainter({
    required this.templatePaths,
    required this.completedStrokes,
    required this.activeUserPoints,
    required this.showTemplate,
    required this.showHint,
    required this.color,
    required this.templateColor,
    required this.hintColor,
    required this.onHintColor,
    required this.userStrokeColor,
  });

  final List<Path> templatePaths;
  final int completedStrokes;
  final List<Offset> activeUserPoints;
  final bool showTemplate;
  final bool showHint;
  final Color color;
  final Color templateColor;
  final Color hintColor;
  final Color onHintColor;
  final Color userStrokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (templatePaths.isEmpty) return;

    final scale = size.width / 109.0;
    canvas.scale(scale, scale);

    final bgTemplatePaint = Paint()
      ..color = templateColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final hintPaint = Paint()
      ..color = hintColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final completedPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Draw background guide template if enabled
    if (showTemplate) {
      for (final path in templatePaths) {
        canvas.drawPath(path, bgTemplatePaint);
      }
    }

    // Draw hint for current stroke if 2 mistakes occurred
    if (showHint && completedStrokes < templatePaths.length) {
      canvas.drawPath(templatePaths[completedStrokes], hintPaint);
    }

    // Draw snapped completed strokes
    for (var i = 0; i < completedStrokes; i++) {
      canvas.drawPath(templatePaths[i], completedPaint);
    }

    // Where the next stroke starts and which way it runs. Without the guide
    // this is part of the hint.
    if ((showTemplate || showHint) && completedStrokes < templatePaths.length) {
      _paintDirection(canvas, templatePaths[completedStrokes]);
    }

    // Draw active user touch stroke (in unscaled canvas pixels)
    if (activeUserPoints.length >= 2) {
      canvas.save();
      canvas.scale(1.0 / scale, 1.0 / scale);

      final userPaint = Paint()
        ..color = userStrokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final userPath = Path()..moveTo(activeUserPoints.first.dx, activeUserPoints.first.dy);
      for (var i = 1; i < activeUserPoints.length; i++) {
        userPath.lineTo(activeUserPoints[i].dx, activeUserPoints[i].dy);
      }
      canvas.drawPath(userPath, userPaint);
      canvas.restore();
    }
  }

  /// A thin arrow inside [stroke], bent like it and pointing the way it runs.
  void _paintDirection(Canvas canvas, Path stroke) {
    final metrics = stroke.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final tip = metric.length * 0.82;
    final end = metric.getTangentForOffset(tip);
    if (end == null) return;
    final paint = Paint()
      // The hinted stroke is already in the hint colour.
      ..color = showHint ? onHintColor : hintColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(metric.extractPath(metric.length * 0.15, tip), paint);
    final back = -end.vector;
    Offset wing(double angle) =>
        end.position +
        Offset(
              back.dx * math.cos(angle) - back.dy * math.sin(angle),
              back.dx * math.sin(angle) + back.dy * math.cos(angle),
            ) *
            4;
    canvas.drawPath(
      Path()
        ..moveTo(wing(0.7).dx, wing(0.7).dy)
        ..lineTo(end.position.dx, end.position.dy)
        ..lineTo(wing(-0.7).dx, wing(-0.7).dy),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _StrokeCanvasWriterPainter oldDelegate) {
    return oldDelegate.completedStrokes != completedStrokes ||
        oldDelegate.activeUserPoints != activeUserPoints ||
        oldDelegate.showHint != showHint ||
        oldDelegate.templatePaths != templatePaths ||
        oldDelegate.showTemplate != showTemplate ||
        oldDelegate.color != color ||
        oldDelegate.templateColor != templateColor ||
        oldDelegate.hintColor != hintColor ||
        oldDelegate.userStrokeColor != userStrokeColor;
  }
}
