// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';

/// Shows the technical text of an error, for looking it up or passing it on.
Future<void> showProblemDetails(BuildContext context, String details) =>
    showDialog<void>(
      context: context,
      builder: (context) {
        final l10n = context.l10n;
        return AlertDialog(
          shape: const RoundedRectangleBorder(
            borderRadius: ExpressiveMetrics.borderRadiusXL,
          ),
          title: Text(l10n.t('Technical details')),
          content: SizedBox(
            width: double.maxFinite,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: SingleChildScrollView(
                child: SelectableText(
                  details,
                  style: TextStyle(
                    color: context.scheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: details)),
              child: Text(l10n.t('Copy')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.t('Close')),
            ),
          ],
        );
      },
    );
