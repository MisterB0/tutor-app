// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'tight_space.dart';

/// Asks for one short text per label and returns them trimmed, or null when
/// cancelled. Saving needs every field filled.
Future<List<String>?> showTextFieldsDialog(
  BuildContext context, {
  required String title,
  required List<String> labels,
  List<String> initial = const [],
}) => showDialog<List<String>>(
  context: context,
  builder: (_) =>
      _TextFieldsDialog(title: title, labels: labels, initial: initial),
);

/// Owns the controllers, so the fields stay valid while the dialog closes.
class _TextFieldsDialog extends StatefulWidget {
  const _TextFieldsDialog({
    required this.title,
    required this.labels,
    required this.initial,
  });

  final String title;
  final List<String> labels;
  final List<String> initial;

  @override
  State<_TextFieldsDialog> createState() => _TextFieldsDialogState();
}

class _TextFieldsDialogState extends State<_TextFieldsDialog> {
  late final List<TextEditingController> _fields = [
    for (var i = 0; i < widget.labels.length; i++)
      TextEditingController(text: widget.initial.elementAtOrNull(i)),
  ];

  List<String> get _values => [for (final field in _fields) field.text.trim()];

  bool get _complete => _values.every((value) => value.isNotEmpty);

  void _save() {
    if (_complete) Navigator.pop(context, _values);
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: TightSpace.dialogInsets(context),
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, field) in _fields.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          TextField(
            controller: field,
            autofocus: i == 0,
            textInputAction: i == _fields.length - 1
                ? TextInputAction.done
                : TextInputAction.next,
            onChanged: (_) => setState(() {}),
            onSubmitted: i == _fields.length - 1 ? (_) => _save() : null,
            decoration: InputDecoration(
              labelText: widget.labels[i],
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.t('Cancel')),
      ),
      FilledButton(
        onPressed: _complete ? _save : null,
        child: Text(context.l10n.t('Save')),
      ),
    ],
  );
}
