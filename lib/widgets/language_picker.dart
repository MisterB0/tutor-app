// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../util/haptics.dart';

/// Modal language list. Returns the chosen language, or null when dismissed.
Future<AppLanguage?> showLanguagePicker(
  BuildContext context,
  AppLanguage selected,
) {
  return showDialog<AppLanguage>(
    context: context,
    builder: (dialogContext) {
      final l10n = dialogContext.l10n;
      final scheme = Theme.of(dialogContext).colorScheme;
      final height = MediaQuery.sizeOf(dialogContext).height * 0.62;
      return AlertDialog(
        title: Text(l10n.t('Choose language')),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: 420,
          height: height.clamp(220.0, 480.0),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: AppLanguage.values.length,
            itemBuilder: (context, index) {
              final language = AppLanguage.values[index];
              final isSelected = language == selected;
              final title = language == AppLanguage.system
                  ? l10n.t('System default')
                  : language.nativeName;
              return ListTile(
                dense: true,
                selected: isSelected,
                selectedTileColor: scheme.primary.withValues(alpha: 0.10),
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: isSelected
                      ? scheme.primary
                      : scheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.translate_rounded,
                    size: 17,
                    color: isSelected
                        ? scheme.onPrimary
                        : scheme.onSurfaceVariant,
                  ),
                ),
                title: Text(
                  title,
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                subtitle: language == AppLanguage.system
                    ? null
                    : Text(language.englishName),
                trailing: isSelected
                    ? Icon(Icons.check_rounded, color: scheme.primary)
                    : null,
                onTap: () {
                  Haptics.select();
                  Navigator.pop(dialogContext, language);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.t('Cancel')),
          ),
        ],
      );
    },
  );
}
