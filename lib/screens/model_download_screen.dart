import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../ai/local_model_runtime.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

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

  @override
  State<ModelDownloadScreen> createState() => _ModelDownloadScreenState();
}

class _ModelDownloadScreenState extends State<ModelDownloadScreen> {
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
