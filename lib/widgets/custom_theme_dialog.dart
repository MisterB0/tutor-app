import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Picks the four colours of the custom theme; the app behind shows them live.
class CustomThemeDialog extends StatefulWidget {
  const CustomThemeDialog({required this.controller, super.key});

  final ThemeController controller;

  @override
  State<CustomThemeDialog> createState() => _CustomThemeDialogState();
}

class _CustomThemeDialogState extends State<CustomThemeDialog> {
  static const _roles = ['Background', 'Primary', 'Secondary', 'Text'];

  // Kept as HSV, so the hue survives when saturation or brightness is zero.
  late List<HSVColor> _colors = _from(AppThemes.custom);
  int _role = 0;

  static List<HSVColor> _from(CustomColors colors) =>
      colors.values.map(HSVColor.fromColor).toList();

  void _apply() {
    var next = AppThemes.custom;
    for (var i = 0; i < _colors.length; i++) {
      next = next.withValue(i, _colors[i].toColor());
    }
    unawaited(widget.controller.setCustom(next));
  }

  Widget _slider(
    String label,
    double value,
    double max,
    HSVColor Function(double) change,
  ) => Row(
    children: [
      SizedBox(width: 84, child: Text(context.l10n.t(label))),
      Expanded(
        child: Slider(
          value: value,
          max: max,
          semanticFormatterCallback: (v) =>
              '${context.l10n.t(label)} ${v.toStringAsFixed(max > 1 ? 0 : 2)}',
          onChanged: (v) => setState(() => _colors[_role] = change(v)),
          onChangeEnd: (_) => _apply(),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = _colors[_role];
    // A fixed theme keeps the dialog readable whatever gets picked.
    return Theme(
      data: AppThemes.build(AppThemeId.sakura, Theme.of(context).brightness),
      child: AlertDialog(
        title: Text(l10n.t('Custom colors')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < _roles.length; i++)
                    ChoiceChip(
                      avatar: CircleAvatar(
                        backgroundColor: _colors[i].toColor(),
                      ),
                      showCheckmark: false,
                      label: Text(l10n.t(_roles[i])),
                      selected: i == _role,
                      // The chosen one needs the stronger outline, not the weaker.
                      side: BorderSide(
                        width: i == _role ? 2.5 : 1,
                        color: i == _role
                            ? const Color(0xFF6750A4)
                            : const Color(0x336750A4),
                      ),
                      onSelected: (_) => setState(() => _role = i),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _slider('Hue', color.hue, 360, color.withHue),
              _slider('Saturation', color.saturation, 1, color.withSaturation),
              _slider('Brightness', color.value, 1, color.withValue),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _colors = _from(CustomColors.initial));
              _apply();
            },
            child: Text(l10n.t('Reset')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('Done')),
          ),
        ],
      ),
    );
  }
}
