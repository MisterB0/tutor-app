import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../ai/local_model_runtime.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/answer_sound.dart';
import '../util/haptics.dart';

/// Last step of onboarding: the app opens once the chosen model is on the phone.
class ModelDownloadScreen extends StatefulWidget {
  const ModelDownloadScreen({
    required this.modelName,
    required this.event,
    required this.wifiOnly,
    required this.onWifiOnlyChanged,
    required this.onRetry,
    required this.onChooseOther,
    super.key,
  });

  final String modelName;
  final ModelDownloadEvent? event;
  final bool wifiOnly;
  final ValueChanged<bool> onWifiOnlyChanged;
  final VoidCallback onRetry;
  final VoidCallback onChooseOther;

  static const finaleDuration = Duration(milliseconds: 1800);

  @override
  State<ModelDownloadScreen> createState() => _ModelDownloadScreenState();
}

class _ModelDownloadScreenState extends State<ModelDownloadScreen>
    with SingleTickerProviderStateMixin {
  /// How long the ending takes; the app waits for it before it moves on.
  late final _finale = AnimationController(
    vsync: this,
    duration: ModelDownloadScreen.finaleDuration,
  );
  final _shapeKey = GlobalKey();

  /// Where the filling shape stood when the download finished.
  Rect? _from;

  @override
  void didUpdateWidget(ModelDownloadScreen old) {
    super.didUpdateWidget(old);
    if (widget.event?.status != ModelDownloadStatus.completed ||
        old.event?.status == ModelDownloadStatus.completed) {
      return;
    }
    // Nothing to see or hear when the learner is elsewhere.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    // After the frame, so the shape is measured at its full size.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shape = _shapeKey.currentContext?.findRenderObject();
      if (!mounted || shape is! RenderBox) return;
      final at = shape.localToGlobal(
        Offset.zero,
        ancestor: context.findRenderObject(),
      );
      setState(() => _from = at & shape.size);
      _turn.cancel();
      Haptics.success();
      AnswerSound.finale();
      _finale.forward();
    });
  }

  /// What waits in the app, one at a time, while the download runs.
  static const _previews = [
    (Icons.chat_bubble_outline_rounded, 'Learn by asking'),
    (Icons.style_rounded, 'Practice your way'),
    (Icons.phonelink_lock_rounded, 'Your learning stays yours'),
  ];

  late final Timer _turn;
  int _preview = 0;

  /// The first byte count seen since the download last started, and when.
  ({int bytes, DateTime at})? _since;

  @override
  void initState() {
    super.initState();
    _turn = Timer.periodic(
      const Duration(seconds: 5),
      (_) => setState(() => _preview = (_preview + 1) % _previews.length),
    );
  }

  @override
  void dispose() {
    _turn.cancel();
    _finale.dispose();
    super.dispose();
  }

  /// Null until the speed has been watched for a few seconds.
  int? _minutesLeft(int received, int total) {
    final since = _since;
    if (since == null || received < since.bytes) {
      _since = (bytes: received, at: DateTime.now());
      return null;
    }
    final seconds = DateTime.now().difference(since.at).inSeconds;
    final got = received - since.bytes;
    if (seconds < 5 || got <= 0 || total <= received) return null;
    return ((total - received) * seconds / got / 60).ceil();
  }

  @override
  Widget build(BuildContext context) {
    if (_from case final from?) {
      return _Finale(
        from: from,
        progress: _finale,
        label: context.l10n.t('{name} is ready to use.', {
          'name': widget.modelName,
        }),
      );
    }
    final event = widget.event;
    final modelName = widget.modelName;
    final scheme = context.scheme;
    final l10n = context.l10n;
    final status = event?.status;
    final active =
        status == ModelDownloadStatus.started ||
        status == ModelDownloadStatus.progress;
    final done = status == ModelDownloadStatus.completed;
    final total = event?.totalBytes ?? 0;
    final received = event?.bytesDownloaded ?? 0;
    final progress = done
        ? 1.0
        : total > 0
        ? (received / total).clamp(0.0, 1.0)
        : null;
    // A pause would count as slow download, so the measuring starts again.
    if (!active) _since = null;
    final minutes = active && total > 0 ? _minutesLeft(received, total) : null;
    String gb(int bytes) => (bytes / (1024 * 1024 * 1024)).toStringAsFixed(1);
    final muted = TextStyle(
      color: scheme.onSurfaceVariant,
      fontSize: 15,
      height: 1.45,
    );
    return Material(
      color: scheme.surface,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A shape that fills up as the model arrives.
                  Container(
                    key: _shapeKey,
                    width: 180,
                    height: 180,
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.bottomCenter,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(done ? 90 : 56),
                    ),
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 600),
                      curve: Curves.easeInOutCubicEmphasized,
                      width: 180,
                      height: 180 * (progress ?? 0),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [context.x.accent, scheme.primary],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    l10n.t('{name} is being installed', {'name': modelName}),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: 26,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.t(
                      'You can leave the app in the meantime. The download keeps running.',
                    ),
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                  const SizedBox(height: 24),
                  // Before the size is known there is nothing to fill yet.
                  if (progress == null && active) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 10),
                  ],
                  if (progress != null)
                    Text(
                      total > 0
                          ? '${(progress * 100).floor()} % · ${gb(received)} / ${gb(total)} GB'
                          : '${(progress * 100).floor()} %',
                      style: muted,
                    ),
                  if (minutes != null)
                    Text(
                      l10n.t('About {number} min left', {'number': minutes}),
                      style: muted,
                    ),
                  if (!done)
                    SwitchListTile(
                      value: widget.wifiOnly,
                      onChanged: widget.onWifiOnlyChanged,
                      title: Text(
                        l10n.t('Download over Wi-Fi only'),
                        style: muted,
                      ),
                    ),
                  if (!active && !done) ...[
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: widget.onRetry,
                      child: Text(l10n.t('Resume download')),
                    ),
                  ],
                  const SizedBox(height: 16),
                  AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 500),
                    switchInCurve: Curves.easeInOutCubicEmphasized,
                    child: Container(
                      key: ValueKey(_preview),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        // Each card has its own shape.
                        borderRadius: BorderRadius.circular(
                          const [32.0, 20.0, 44.0][_preview],
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(_previews[_preview].$1, color: scheme.primary),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              l10n.t(_previews[_preview].$2),
                              style: TextStyle(
                                color: scheme.onPrimaryContainer,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!done)
                    TextButton(
                      onPressed: widget.onChooseOther,
                      child: Text(l10n.t('Choose another model')),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The filled shape draws itself together into a glowing dot in the middle of
/// the screen, which then sends out one soft wave.
class _Finale extends StatelessWidget {
  const _Finale({
    required this.from,
    required this.progress,
    required this.label,
  });

  final Rect from;
  final Animation<double> progress;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Material(
      color: scheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _FinalePainter(
              from: from,
              progress: progress,
              top: context.x.accent,
              bottom: scheme.primary,
            ),
          ),
          Align(
            alignment: const Alignment(0, 0.35),
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: progress,
                curve: const Interval(0.5, 0.75),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 34),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FinalePainter extends CustomPainter {
  _FinalePainter({
    required this.from,
    required this.progress,
    required this.top,
    required this.bottom,
  }) : super(repaint: progress);

  final Rect from;
  final Animation<double> progress;
  final Color top;
  final Color bottom;

  static const double _dot = 26;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final gather = Curves.easeInOutCubicEmphasized.transform(
      (t / 0.5).clamp(0.0, 1.0),
    );
    final burst = Curves.easeOutCubic.transform(
      ((t - 0.45) / 0.55).clamp(0.0, 1.0),
    );
    final center = size.center(Offset.zero);
    // One beat as the wave leaves.
    final beat = 1 + 0.45 * math.sin(math.pi * (burst * 1.6).clamp(0.0, 1.0));
    final rect = Rect.lerp(
      from,
      Rect.fromCircle(center: center, radius: _dot * beat),
      gather,
    )!;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(lerpDouble(56, rect.shortestSide / 2, gather)!),
    );
    if (gather > 0) {
      canvas.drawCircle(
        rect.center,
        rect.shortestSide * 0.75,
        Paint()
          ..color = top.withValues(alpha: 0.7 * gather)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + 34 * gather),
      );
    }
    if (burst > 0 && burst < 1) {
      canvas.drawCircle(
        center,
        _dot + burst * size.shortestSide * 0.55,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 + 34 * (1 - burst)
          ..color = top.withValues(alpha: 0.9 * (1 - burst * burst))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 + 14 * burst),
      );
    }
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_FinalePainter old) =>
      old.from != from || old.top != top || old.bottom != bottom;
}
