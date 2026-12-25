// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../ai/local_model_runtime.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Last step of onboarding: the app opens once the chosen model is on the phone.
class ModelDownloadScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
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
                  Icon(Icons.download_rounded, size: 72, color: scheme.primary),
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
                  const SizedBox(height: 32),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    // A paused download must not look busy.
                    child: LinearProgressIndicator(
                      value: progress ?? (active ? null : 0),
                      minHeight: 12,
                      color: scheme.primary,
                      backgroundColor: scheme.primaryContainer,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (progress != null)
                    Text(
                      total > 0
                          ? '${(progress * 100).floor()} % · ${gb(received)} / ${gb(total)} GB'
                          : '${(progress * 100).floor()} %',
                      style: muted,
                    ),
                  if (!active && !done) ...[
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: onRetry,
                      child: Text(l10n.t('Resume download')),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      value: wifiOnly,
                      onChanged: onWifiOnlyChanged,
                      title: Text(
                        l10n.t('Download over Wi-Fi only'),
                        style: muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (!done)
                    TextButton(
                      onPressed: onChooseOther,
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
