import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../ai/local_model_runtime.dart';
import '../ai/model_options.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'expressive_components.dart';
import 'figma_asset.dart';

class ModelPicker extends StatelessWidget {
  const ModelPicker({
    required this.isOpen,
    required this.selectedModel,
    required this.models,
    required this.onToggle,
    required this.onSelect,
    required this.onDownload,
    required this.onToggleFavorite,
    required this.downloadStates,
    super.key,
  });
  final bool isOpen;
  final String selectedModel;

  /// Already sorted, favorites first.
  final List<ModelOption> models;
  final VoidCallback onToggle;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDownload;

  /// Called on a long press.
  final ValueChanged<String> onToggleFavorite;
  final Map<String, ModelDownloadEvent> downloadStates;

  static const double buttonHeight = 48;
  static const double _rowHeight = 52;
  static const double _searchHeight = 52;
  static const double _hintHeight = 28;
  static const double _padding = 8;

  /// A provider can have hundreds of models; then a search field appears.
  static bool _searchable(int count) => count > 8;

  /// Height of the open picker for [count] models. The list scrolls when it is
  /// longer.
  static double openHeight(int count) =>
      buttonHeight +
      2 * _padding +
      _hintHeight +
      (_searchable(count) ? _searchHeight : 0) +
      _rowHeight * math.min(count, 6);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: buttonHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: _SplitButton(isOpen: isOpen, onToggle: onToggle),
        ),
      ),
      if (isOpen)
        Expanded(
          child: _ModelList(
            selectedModel: selectedModel,
            models: models,
            onSelect: onSelect,
            onDownload: onDownload,
            onToggleFavorite: onToggleFavorite,
            downloadStates: downloadStates,
          ),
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

class _ModelList extends StatefulWidget {
  const _ModelList({
    required this.selectedModel,
    required this.models,
    required this.onSelect,
    required this.onDownload,
    required this.onToggleFavorite,
    required this.downloadStates,
  });
  final String selectedModel;
  final List<ModelOption> models;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDownload;
  final ValueChanged<String> onToggleFavorite;
  final Map<String, ModelDownloadEvent> downloadStates;

  @override
  State<_ModelList> createState() => _ModelListState();
}

class _ModelListState extends State<_ModelList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final query = _query.trim().toLowerCase();
    final models = [
      for (final model in widget.models)
        if (query.isEmpty ||
            '${model.name} ${model.provider ?? ''}'.toLowerCase().contains(
              query,
            ))
          model,
    ];
    final faded = scheme.onPrimary.withValues(alpha: 0.72);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: ModelPicker._padding),
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: const BorderRadius.all(Radius.circular(22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (ModelPicker._searchable(widget.models.length))
            SizedBox(
              height: ModelPicker._searchHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: TextField(
                  onChanged: (value) => setState(() => _query = value),
                  style: TextStyle(color: scheme.onPrimary, fontSize: 15),
                  cursorColor: scheme.onPrimary,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: scheme.onPrimary.withValues(alpha: 0.12),
                    contentPadding: EdgeInsets.zero,
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: faded,
                    ),
                    hintText: l10n.t('Search models'),
                    hintStyle: TextStyle(color: faded, fontSize: 15),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemExtent: ModelPicker._rowHeight,
                itemCount: models.length,
                itemBuilder: (context, index) => _ModelRow(
                  key: ValueKey(models[index].id),
                  model: models[index],
                  selected: models[index].id == widget.selectedModel,
                  onSelect: widget.onSelect,
                  onDownload: widget.onDownload,
                  onToggleFavorite: widget.onToggleFavorite,
                  event: widget.downloadStates[models[index].id],
                ),
              ),
            ),
          ),
          SizedBox(
            height: ModelPicker._hintHeight,
            child: Center(
              child: Text(
                l10n.t('Hold a model to mark it as a favorite'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: faded,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.model,
    required this.selected,
    required this.onSelect,
    required this.onDownload,
    required this.onToggleFavorite,
    this.event,
    super.key,
  });
  final ModelOption model;
  final bool selected;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDownload;
  final ValueChanged<String> onToggleFavorite;
  final ModelDownloadEvent? event;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final downloading =
        event?.status == ModelDownloadStatus.started ||
        event?.status == ModelDownloadStatus.progress;
    final total = event?.totalBytes;
    final progress = total == null
        ? null
        : (event!.bytesDownloaded / total).clamp(0.0, 1.0);
    // A model that still has to be downloaded cannot be in use.
    final inUse = selected && model.available;
    final color = scheme.onPrimary.withValues(alpha: inUse ? 1 : 0.8);
    return Semantics(
      selected: inUse,
      onLongPressHint: l10n.t(
        model.favorite ? 'Remove from favorites' : 'Mark as favorite',
      ),
      child: InkWell(
        onTap: model.available
            ? () => onSelect(model.id)
            : downloading
            ? null
            : () => onDownload(model.id),
        onLongPress: () => onToggleFavorite(model.id),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: scheme.onPrimary.withValues(alpha: inUse ? 0.16 : 0),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              width: 2,
              color: scheme.onPrimary.withValues(alpha: inUse ? 1 : 0),
            ),
          ),
          child: Row(
            children: [
              SmoothSize(
                duration: const Duration(milliseconds: 220),
                alignment: Alignment.centerLeft,
                child: model.favorite
                    ? Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          Icons.star_rounded,
                          size: 20,
                          color: scheme.onPrimary,
                          semanticLabel: l10n.t('Favorite'),
                        ),
                      )
                    : const SizedBox(height: 20),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      model.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontSize: 16,
                        height: 1.2,
                        fontWeight: inUse
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                    Text(
                      [
                        l10n.t(model.provider ?? 'On this device'),
                        if (inUse) l10n.t('Selected'),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onPrimary.withValues(alpha: 0.65),
                        fontSize: 11,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (downloading) ...[
                SizedBox.square(
                  dimension: 20,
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
              ] else if (!model.available)
                FigmaAsset(
                  'assets/icons/download.svg',
                  width: 19,
                  height: 19,
                  color: scheme.onPrimary,
                )
              else if (inUse)
                Icon(
                  Icons.check_circle_rounded,
                  color: scheme.onPrimary,
                  size: 20,
                ),
            ],
          ),
        ),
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
