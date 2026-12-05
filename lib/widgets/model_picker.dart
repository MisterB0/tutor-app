// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../ai/local_model_runtime.dart';
import '../ai/model_catalog.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'figma_asset.dart';

class ModelPicker extends StatelessWidget {
  const ModelPicker({
    required this.isOpen,
    required this.selectedModel,
    required this.onToggle,
    required this.onSelect,
    required this.onDownload,
    required this.installedModelIds,
    required this.downloadStates,
    super.key,
  });
  final bool isOpen;
  final String selectedModel;
  final VoidCallback onToggle;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDownload;
  final Set<String> installedModelIds;
  final Map<String, ModelDownloadEvent> downloadStates;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: 48,
        child: Align(
          alignment: Alignment.centerLeft,
          child: _SplitButton(isOpen: isOpen, onToggle: onToggle),
        ),
      ),
      if (isOpen)
        _ModelList(
          selectedModel: selectedModel,
          onSelect: onSelect,
          onDownload: onDownload,
          installedModelIds: installedModelIds,
          downloadStates: downloadStates,
        ),
    ],
  );
}

class _SplitButton extends StatelessWidget {
  const _SplitButton({required this.isOpen, required this.onToggle});
  final bool isOpen;
  final VoidCallback onToggle;
  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return SizedBox(
      width: 146,
      height: 40,
      child: Row(
        children: [
          GestureDetector(
            onTap: onToggle,
            child: Container(
              width: 96,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  bottomLeft: Radius.circular(20),
                  topRight: Radius.circular(4),
                  bottomRight: Radius.circular(4),
                ),
              ),
              child: Row(
                children: [
                  FigmaAsset(
                    'assets/icons/atom_alt.svg',
                    width: 18,
                    height: 18,
                    color: scheme.onPrimary,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      context.l10n.t('Model'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontSize: 14,
                        height: 20 / 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 2),
          GestureDetector(
            onTap: onToggle,
            child: Container(
              width: 48,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  bottomLeft: Radius.circular(4),
                  topRight: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                ),
              ),
              alignment: Alignment.center,
              child: AnimatedRotation(
                turns: isOpen ? 0.5 : 0,
                duration: const Duration(milliseconds: 220),
                child: FigmaAsset(
                  'assets/icons/model_chevron.svg',
                  width: 22,
                  height: 22,
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelList extends StatelessWidget {
  const _ModelList({
    required this.selectedModel,
    required this.onSelect,
    required this.onDownload,
    required this.installedModelIds,
    required this.downloadStates,
  });
  final String selectedModel;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDownload;
  final Set<String> installedModelIds;
  final Map<String, ModelDownloadEvent> downloadStates;
  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final muted = scheme.onPrimary.withValues(alpha: 0.72);
    return Container(
      width: 362,
      height: 171,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 11,
            top: 9,
            child: Text(
              context.l10n.t('Recommended'),
              style: TextStyle(
                color: muted,
                fontSize: 11,
                height: 13 / 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          _ModelRow(
            top: 26,
            model: ModelCatalog.gemma4E4b,
            selectedModel: selectedModel,
            onSelect: onSelect,
            onDownload: onDownload,
            installed: installedModelIds.contains(ModelCatalog.gemma4E4b.id),
            event: downloadStates[ModelCatalog.gemma4E4b.id],
          ),
          Positioned(
            left: 11,
            top: 60,
            child: Text(
              context.l10n.t('Other models'),
              style: TextStyle(
                color: muted,
                fontSize: 11,
                height: 13 / 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          _ModelRow(
            top: 77,
            model: ModelCatalog.gemma4E2b,
            selectedModel: selectedModel,
            onSelect: onSelect,
            onDownload: onDownload,
            installed: installedModelIds.contains(ModelCatalog.gemma4E2b.id),
            event: downloadStates[ModelCatalog.gemma4E2b.id],
          ),
        ],
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.top,
    required this.model,
    required this.selectedModel,
    required this.onSelect,
    required this.onDownload,
    required this.installed,
    this.event,
  });
  final double top;
  final ModelDescriptor model;
  final String selectedModel;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDownload;
  final bool installed;
  final ModelDownloadEvent? event;
  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final downloading =
        event?.status == ModelDownloadStatus.started ||
        event?.status == ModelDownloadStatus.progress;
    final total = event?.totalBytes;
    final progress = total == null
        ? null
        : (event!.bytesDownloaded / total).clamp(0.0, 1.0);
    final selected = selectedModel == model.id;
    return Positioned(
      left: 11,
      right: 14,
      top: top,
      height: 28,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: installed ? () => onSelect(model.id) : null,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  model.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onPrimary.withValues(
                      alpha: selected ? 1 : 0.72,
                    ),
                    fontSize: 20,
                    height: 24 / 20,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          if (downloading) ...[
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 2,
                color: scheme.onPrimary,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '${progress == null ? '…' : '${(progress * 100).round()}%'}  ${_formatRate(event?.bytesPerSecond ?? 0)}',
              style: TextStyle(
                color: scheme.onPrimary,
                fontSize: 9,
                height: 1,
                fontWeight: FontWeight.w500,
              ),
            ),
          ] else if (installed)
            Icon(Icons.check_circle_outline, color: scheme.onPrimary, size: 20)
          else
            GestureDetector(
              onTap: () => onDownload(model.id),
              child: FigmaAsset(
                'assets/icons/download.svg',
                width: 19,
                height: 19,
                color: scheme.onPrimary,
              ),
            ),
        ],
      ),
    );
  }

  String _formatRate(int bytesPerSecond) {
    if (bytesPerSecond >= 1024 * 1024) {
      return '${(bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (bytesPerSecond >= 1024) {
      return '${(bytesPerSecond / 1024).round()} KB/s';
    }
    return '$bytesPerSecond B/s';
  }
}
