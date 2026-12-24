import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:tutor_app/data/local_learning_store.dart';

import '../ai/model_catalog.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/app_info.dart';
import '../util/haptics.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/expressive_components.dart';
import '../widgets/figma_asset.dart';
import '../widgets/language_picker.dart';

class SettingsOverlay extends StatefulWidget {
  const SettingsOverlay({
    required this.externalApiEnabled,
    required this.streakEnabled,
    required this.wifiEnabled,
    required this.systemPromptCustomized,
    required this.systemPrompt,
    required this.installedModels,
    required this.selectedTheme,
    required this.appearance,
    required this.onClose,
    required this.onExternalApiChanged,
    required this.onStreakChanged,
    required this.onWifiChanged,
    required this.onMessage,
    required this.onThemeSelected,
    required this.onAppearanceSelected,
    required this.onSaveSystemPrompt,
    required this.onResetSystemPrompt,
    required this.onDeleteModel,
    required this.onRestartOnboarding,
    this.hapticsEnabled = true,
    this.selectedLanguage = AppLanguage.system,
    this.onHapticsChanged,
    this.onLanguageSelected,
    this.onResetUserData,
    this.onResetPath,
    this.pathModelId,
    this.onChoosePathModel,
    this.learnerProfile = const LearnerProfileNotes(),
    this.onSaveLearnerProfile,
    super.key,
  });
  final LearnerProfileNotes learnerProfile;
  final ValueChanged<LearnerProfileNotes>? onSaveLearnerProfile;
  final Future<void> Function()? onResetPath;
  final String? pathModelId;
  final ValueChanged<String?>? onChoosePathModel;
  final bool externalApiEnabled;
  final bool streakEnabled;
  final bool wifiEnabled;
  final bool hapticsEnabled;
  final String systemPrompt;
  final bool systemPromptCustomized;
  final AppThemeId selectedTheme;
  final AppAppearance appearance;
  final AppLanguage selectedLanguage;
  final ValueChanged<AppThemeId> onThemeSelected;
  final ValueChanged<AppAppearance> onAppearanceSelected;
  final ValueChanged<AppLanguage>? onLanguageSelected;
  final List<ModelDescriptor> installedModels;
  final VoidCallback onClose;
  final ValueChanged<bool> onExternalApiChanged;
  final ValueChanged<bool> onStreakChanged;
  final ValueChanged<bool> onWifiChanged;
  final ValueChanged<bool>? onHapticsChanged;
  final ValueChanged<String> onMessage;
  final ValueChanged<String> onSaveSystemPrompt;
  final VoidCallback onResetSystemPrompt;
  final ValueChanged<String> onDeleteModel;
  final VoidCallback onRestartOnboarding;
  final Future<void> Function()? onResetUserData;

  @override
  State<SettingsOverlay> createState() => _SettingsOverlayState();
}

class _SettingsOverlayState extends State<SettingsOverlay> {
  Timer? _holdTimer;
  double _resetProgress = 0;

  Future<void> _editLearnerProfile() async {
    final saved = await showDialog<LearnerProfileNotes>(
      context: context,
      builder: (context) =>
          _LearnerProfileDialog(initialProfile: widget.learnerProfile),
    );
    if (saved != null) {
      widget.onSaveLearnerProfile?.call(saved);
    }
  }

