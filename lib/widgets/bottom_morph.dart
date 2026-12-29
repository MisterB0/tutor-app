import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../ai/model_options.dart';
import '../ai/local_model_runtime.dart';
import '../chat/chat_attachment.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'figma_asset.dart';
import 'model_picker.dart';
import 'thinking_light.dart';
import 'tight_space.dart';

/// Height of the bottom composer pill for the current input state.
///
/// The pill is the animated surface shared by the chat prompt and the menu's
/// Settings button, so the chat page uses the same value to inset its list.
double composerPillHeight({
  required bool expanded,
  required bool hasAttachments,
  bool tight = false,
}) =>
    (expanded ? 66.0 : 48.0) +
    (tight ? 2.0 : 18.0) +
    (hasAttachments ? 68.0 : 0.0);

/// The bottom bar that morphs between the prompt input and the menu's Settings
/// button, with the model picker tucked above it.
class BottomMorph extends StatelessWidget {
  const BottomMorph({
    required this.isMenu,
    required this.settingsOpen,
    required this.promptController,
    required this.hasMessages,
    required this.onPromptChanged,
    this.onPromptTap,
    required this.promptExpanded,
    required this.modelOpen,
    required this.selectedModel,
    required this.models,
    required this.downloadStates,
    required this.attachments,
    required this.onOpenSettings,
    required this.onToggleModel,
    required this.onSelectModel,
    required this.onDownloadModel,
    required this.onToggleFavorite,
    required this.onSend,
    required this.isGenerating,
    required this.onStop,
    required this.onAddAttachment,
    required this.onRemoveAttachment,
    this.showModelPicker = true,
    super.key,
  });

  final bool showModelPicker;
  final bool isMenu;
  final bool settingsOpen;
  final TextEditingController promptController;
  final bool hasMessages;
  final ValueChanged<String> onPromptChanged;
  final VoidCallback? onPromptTap;
  final bool promptExpanded;
  final bool modelOpen;
  final String selectedModel;
  final List<ModelOption> models;
  final Map<String, ModelDownloadEvent> downloadStates;
  final List<ChatAttachment> attachments;
  final VoidCallback onOpenSettings;
  final VoidCallback onToggleModel;
  final ValueChanged<String> onSelectModel;
  final ValueChanged<String> onDownloadModel;
  final ValueChanged<String> onToggleFavorite;
  final VoidCallback onSend;
  final bool isGenerating;
  final VoidCallback onStop;
  final VoidCallback onAddAttachment;
  final ValueChanged<int> onRemoveAttachment;

