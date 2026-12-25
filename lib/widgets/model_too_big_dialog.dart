// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

enum ModelTooBigChoice { delete, retry }

/// Told after Android closed the app for memory. Null keeps the model installed
/// but unloaded.
Future<ModelTooBigChoice?> showModelTooBigDialog(
  BuildContext context, {
  required String modelName,
}) {
  final l10n = context.l10n;
  return showDialog<ModelTooBigChoice>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(l10n.t('Not enough memory')),
      content: Text(
        l10n.t(
          '{name} does not fit into this phone’s memory, so Android closed the app. It is no longer loaded automatically. A smaller model such as Gemma 4 E2B needs less.',
          {'name': modelName},
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(l10n.t('Not now')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, ModelTooBigChoice.retry),
          child: Text(l10n.t('Try again')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, ModelTooBigChoice.delete),
          child: Text(l10n.t('Delete model')),
        ),
      ],
    ),
  );
}