  Future<void> _editSystemPrompt() async {
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => _SystemPromptDialog(
        initialValue: widget.systemPrompt,
        onReset: widget.onResetSystemPrompt,
      ),
    );
    if (saved != null && saved.trim().length >= 20) {
      widget.onSaveSystemPrompt(saved);
    }
  }

  Future<void> _choosePathModel() async {
    final models = widget.installedModels;
    final selected = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final scheme = sheetContext.scheme;
        final x = ExpressiveColors.of(sheetContext);
        return Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sheetContext.l10n.t('Select Story Mode Model'),
                style: TextStyle(
                  color: x.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                title: Text(
                  sheetContext.l10n.t('Default / Auto'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: x.ink),
                ),
                onTap: () => Navigator.of(sheetContext).pop(null),
              ),
              for (final m in models)
                ListTile(
                  title: Text(
                    m.id,
                    style: TextStyle(fontWeight: FontWeight.w700, color: x.ink),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(m.id),
                ),
            ],
          ),
        );
      },
    );
    if (widget.onChoosePathModel != null && selected != widget.pathModelId) {
      widget.onChoosePathModel!(selected);
    }
  }

  Future<void> _manageModels() async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('Downloaded models')),
        content: SizedBox(
          width: 420,
          child: widget.installedModels.isEmpty
              ? Text(l10n.t('No downloaded models on this device.'))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: widget.installedModels
                      .map(
                        (model) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(model.name),
                          subtitle: Text(l10n.t(model.recommendation)),
                          trailing: IconButton(
                            tooltip: l10n.t('Delete model'),
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: Text(
                                    l10n.t('Delete {name}?', {
                                      'name': model.name,
                                    }),
                                  ),
                                  content: Text(
                                    l10n.t(
                                      'This removes the downloaded model file from this device.',
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: Text(l10n.t('Cancel')),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: Text(l10n.t('Delete')),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true) {
                                widget.onDeleteModel(model.id);
                                if (context.mounted) Navigator.pop(context);
                              }
                            },
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.t('Done')),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  Future<void> _chooseLanguage() async {
    Haptics.select();
    final selected = await showLanguagePicker(context, widget.selectedLanguage);
    if (selected == null || selected == widget.selectedLanguage) return;
    widget.onLanguageSelected?.call(selected);
  }

  void _startResetHold() {
    Haptics.tap();
    _holdTimer?.cancel();
    setState(() => _resetProgress = 0);
    const total = Duration(seconds: 3);
    const tick = Duration(milliseconds: 60);
    var elapsed = Duration.zero;
    _holdTimer = Timer.periodic(tick, (timer) {
      elapsed += tick;
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(
        () => _resetProgress = (elapsed.inMilliseconds / total.inMilliseconds)
            .clamp(0, 1)
            .toDouble(),
      );
      if (elapsed >= total) {
        timer.cancel();
        Haptics.warning();
        setState(() => _resetProgress = 0);
        unawaited(_confirmReset());
      }
    });
  }

  Future<void> _confirmReset() async {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.t('Reset all user data?')),
        content: Text(
          l10n.t(
            'This deletes all chats, flashcard progress, quizzes and streak history on this device. Downloaded models, the dictionary and your settings stay.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.t('Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.t('Reset everything')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final reset = widget.onResetUserData;
    if (reset == null) {
      widget.onMessage(l10n.t('User data reset is not connected yet.'));
      return;
    }
    try {
      await reset();
    } catch (error) {
      widget.onMessage(
        l10n.t('Could not reset user data: {error}', {'error': error}),
      );
    }
  }

  void _endResetHold() {
    _holdTimer?.cancel();
    if (mounted) setState(() => _resetProgress = 0);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PageTitleBar(
          title: context.l10n.t('Settings'),
          closeLabel: context.l10n.t('Close'),
          onClose: widget.onClose,
        ),
        Positioned(
          left: AppTopBar.sideInset,
          right: AppTopBar.sideInset,
          top:
              AppTopBar.topInset +
              AppTopBar.height +
              ExpressiveMetrics.spacingS,
          bottom: 79,
          child: _FrostedPanel(
            learnerProfile: widget.learnerProfile,
            onEditLearnerProfile: _editLearnerProfile,
            externalApiEnabled: widget.externalApiEnabled,
            streakEnabled: widget.streakEnabled,
            wifiEnabled: widget.wifiEnabled,
            hapticsEnabled: widget.hapticsEnabled,
            systemPromptCustomized: widget.systemPromptCustomized,
            resetProgress: _resetProgress,
            onExternalApiChanged: widget.onExternalApiChanged,
            onStreakChanged: widget.onStreakChanged,
            onWifiChanged: widget.onWifiChanged,
            onHapticsChanged: widget.onHapticsChanged,
            onRestart: widget.onRestartOnboarding,
            onResetStart: _startResetHold,
            onResetEnd: _endResetHold,
            selectedTheme: widget.selectedTheme,
            appearance: widget.appearance,
            selectedLanguage: widget.selectedLanguage,
            onThemeTap: widget.onThemeSelected,
            onAppearanceTap: widget.onAppearanceSelected,
            onChooseLanguage: _chooseLanguage,
            onEditSystemPrompt: _editSystemPrompt,
            onManageModels: _manageModels,
            installedModelCount: widget.installedModels.length,
            onResetPath: widget.onResetPath,
            pathModelId: widget.pathModelId,
            onChoosePathModel: _choosePathModel,
            onMessage: widget.onMessage,
          ),
        ),
      ],
    );
  }
}

