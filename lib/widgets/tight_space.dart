// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Tells the pages below that only a strip is left beside the keyboard, as on
/// a phone held sideways. They then show little more than the text field.
///
/// Swap what goes away for an empty box instead of removing it: a text field
/// that moves to another place in the tree loses the focus and the keyboard.
class TightSpace extends InheritedWidget {
  const TightSpace({required this.tight, required super.child, super.key});

  final bool tight;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TightSpace>()?.tight ?? false;

  /// For dialogs, which lie outside of the pages: with little room they may
  /// reach almost to the edges.
  static EdgeInsets dialogInsets(BuildContext context) {
    final media = MediaQuery.of(context);
    final room = media.size.height - media.viewInsets.bottom;
    return EdgeInsets.symmetric(horizontal: 40, vertical: room < 300 ? 4 : 24);
  }

  @override
  bool updateShouldNotify(TightSpace old) => old.tight != tight;
}
