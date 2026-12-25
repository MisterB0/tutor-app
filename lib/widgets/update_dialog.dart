// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../update/app_update.dart';

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({required this.update, super.key});

  final AppUpdate update;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  double? _progress;
  bool _failed = false;
  bool _needsPermission = false;

  Future<void> _install() async {
    if (!await AppUpdate.allowInstalls()) {
      if (mounted) setState(() => _needsPermission = true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _needsPermission = false;
      _progress = 0;
      _failed = false;
    });
    try {
      await widget.update.install((value) {
        // Whole percents are enough; every chunk would rebuild too often.
        if (mounted && value - _progress! >= 0.01) {
          setState(() => _progress = value);
        }
      });
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      debugPrint('Update failed: $error');
      if (mounted) {
        setState(() {
          _progress = null;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = _progress != null;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(l10n.t('Update available')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t(
                'Version {version} is ready ({size} MB). Install it now?',
                {
                  'version': widget.update.version,
                  'size': '${(widget.update.size / 1000000).round()}',
                },
              ),
            ),
            if (busy) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress),
            ],
            if (_needsPermission) ...[
              const SizedBox(height: 12),
              Text(
                l10n.t('Allow Tutor to install apps, then tap Install again.'),
              ),
            ],
            if (_failed) ...[
              const SizedBox(height: 12),
              Text(
                l10n.t('The update could not be downloaded or installed.'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.t('Later')),
          ),
          FilledButton(
            onPressed: busy ? null : _install,
            child: Text(l10n.t('Install')),
          ),
        ],
      ),
    );
  }
}