/// Owns the prompt editor's [TextEditingController] for the lifetime of the
/// dialog route. Disposing it here (instead of when `showDialog` returns)
/// means the field stays valid while the dialog animates out.
class _SystemPromptDialog extends StatefulWidget {
  const _SystemPromptDialog({
    required this.initialValue,
    required this.onReset,
  });

  final String initialValue;
  final VoidCallback onReset;

  @override
  State<_SystemPromptDialog> createState() => _SystemPromptDialogState();
}

class _SystemPromptDialogState extends State<_SystemPromptDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.t('Tutor system prompt')),
      content: SizedBox(
        width: 520,
        child: TextField(
          controller: _controller,
          minLines: 10,
          maxLines: 18,
          maxLength: 8000,
          decoration: InputDecoration(
            hintText: l10n.t('Describe how Tutor should teach Japanese.'),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Haptics.select();
            widget.onReset();
            Navigator.pop(context);
          },
          child: Text(l10n.t('Restore default')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.t('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.t('Save')),
        ),
      ],
    );
  }
}

class _FrostedPanel extends StatelessWidget {
  const _FrostedPanel({
    required this.learnerProfile,
    required this.onEditLearnerProfile,
    required this.externalApiEnabled,
    required this.streakEnabled,
    required this.wifiEnabled,
    required this.hapticsEnabled,
    required this.systemPromptCustomized,
    required this.resetProgress,
    required this.onExternalApiChanged,
    required this.onStreakChanged,
    required this.onWifiChanged,
    required this.onHapticsChanged,
    required this.onRestart,
    required this.onResetStart,
    required this.onResetEnd,
    required this.onThemeTap,
    required this.selectedTheme,
    required this.appearance,
    required this.selectedLanguage,
    required this.onAppearanceTap,
    required this.onChooseLanguage,
    required this.onEditSystemPrompt,
    required this.onManageModels,
    required this.installedModelCount,
    this.onResetPath,
    this.pathModelId,
    this.onChoosePathModel,
    required this.onMessage,
  });

