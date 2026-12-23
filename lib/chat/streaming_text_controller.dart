import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Paces streamed model output so it appears character by character.
///
/// Chunks from the model arrive in bursts (one token at a time). The controller
/// measures how fast text arrives (characters per second), releases characters
/// at that smoothed speed and exposes a per-character fade-in. Slow generation
/// gives slower, longer fades; fast generation gives quick, short fades.
class StreamingTextController extends ChangeNotifier {
  StreamingTextController({int Function()? clock})
    : _clock = clock ?? _stopwatchClock();

  static int Function() _stopwatchClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsedMicroseconds;
  }

  static const double _minRate = 14; // chars per second
  static const double _maxRate = 260;
  static const int _rateWindowMicros = 300000;

  final int Function() _clock;

  String _pending = '';
  int _pendingPos = 0;
  final StringBuffer _shownBuffer = StringBuffer();
  String _shown = '';

  /// Reveal timestamp (micros) for active UTF-16 code units of [text].
  final List<int> _revealTimes = <int>[];

  /// Absolute index offset in [_shown] of the first item in [_revealTimes].
  int _fadeBaseIndex = 0;

  double _carry = 0;
  int? _lastStep;
  int? _frameNow;

  /// Offset between the vsync timeline and [_clock], measured once. Driving the
  /// animation from vsync timestamps keeps the per-frame time steps even.
  int? _vsyncOffset;
  bool _frameScheduled = false;
  int? _frameCallbackId;
  bool _finished = false;
  bool _disposed = false;
  bool _wasFading = false;

  // Generation speed estimate (arrival rate), characters per second.
  double _rate = 40;
  bool _rateMeasured = false;
  int? _windowStart;
  int? _lastAddAt;
  int _windowChars = 0;

  double _fadeSeconds = 0.25;

  final Completer<void> _drained = Completer<void>();

  /// Text that is currently visible.
  String get text => _shown;

  bool get isFinished => _finished;

  /// Completes once all text is visible and the last fade-in has ended.
  Future<void> get drained => _drained.future;

  /// Current time on this controller's clock (microseconds). During animation
  /// this is the time of the current frame, so every widget of one frame fades
  /// with the same value instead of jittering with build timing.
  int get nowMicros => _frameNow ?? _clock();

  /// Smoothed generation speed in characters per second.
  double get charsPerSecond => _rate.clamp(_minRate, _maxRate);

  int get _fadeMicros => (_fadeSeconds * 1000000).round();

  /// Adds streamed text from the model.
  void add(String chunk) {
    if (_finished || _disposed || chunk.isEmpty) return;
    final now = _clock();
    final lastAdd = _lastAddAt;
    // After a long model pause, start a fresh rate window so the idle gap is
    // not counted as generation time and the playback rate does not collapse.
    if (_windowStart == null ||
        (lastAdd != null && now - lastAdd > _rateWindowMicros * 2)) {
      _windowStart = now;
      _windowChars = 0;
    }
    _lastAddAt = now;
    _windowChars += chunk.length;
    if (_pendingPos > 0) {
      _pending = _pending.substring(_pendingPos);
      _pendingPos = 0;
    }
    _pending += chunk;
    _ensureTicking();
  }

  /// Marks the stream as complete. Remaining text is still revealed.
  void finish() {
    if (_finished) return;
    _finished = true;
    _ensureTicking();
  }

  /// Index of the first code unit that is still fading in.
  int tailStart(int nowMicros) {
    final fade = _fadeMicros;
    var i = _revealTimes.length;
    while (i > 0 && nowMicros - _revealTimes[i - 1] < fade) {
      i--;
    }
    return _fadeBaseIndex + i;
  }

  /// Opacity (0..1) of the code unit at [index].
  double alphaAt(int index, int nowMicros) {
    if (index < _fadeBaseIndex) return 1.0;
    final localIndex = index - _fadeBaseIndex;
    if (localIndex < 0 || localIndex >= _revealTimes.length) return 1.0;
    final fade = _fadeMicros;
    if (fade <= 0) return 1.0;
    final t = ((nowMicros - _revealTimes[localIndex]) / fade).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }

  void _ensureTicking() {
    if (_frameScheduled || _disposed) return;
    _frameScheduled = true;
    _frameCallbackId = SchedulerBinding.instance.scheduleFrameCallback(
      _onFrame,
    );
  }

  void _onFrame(Duration timeStamp) {
    _frameCallbackId = null;
    _frameScheduled = false;
    final stamp = timeStamp.inMicroseconds;
    _vsyncOffset ??= _clock() - stamp;
    step(frameMicros: stamp + _vsyncOffset!);
  }

  /// Advances the animation by one frame. Public for tests.
  @visibleForTesting
  void step({int? frameMicros}) {
    // A manual step replaces any frame callback that is still queued, so
    // repeated calls cannot pile callbacks up in the scheduler.
    final queued = _frameCallbackId;
    if (queued != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(queued);
      _frameCallbackId = null;
    }
    _frameScheduled = false;
    if (_disposed) return;

    final now = frameMicros ?? _clock();
    _frameNow = now;
    final dt = _lastStep == null
        ? 1 / 60
        : ((now - _lastStep!) / 1000000).clamp(0.0, 0.1);
    _lastStep = now;

    _updateRate(now);

    final backlog = _pending.length - _pendingPos;
    var released = false;
    if (backlog > 0) {
      final base = charsPerSecond;
      final speed = _finished
          ? math.max(base, backlog / 1.1)
          : base + backlog / 0.6;
      _carry += speed * dt;
      var count = _carry.floor();
      if (count > backlog) count = backlog;
      if (count > 0) {
        final start = _pendingPos;
        var end = start + count;
        if (end > _pending.length) end = _pending.length;
        if (end > start && _isHighSurrogate(_pending.codeUnitAt(end - 1))) {
          if (end < _pending.length) {
            // Include the matching low surrogate that is already available.
            end++;
          } else {
            // Hold the trailing high surrogate back until its low surrogate
            // arrives instead of emitting a broken replacement glyph.
            end--;
          }
        }
        if (end > start) {
          final piece = _pending.substring(start, end);
          _shownBuffer.write(piece);
          _revealTimes.addAll(List<int>.filled(piece.length, now));
          _shown = _shownBuffer.toString();
          _pendingPos = end;
          _carry = end >= _pending.length ? 0 : _carry - (end - start);
          if (_pendingPos >= _pending.length) {
            _pending = '';
            _pendingPos = 0;
          }
          released = true;
        }
      }
    }

    // Fade duration follows generation speed, changing only slowly.
    final targetFade = (9 / math.max(charsPerSecond, 8)).clamp(0.12, 0.45);
    _fadeSeconds += (targetFade - _fadeSeconds) * 0.08;

    // Prune leading timestamps that have fully completed their fade-in in one
    // range removal instead of repeated removeAt(0) calls.
    var pruneCount = 0;
    while (pruneCount < _revealTimes.length &&
        now - _revealTimes[pruneCount] >= _fadeMicros) {
      pruneCount++;
    }
    if (pruneCount > 0) {
      _revealTimes.removeRange(0, pruneCount);
      _fadeBaseIndex += pruneCount;
    }

    final fading =
        _revealTimes.isNotEmpty && now - _revealTimes.last < _fadeMicros;
    if (released || fading || _wasFading) {
      notifyListeners();
    }
    _wasFading = fading;

    final stillPending = _pending.length - _pendingPos > 0;
    if (stillPending || fading) {
      _ensureTicking();
    } else if (_finished && !_drained.isCompleted) {
      _drained.complete();
    }
  }

  void _updateRate(int now) {
    final start = _windowStart;
    if (_finished || start == null) return;
    final elapsed = now - start;
    if (elapsed < _rateWindowMicros) return;
    final instant = _windowChars / (elapsed / 1000000);
    _rate = _rateMeasured ? _rate * 0.6 + instant * 0.4 : instant;
    _rateMeasured = true;
    _windowChars = 0;
    _windowStart = now;
  }

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

  @override
  void dispose() {
    _disposed = true;
    final callbackId = _frameCallbackId;
    if (callbackId != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(callbackId);
      _frameCallbackId = null;
    }
    _frameScheduled = false;
    if (!_drained.isCompleted) _drained.complete();
    super.dispose();
  }
}