  @override
  Widget build(BuildContext context) {
    final tight = TightSpace.of(context);
    final bottom = tight ? 6.0 : 18.0;
    final inputHeight = composerPillHeight(
      expanded: promptExpanded,
      hasAttachments: attachments.isNotEmpty,
      tight: tight,
    );
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final morphDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 420);
    final quickDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final modelDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 320);
    final scheme = context.scheme;
    final openHeight = ModelPicker.openHeight(models.length);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (!isMenu && showModelPicker)
          AnimatedPositioned(
            // Every slot of this stack is an AnimatedPositioned, so without
            // keys Flutter would reuse a sibling's state when the model picker
            // disappears and the pill would animate from the wrong rectangle.
            key: const ValueKey('bottom-model-picker'),
            duration: modelDuration,
            curve: Curves.easeInOutCubic,
            left: 20,
            right: 20,
            bottom: inputHeight + (modelOpen ? 30 : 24),
            height: modelOpen ? openHeight : ModelPicker.buttonHeight,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: openHeight,
                child: SizedBox(
                  height: openHeight,
                  child: ModelPicker(
                    isOpen: modelOpen,
                    selectedModel: selectedModel,
                    models: models,
                    onToggleFavorite: onToggleFavorite,
                    downloadStates: downloadStates,
                    onToggle: onToggleModel,
                    onSelect: onSelectModel,
                    onDownload: onDownloadModel,
                  ),
                ),
              ),
            ),
          ),
        AnimatedPositioned(
          key: const ValueKey('bottom-light'),
          duration: morphDuration,
          curve: Curves.easeInOutCubic,
          left: 20,
          right: 20,
          bottom: bottom,
          height: inputHeight,
          child: ThinkingLight(active: isGenerating && !isMenu),
        ),
        AnimatedPositioned(
          key: const ValueKey('bottom-pill'),
          duration: morphDuration,
          curve: Curves.easeInOutCubic,
          left: isMenu ? 75 : 20,
          right: isMenu ? 20 : 20,
          bottom: bottom,
          height: isMenu ? 45 : inputHeight,
          child: GestureDetector(
            onTap: isMenu ? onOpenSettings : null,
            child: DecoratedBox(
              // The pill's colour and radius never change; only its position
              // and height animate. A plain box avoids an extra implicit
              // animation and a per-frame rounded clip.
              decoration: BoxDecoration(
                color: scheme.secondary,
                borderRadius: BorderRadius.circular(33),
              ),
              child: AnimatedSwitcher(
                duration: quickDuration,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: isMenu
                    ? Align(
                        key: const ValueKey('settings-label'),
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 18),
                          child: Text(
                            context.l10n.t('Settings'),
                            style: TextStyle(
                              color: scheme.onSecondary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      )
                    : ClipRect(
                        key: const ValueKey('prompt-input'),
                        // The pill animates its height, but the input keeps its
                        // natural layout. Pinning it to the bottom and clipping
                        // the overflow stops the row from overflowing while the
                        // pill grows and lets the attachment strip slide in.
                        child: OverflowBox(
                          alignment: Alignment.bottomCenter,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: SizedBox(
                            height: inputHeight,
                            child: _PromptInput(
                              controller: promptController,
                              hasMessages: hasMessages,
                              onChanged: onPromptChanged,
                              onTap: onPromptTap,
                              expanded: promptExpanded,
                              attachments: attachments,
                              onSend: onSend,
                              generating: isGenerating,
                              onStop: onStop,
                              onAddAttachment: onAddAttachment,
                              onRemoveAttachment: onRemoveAttachment,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
        AnimatedPositioned(
          key: const ValueKey('bottom-gear'),
          duration: morphDuration,
          curve: Curves.easeInOutCubic,
          left: isMenu ? 15 : 35,
          bottom: isMenu ? 13 : 35,
          width: isMenu ? 55 : 0,
          height: isMenu ? 55 : 0,
          child: IgnorePointer(
            ignoring: !isMenu,
            child: AnimatedOpacity(
              duration: quickDuration,
              opacity: isMenu ? 1 : 0,
              child: GestureDetector(
                onTap: onOpenSettings,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // The hexagon badge stays upright; only the gear turns.
                    // Rotating both made the badge read as a diamond.
                    FigmaAsset(
                      'assets/images/setting_shape.png',
                      width: 55,
                      height: 55,
                      color: scheme.primary,
                    ),
                    AnimatedRotation(
                      turns: settingsOpen ? 0.125 : 0,
                      duration: modelDuration,
                      curve: Curves.easeInOutCubic,
                      child: FigmaAsset(
                        'assets/icons/setting_alt_fill.svg',
                        width: 25,
                        height: 25,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PromptInput extends StatelessWidget {
  const _PromptInput({
    required this.controller,
    required this.hasMessages,
    required this.onChanged,
    required this.onTap,
    required this.expanded,
    required this.attachments,
    required this.onSend,
    required this.generating,
    required this.onStop,
    required this.onAddAttachment,
    required this.onRemoveAttachment,
  });

  final TextEditingController controller;
  final bool hasMessages;
  final ValueChanged<String> onChanged;
  final VoidCallback? onTap;
  final bool expanded;
  final List<ChatAttachment> attachments;
  final VoidCallback onSend;
  final bool generating;
  final VoidCallback onStop;
  final VoidCallback onAddAttachment;
  final ValueChanged<int> onRemoveAttachment;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final hasAttachments = attachments.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(15, hasAttachments ? 12 : 0, 14, 0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasAttachments) ...[
            SizedBox(
              height: 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: attachments.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => _AttachmentThumb(
                  attachment: attachments[index],
                  onRemove: () => onRemoveAttachment(index),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: expanded ? 66 : 48,
            child: Row(
              children: [
                _AddAttachmentButton(onTap: onAddAttachment),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: expanded ? 2 : 1,
                      style: TextStyle(
                        color: scheme.onSecondary,
                        fontSize: 20,
                        height: 1.2,
                        fontWeight: FontWeight.w500,
                      ),
                      cursorColor: scheme.onSecondary,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: hasMessages
                            ? context.l10n.t('Ask Follow-up')
                            : context.l10n.t('Ask Tutor'),
                        hintStyle: TextStyle(
                          color: scheme.onSecondary.withValues(alpha: 0.65),
                          fontSize: 20,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onTap: onTap,
                      onChanged: onChanged,
                      onSubmitted: (_) => onSend(),
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: generating ? onStop : onSend,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: generating
                          ? Icon(
                              Icons.stop_circle_rounded,
                              size: 34,
                              color: scheme.onSecondary,
                            )
                          : FigmaAsset(
                              'assets/icons/send.svg',
                              width: 31,
                              height: 31,
                              color: scheme.onSecondary,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddAttachmentButton extends StatelessWidget {
  const _AddAttachmentButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Semantics(
      button: true,
      label: context.l10n.t('Attach an image'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 48,
          child: Center(
            child: FigmaAsset(
              'assets/icons/add_round.svg',
              width: 32,
              height: 32,
              color: scheme.onSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _AttachmentThumb extends StatelessWidget {
  const _AttachmentThumb({required this.attachment, required this.onRemove});

  final ChatAttachment attachment;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(
                File(attachment.path),
                fit: BoxFit.cover,
                semanticLabel: attachment.name,
                errorBuilder: (context, error, stackTrace) => ColoredBox(
                  color: scheme.onSecondary.withValues(alpha: 0.14),
                  child: Icon(
                    Icons.image_rounded,
                    size: 22,
                    color: scheme.onSecondary,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 3,
            top: 3,
            child: Semantics(
              button: true,
              label: context.l10n.t('Remove {name}', {'name': attachment.name}),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: scheme.inverseSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: scheme.onInverseSurface,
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