  final LearnerProfileNotes learnerProfile;
  final VoidCallback onEditLearnerProfile;
  final bool externalApiEnabled;
  final bool streakEnabled;
  final bool wifiEnabled;
  final bool hapticsEnabled;
  final bool systemPromptCustomized;
  final int installedModelCount;
  final double resetProgress;
  final Future<void> Function()? onResetPath;
  final String? pathModelId;
  final VoidCallback? onChoosePathModel;
  final ValueChanged<String> onMessage;
  final ValueChanged<bool> onExternalApiChanged;
  final ValueChanged<bool> onStreakChanged;
  final ValueChanged<bool> onWifiChanged;
  final ValueChanged<bool>? onHapticsChanged;
  final VoidCallback onRestart;
  final VoidCallback onResetStart;
  final VoidCallback onResetEnd;
  final AppThemeId selectedTheme;
  final AppAppearance appearance;
  final AppLanguage selectedLanguage;
  final ValueChanged<AppThemeId> onThemeTap;
  final ValueChanged<AppAppearance> onAppearanceTap;
  final VoidCallback onChooseLanguage;
  final VoidCallback onEditSystemPrompt;
  final VoidCallback onManageModels;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    final profileActive = [
      learnerProfile.targetGoal,
      learnerProfile.currentLevel,
      learnerProfile.grammarFocus,
      learnerProfile.recurringMistakes,
    ].any((note) => note.trim().isNotEmpty);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        border: Border.all(color: scheme.outlineVariant, width: 0.8),
        borderRadius: ExpressiveMetrics.borderRadiusXL,
      ),
      child: ClipRRect(
        borderRadius: ExpressiveMetrics.borderRadiusXL,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: ExpressiveMetrics.pageHorizontal,
            vertical: ExpressiveMetrics.spacingM,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SettingsRow(
                label: l10n.t('Themes'),
                trailing: _AppearanceSelector(
                  value: appearance,
                  onChanged: onAppearanceTap,
                ),
              ),
              const SizedBox(height: ExpressiveMetrics.spacingS),
              SizedBox(
                height: 115,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final id in AppThemeId.values) ...[
                        if (id != AppThemeId.values.first)
                          const SizedBox(width: ExpressiveMetrics.spacingM),
                        _ThemeTile(
                          id: id,
                          brightness: brightness,
                          selected: selectedTheme == id,
                          onTap: () => onThemeTap(id),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ExpressiveMetrics.spacingS),
              _SettingsRow(
                label: l10n.t('Language'),
                trailing: _ActionPill(
                  label: selectedLanguage == AppLanguage.system
                      ? l10n.t('System default')
                      : selectedLanguage.nativeName,
                  onTap: onChooseLanguage,
                ),
              ),
              _SettingsRow(
                label: l10n.t('Haptic Feedback'),
                trailing: AnimatedToggle(
                  value: hapticsEnabled,
                  onChanged: onHapticsChanged ?? (_) {},
                ),
              ),
              _SettingsRow(
                label: l10n.t('Enable Streak Tracking'),
                trailing: AnimatedToggle(
                  value: streakEnabled,
                  onChanged: onStreakChanged,
                ),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                label: l10n.t('Download over Wi-Fi only'),
                trailing: AnimatedToggle(
                  value: wifiEnabled,
                  onChanged: onWifiChanged,
                ),
              ),
              _SettingsRow(
                label: l10n.t('Story Mode Model'),
                trailing: _ActionPill(
                  label: pathModelId ?? l10n.t('Default / Auto'),
                  onTap: onChoosePathModel ?? () {},
                ),
              ),
              _SettingsRow(
                label: l10n.t('Use External AI API'),
                trailing: AnimatedToggle(
                  value: externalApiEnabled,
                  offIcon: true,
                  onChanged: onExternalApiChanged,
                ),
              ),
              SmoothSize(
                child: externalApiEnabled
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: ExpressiveMetrics.spacingS,
                        ),
                        child: Column(
                          children: [
                            _ApiField(
                              label: l10n.t('API URL'),
                              hint: 'https://api.example.com/v1',
                            ),
                            const SizedBox(height: ExpressiveMetrics.spacingM),
                            _ApiField(
                              label: l10n.t('API Key'),
                              hint: l10n.t('Enter your API key'),
                              obscureText: true,
                            ),
                          ],
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              const _SettingsDivider(),
              _SettingsAction(
                label: l10n.t(
                  profileActive
                      ? 'Learner Profile · Active'
                      : 'Learner Profile',
                ),
                icon: Icons.person_outline_rounded,
                onTap: onEditLearnerProfile,
              ),
              _SettingsAction(
                label: l10n.t(
                  systemPromptCustomized
                      ? 'System Prompt · Custom'
                      : 'System Prompt',
                ),
                icon: Icons.tune_rounded,
                onTap: onEditSystemPrompt,
              ),
              _SettingsAction(
                label: l10n.t('Manage Models ({count})', {
                  'count': installedModelCount,
                }),
                icon: Icons.storage_rounded,
                onTap: onManageModels,
              ),
              const _SettingsDivider(),
              _SettingsRow(
                label: l10n.t('Restart Onboarding'),
                trailing: _ActionPill(
                  label: l10n.t('Restart Now'),
                  onTap: onRestart,
                ),
              ),
              _SettingsRow(
                label: l10n.t('Reset Learning Path'),
                trailing: _ActionPill(
                  label: l10n.t('Reset Path'),
                  onTap: () async {
                    final reset = onResetPath;
                    if (reset != null) {
                      await reset();
                      onMessage(l10n.t('Learning path reset successfully.'));
                    } else {
                      onMessage(
                        l10n.t('Learning path reset is not connected.'),
                      );
                    }
                  },
                ),
              ),
              _SettingsRow(
                label: l10n.t('Reset User Data'),
                trailing: _ResetPill(
                  progress: resetProgress,
                  onStart: onResetStart,
                  onEnd: onResetEnd,
                ),
              ),
              const SizedBox(height: ExpressiveMetrics.spacingM),
              Text(
                l10n.t('Tutor · Version {version}', {'version': appVersion}),
                textAlign: TextAlign.center,
                style: ExpressiveMetrics.subtitle(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Separates groups of settings with the same space above and below.
class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) => Divider(
    height: ExpressiveMetrics.spacingXL,
    thickness: 1,
    color: context.scheme.outlineVariant.withValues(alpha: 0.6),
  );
}

class _SettingsLabel extends StatelessWidget {
  const _SettingsLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: context.scheme.onSurface,
        fontSize: 15,
        height: 18 / 15,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// One settings option with its control on the right. The label gets its own
/// space so long text never runs underneath the control. All rows share one
/// height, whatever the control is.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.label, required this.trailing});

  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(
      children: [
        Expanded(child: _SettingsLabel(label)),
        const SizedBox(width: ExpressiveMetrics.spacingM),
        trailing,
      ],
    ),
  );
}

/// Small three-way control for System / Light / Dark.
class _AppearanceSelector extends StatelessWidget {
  const _AppearanceSelector({required this.value, required this.onChanged});

  final AppAppearance value;
  final ValueChanged<AppAppearance> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Container(
      height: 30,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final appearance in AppAppearance.values)
            GestureDetector(
              onTap: () {
                Haptics.select();
                onChanged(appearance);
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: appearance == value
                      ? scheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      appearance.icon,
                      size: 13,
                      color: appearance == value
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      context.l10n.t(appearance.label),
                      style: TextStyle(
                        color: appearance == value
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                        fontSize: 10,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AnimatedToggle extends StatelessWidget {
  const AnimatedToggle({
    required this.value,
    required this.onChanged,
    this.offIcon = false,
    super.key,
  });

  final bool value;
  final bool offIcon;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final off = scheme.onSurface.withValues(alpha: 0.35);
    return GestureDetector(
      onTap: () {
        Haptics.select();
        onChanged(!value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeInOutCubic,
        width: 39,
        height: 24,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: value
              ? scheme.primary
              : scheme.onSurface.withValues(alpha: 0.10),
          border: Border.all(
            color: value ? scheme.primary : off,
            width: value ? 0 : 1.5,
          ),
          borderRadius: BorderRadius.circular(75),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeInOutCubic,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            width: value ? 18 : 16,
            height: value ? 18 : 16,
            decoration: BoxDecoration(
              color: value ? scheme.onPrimary : off,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: !value && offIcon
                ? FigmaAsset(
                    'assets/icons/external_api_switch_icon.svg',
                    width: 12,
                    height: 12,
                    color: scheme.onSurface,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Preview of one theme in the current brightness. The colours come from the
/// theme itself, so the tile always matches what the app will look like.
class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.id,
    required this.brightness,
    required this.selected,
    required this.onTap,
  });

  final AppThemeId id;
  final Brightness brightness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppThemes.palette(id, brightness);
    final dark = brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.t('{name} theme', {'name': id.label}),
      child: GestureDetector(
        onTap: () {
          Haptics.select();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          width: 99,
          height: 115,
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(16),
          ),
          // Drawn on top so the selection ring does not shift the tile content.
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? palette.primary : Colors.transparent,
              width: 3,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: 17,
                top: 9,
                child: Container(
                  width: 48,
                  height: 56,
                  decoration: BoxDecoration(
                    color: palette.cardBack,
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
              Positioned(
                left: 32,
                top: 17,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: palette.primary,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: palette.background.withValues(alpha: 0.55),
                      width: 1.4,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: palette.onPrimary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              if (selected)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: palette.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: palette.background.withValues(alpha: 0.7),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: palette.onPrimary,
                    ),
                  ),
                ),
              Positioned(
                left: 8,
                bottom: 9,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.t(dark ? 'Dark' : 'Light'),
                      style: TextStyle(
                        color: palette.ink.withValues(alpha: 0.68),
                        fontSize: 11,
                        height: 14 / 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      id.shortLabel,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 15,
                        height: 18 / 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApiField extends StatelessWidget {
  const _ApiField({
    required this.label,
    required this.hint,
    this.obscureText = false,
  });

  final String label;
  final String hint;
  final bool obscureText;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return TextField(
      obscureText: obscureText,
      style: TextStyle(color: scheme.onSurface, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _SettingsAction extends StatelessWidget {
  const _SettingsAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: ExpressiveMetrics.minTouchTarget,
    child: TextButton.icon(
      onPressed: () {
        Haptics.select();
        onTap();
      },
      style: TextButton.styleFrom(
        foregroundColor: context.scheme.primary,
        // The icon lines up with the labels of the rows above.
        padding: EdgeInsets.zero,
        alignment: AlignmentDirectional.centerStart,
        shape: const RoundedRectangleBorder(
          borderRadius: ExpressiveMetrics.borderRadiusS,
        ),
      ),
      icon: Icon(icon, size: 20),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

const double _pillWidth = 156;
const double _pillHeight = 44;

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return GestureDetector(
      onTap: () {
        Haptics.select();
        onTap();
      },
      child: Container(
        width: _pillWidth,
        height: _pillHeight,
        padding: const EdgeInsets.symmetric(
          horizontal: ExpressiveMetrics.spacingM,
        ),
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 15,
              height: 1.25,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResetPill extends StatelessWidget {
  const _ResetPill({
    required this.progress,
    required this.onStart,
    required this.onEnd,
  });

  final double progress;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return GestureDetector(
      onLongPressStart: (_) => onStart(),
      onLongPressEnd: (_) => onEnd(),
      onTapCancel: onEnd,
      child: SizedBox(
        width: _pillWidth,
        height: _pillHeight,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill),
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: scheme.error)),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress,
                  heightFactor: 1,
                  child: ColoredBox(
                    color: scheme.onError.withValues(alpha: 0.35),
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ExpressiveMetrics.spacingM,
                  ),
                  child: Text(
                    progress == 0
                        ? context.l10n.t('Hold for 3 Sec.')
                        : context.l10n.t('Holding… {percent}%', {
                            'percent': (progress * 100).round(),
                          }),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onError,
                      fontSize: 14,
                      height: 18 / 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LearnerProfileDialog extends StatefulWidget {
  const _LearnerProfileDialog({required this.initialProfile});

  final LearnerProfileNotes initialProfile;

  @override
  State<_LearnerProfileDialog> createState() => _LearnerProfileDialogState();
}

class _LearnerProfileDialogState extends State<_LearnerProfileDialog> {
  late final TextEditingController _goalController = TextEditingController(
    text: widget.initialProfile.targetGoal,
  );
  late final TextEditingController _levelController = TextEditingController(
    text: widget.initialProfile.currentLevel,
  );
  late final TextEditingController _grammarController = TextEditingController(
    text: widget.initialProfile.grammarFocus,
  );
  late final TextEditingController _mistakesController = TextEditingController(
    text: widget.initialProfile.recurringMistakes,
  );

  @override
  void dispose() {
    _goalController.dispose();
    _levelController.dispose();
    _grammarController.dispose();
    _mistakesController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(
      LearnerProfileNotes(
        targetGoal: _goalController.text,
        currentLevel: _levelController.text,
        grammarFocus: _grammarController.text,
        recurringMistakes: _mistakesController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.t('Learner Profile')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _goalController,
                decoration: InputDecoration(
                  labelText: l10n.t('Target goal'),
                  hintText: l10n.t('e.g. Exam prep, daily conversation'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _levelController,
                decoration: InputDecoration(
                  labelText: l10n.t('Current level'),
                  hintText: l10n.t('e.g. B1, 10th grade'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _grammarController,
                decoration: InputDecoration(
                  labelText: l10n.t('Grammar focus'),
                  hintText: l10n.t('e.g. Conditionals, past tenses'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _mistakesController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: l10n.t('Recurring mistakes'),
                  hintText: l10n.t('e.g. Prepositions, word order'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.t('Cancel')),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.t('Save'))),
      ],
    );
  }
}
